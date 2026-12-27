#!/usr/bin/env python3
"""WebNCM 半透明无边框隐藏式侧边窗口控制器（GTK3 + Wnck3 + libX11）

功能：
- 屏幕右边缘常驻极简 Catppuccin Lavender 半透明呼出条
  - 鼠标悬停 160ms 自动展开侧边栏
  - 左键点击呼出条：展开 / 收起
  - 右键点击呼出条：展开/收起、透明度(72%/82%/90%/100%)、钉住、重新对齐、退出
- 自动探测 Chromium 内核浏览器（google-chrome-stable / google-chrome / chromium / chromium-browser / brave-browser / microsoft-edge）
- 半透明显示（默认 0.82，通过 _NET_WM_WINDOW_OPACITY，持久化至 ~/.config/mint-catppuccin-desktop/webncm-sidebar.json）
- 隐藏时使用 X11 XWithdrawWindow 彻底从任务栏/Plank/Alt+Tab 隐身，同时后台音频无缝继续播放
- 使用 CurrentTime (0) 激活窗口，避免 Cinnamon last_focus_time 时间戳警告
- CLI：`--daemon` / `--toggle` / `--show` / `--hide` / `--realign` / `--quit`
"""

from __future__ import annotations

import ctypes
import ctypes.util
import json
import math
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

import cairo
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("Wnck", "3.0")
from gi.repository import Gdk, GLib, Gtk, Wnck  # noqa: E402

# ---------------------------------------------------------------------------
# 可配置常量（修改后执行 webncm-sidebar --quit && webncm-sidebar --daemon 生效）
# ---------------------------------------------------------------------------
APP_URL = "http://127.0.0.1:4321/?app=v2"
WM_CLASS = "WebNCM-Sidebar"
HANDLE_WM_CLASS = "webncm-edge-handle"
PROFILE_DIR = Path.home() / ".local" / "share" / "mint-catppuccin-desktop" / "webncm-sidebar-profile"

CONFIG_DIR = Path.home() / ".config" / "mint-catppuccin-desktop"
CONFIG_PATH = CONFIG_DIR / "webncm-sidebar.json"
DEFAULT_OPACITY = 0.82

BROWSER_CANDIDATES = (
    "google-chrome-stable",
    "google-chrome",
    "chromium",
    "chromium-browser",
    "brave-browser",
    "microsoft-edge",
)
IGNORED_BROWSER_CLASSES = (
    "google-chrome",
    "chromium-browser",
    "brave-browser",
    "microsoft-edge",
)

SIDEBAR_WIDTH = 620
TOP_MARGIN = 14
BOTTOM_MARGIN = 14
RIGHT_MARGIN = 12

HANDLE_WIDTH = 6
HANDLE_HEIGHT = 88
HOVER_DELAY_MS = 160
AUTO_HIDE_ON_BLUR = True

RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
SOCKET_PATH = RUNTIME_DIR / "webncm-sidebar.sock"
XID_STATE_PATH = RUNTIME_DIR / "webncm-sidebar.xid"


def detect_browser_binary() -> str | None:
    """按优先级自动探测可用的 Chromium 内核浏览器可执行文件。"""
    for name in BROWSER_CANDIDATES:
        found = shutil.which(name)
        if found:
            return found
    return None


# ---------------------------------------------------------------------------
# 轻量 libX11 封装（XWithdrawWindow / XMapWindow，免装 xdotool）
# ---------------------------------------------------------------------------
class _X11Helper:
    def __init__(self) -> None:
        self._lib = None
        self._display = None
        libname = ctypes.util.find_library("X11") or "libX11.so.6"
        try:
            lib = ctypes.CDLL(libname)
            lib.XOpenDisplay.argtypes = [ctypes.c_char_p]
            lib.XOpenDisplay.restype = ctypes.c_void_p
            lib.XUnmapWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
            lib.XUnmapWindow.restype = ctypes.c_int
            lib.XMapWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
            lib.XMapWindow.restype = ctypes.c_int
            lib.XWithdrawWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int]
            lib.XWithdrawWindow.restype = ctypes.c_int
            lib.XDefaultScreen.argtypes = [ctypes.c_void_p]
            lib.XDefaultScreen.restype = ctypes.c_int
            lib.XFlush.argtypes = [ctypes.c_void_p]
            lib.XFlush.restype = ctypes.c_int
            lib.XSetErrorHandler.argtypes = [ctypes.c_void_p]
            lib.XSetErrorHandler.restype = ctypes.c_void_p
            self._lib = lib
            self._display = lib.XOpenDisplay(None)
        except Exception:
            self._lib = None
            self._display = None

    def available(self) -> bool:
        return self._lib is not None and bool(self._display)

    def withdraw(self, xid: int) -> bool:
        if not self.available():
            return False
        scr = self._lib.XDefaultScreen(self._display)
        self._lib.XWithdrawWindow(self._display, xid, scr)
        self._lib.XFlush(self._display)
        return True

    def unmap(self, xid: int) -> bool:
        if not self.available():
            return False
        self._lib.XUnmapWindow(self._display, xid)
        self._lib.XFlush(self._display)
        return True

    def map(self, xid: int) -> bool:
        if not self.available():
            return False
        self._lib.XMapWindow(self._display, xid)
        self._lib.XFlush(self._display)
        return True


def load_config() -> dict:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    data = {"opacity": DEFAULT_OPACITY, "pinned": not AUTO_HIDE_ON_BLUR}
    if CONFIG_PATH.exists():
        try:
            raw = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
            if isinstance(raw.get("opacity"), (int, float)):
                data["opacity"] = max(0.45, min(1.0, float(raw["opacity"])))
            if isinstance(raw.get("pinned"), bool):
                data["pinned"] = raw["pinned"]
        except Exception:
            pass
    else:
        save_config(data)
    return data


def save_config(cfg: dict) -> None:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    CONFIG_PATH.write_text(json.dumps(cfg, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def get_primary_geometry() -> tuple[int, int, int, int]:
    display = Gdk.Display.get_default()
    if display is not None:
        mon = display.get_primary_monitor()
        if mon is None and display.get_n_monitors() > 0:
            mon = display.get_monitor(0)
        if mon is not None:
            geo = mon.get_geometry()
            return geo.x, geo.y, geo.width, geo.height
    return 0, 0, 1920, 1080


def get_sidebar_rect() -> tuple[int, int, int, int]:
    mx, my, mw, mh = get_primary_geometry()
    w = min(SIDEBAR_WIDTH, max(360, mw - RIGHT_MARGIN * 2))
    h = max(320, mh - TOP_MARGIN - BOTTOM_MARGIN)
    x = mx + mw - w - RIGHT_MARGIN
    y = my + TOP_MARGIN
    return x, y, w, h


def prepare_chrome_profile() -> None:
    """在启动独立浏览器窗口前关闭 custom_chrome_frame，配合 Motif hints 实现真正无边框。"""
    default_dir = PROFILE_DIR / "Default"
    default_dir.mkdir(parents=True, exist_ok=True)
    prefs_path = default_dir / "Preferences"
    prefs: dict = {}
    if prefs_path.exists():
        try:
            prefs = json.loads(prefs_path.read_text(encoding="utf-8"))
        except Exception:
            prefs = {}
    browser = prefs.get("browser")
    if not isinstance(browser, dict):
        browser = {}
    browser["custom_chrome_frame"] = False
    prefs["browser"] = browser
    prefs_path.write_text(json.dumps(prefs, ensure_ascii=False), encoding="utf-8")


def send_ipc(cmd: str, timeout: float = 1.5) -> bool:
    if not SOCKET_PATH.exists():
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(timeout)
            s.connect(str(SOCKET_PATH))
            s.sendall((cmd.strip() + "\n").encode("utf-8"))
            s.recv(64)
        return True
    except OSError:
        return False


def xid_alive(xid: int) -> bool:
    res = subprocess.run(
        ["xprop", "-id", f"0x{xid:x}", "WM_CLASS"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        return False
    out = res.stdout.lower()
    if WM_CLASS.lower() not in out:
        return False
    return not any(f'"{b}"' in out for b in IGNORED_BROWSER_CLASSES)


def save_window_xid(xid: int | None) -> None:
    if xid is None:
        return
    try:
        XID_STATE_PATH.write_text(f"0x{xid:x}\n", encoding="utf-8")
    except OSError:
        pass


def load_window_xid() -> int | None:
    if not XID_STATE_PATH.exists():
        return None
    try:
        raw = XID_STATE_PATH.read_text(encoding="utf-8").strip()
        xid = int(raw, 16)
    except (OSError, ValueError):
        return None
    return xid if xid_alive(xid) else None


def find_x11_webncm_xids() -> list[int]:
    try:
        out = subprocess.check_output(
            ["xwininfo", "-root", "-tree"],
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        return []
    pattern = re.compile(
        r'^\s*(0x[0-9a-fA-F]+)\s+".*?":\s+\("127\.0\.0\.1[^"]*"\s+"WebNCM-Sidebar"\)\s+(\d+)x(\d+)',
        re.IGNORECASE,
    )
    found: list[int] = []
    for line in out.splitlines():
        m = pattern.match(line)
        if not m:
            continue
        xid = int(m.group(1), 16)
        w, h = int(m.group(2)), int(m.group(3))
        if w >= 200 and h >= 200:
            found.append(xid)
    found.sort()
    return found


class WebNCMSidebarDaemon:
    def __init__(self) -> None:
        self.cfg = load_config()
        self.opacity: float = float(self.cfg.get("opacity", DEFAULT_OPACITY))
        self.pinned: bool = bool(self.cfg.get("pinned", not AUTO_HIDE_ON_BLUR))
        self.hovered = False
        self.visible = False
        self.window_xid: int | None = None
        self.hover_timer_id: int | None = None
        self.blur_timer_id: int | None = None
        self.chrome_proc: subprocess.Popen | None = None
        self.launching = False
        self.last_show_ts = 0.0
        self.server_sock: socket.socket | None = None
        self.running = True
        self.x11 = _X11Helper()

        self.screen = Wnck.Screen.get_default()
        self.screen.force_update()
        self.screen.connect("active-window-changed", self._on_active_window_changed)

        # 若重启守护进程时已有 WebNCM 窗口（含被 XWithdrawWindow 隐藏的窗口），记录其 XID 与可见状态
        existing = self._find_window()
        if existing is not None:
            self._set_window_xid(existing.get_xid())
            self.visible = not existing.is_minimized()
            if self.visible:
                self._style_window(existing)
        else:
            recovered = load_window_xid()
            if recovered is None:
                xids = find_x11_webncm_xids()
                if xids:
                    recovered = xids[0]
            if recovered is not None:
                self._set_window_xid(recovered)
                self.visible = False

        self.handle = self._build_handle_window()
        self._position_handle()
        self.handle.show_all()

        display = Gdk.Display.get_default()
        if display is not None:
            gdk_screen = display.get_default_screen()
            gdk_screen.connect("monitors-changed", lambda *_: self._position_handle())
            gdk_screen.connect("size-changed", lambda *_: self._position_handle())

        self._start_ipc_server()

    # ------------------------------------------------------------------
    # 右边缘呼出条（Cairo RGBA 透明胶囊）
    # ------------------------------------------------------------------
    def _build_handle_window(self) -> Gtk.Window:
        win = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        win.set_title("WebNCM Edge Handle")
        win.set_wmclass(HANDLE_WM_CLASS, HANDLE_WM_CLASS)
        win.set_decorated(False)
        win.set_skip_taskbar_hint(True)
        win.set_skip_pager_hint(True)
        win.set_keep_above(True)
        win.stick()
        win.set_accept_focus(False)
        win.set_resizable(False)
        win.set_app_paintable(True)
        win.set_type_hint(Gdk.WindowTypeHint.DOCK)
        win.set_size_request(HANDLE_WIDTH, HANDLE_HEIGHT)

        visual = win.get_screen().get_rgba_visual()
        if visual is not None and win.get_screen().is_composited():
            win.set_visual(visual)

        win.add_events(
            Gdk.EventMask.ENTER_NOTIFY_MASK
            | Gdk.EventMask.LEAVE_NOTIFY_MASK
            | Gdk.EventMask.BUTTON_PRESS_MASK
        )
        win.connect("draw", self._on_handle_draw)
        win.connect("enter-notify-event", self._on_handle_enter)
        win.connect("leave-notify-event", self._on_handle_leave)
        win.connect("button-press-event", self._on_handle_click)
        win.connect("destroy", lambda *_: self.quit())
        return win

    def _position_handle(self) -> None:
        mx, my, mw, mh = get_primary_geometry()
        x = mx + mw - HANDLE_WIDTH
        y = my + int((mh - HANDLE_HEIGHT) / 2)
        self.handle.move(x, y)

    def _on_handle_draw(self, widget: Gtk.Widget, ctx: cairo.Context) -> bool:
        ctx.set_operator(cairo.OPERATOR_CLEAR)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)

        w = float(widget.get_allocated_width())
        h = float(widget.get_allocated_height())
        r = min(w, 6.0)

        # 左侧圆角（向外凸出）、右侧贴齐屏幕边缘
        ctx.new_path()
        ctx.move_to(w, 0)
        ctx.line_to(r, 0)
        ctx.arc_negative(r, r, r, -math.pi / 2, math.pi)
        ctx.line_to(0, h - r)
        ctx.arc_negative(r, h - r, r, math.pi, math.pi / 2)
        ctx.line_to(w, h)
        ctx.close_path()

        if self.pinned:
            alpha = 0.90 if self.hovered or self.visible else 0.55
            ctx.set_source_rgba(166 / 255.0, 227 / 255.0, 161 / 255.0, alpha)
        elif self.hovered or self.visible:
            ctx.set_source_rgba(180 / 255.0, 190 / 255.0, 254 / 255.0, 0.88)
        else:
            ctx.set_source_rgba(180 / 255.0, 190 / 255.0, 254 / 255.0, 0.42)
        ctx.fill()
        return True

    def _on_handle_enter(self, *_args) -> bool:
        self.hovered = True
        self.handle.queue_draw()
        self._cancel_hover_timer()
        self.hover_timer_id = GLib.timeout_add(HOVER_DELAY_MS, self._hover_trigger_show)
        return False

    def _on_handle_leave(self, *_args) -> bool:
        self.hovered = False
        self.handle.queue_draw()
        self._cancel_hover_timer()
        return False

    def _cancel_hover_timer(self) -> None:
        if self.hover_timer_id is not None:
            GLib.source_remove(self.hover_timer_id)
            self.hover_timer_id = None

    def _hover_trigger_show(self) -> bool:
        self.hover_timer_id = None
        if self.hovered and not self.is_visible():
            self.show()
        return False

    def _on_handle_click(self, _widget: Gtk.Widget, event: Gdk.EventButton) -> bool:
        self._cancel_hover_timer()
        if event.button == 1:
            self.toggle()
            return True
        if event.button == 3:
            self._show_context_menu(event)
            return True
        return False

    def _set_opacity(self, val: float) -> None:
        self.opacity = max(0.45, min(1.0, float(val)))
        self.cfg["opacity"] = round(self.opacity, 2)
        save_config(self.cfg)
        if self.window_xid and xid_alive(self.window_xid):
            self._apply_opacity_xid(self.window_xid)

    def _show_context_menu(self, event: Gdk.EventButton) -> None:
        menu = Gtk.Menu()

        item_toggle = Gtk.MenuItem(label="收起 WebNCM" if self.is_visible() else "展开 WebNCM")
        item_toggle.connect("activate", lambda *_: self.toggle())
        menu.append(item_toggle)

        item_op = Gtk.MenuItem(label="窗口透明度")
        sub = Gtk.Menu()
        for label, val in (("通透 (72%)", 0.72), ("轻玻璃 (82%)", 0.82), ("磨砂 (90%)", 0.90), ("不透明 (100%)", 1.00)):
            chk = Gtk.CheckMenuItem(label=label)
            chk.set_active(abs(self.opacity - val) < 0.03)
            chk.connect("activate", lambda _w, v=val: self._set_opacity(v))
            sub.append(chk)
        item_op.set_submenu(sub)
        menu.append(item_op)

        item_pin = Gtk.CheckMenuItem(label="钉住侧边栏（暂停失焦自动隐藏）")
        item_pin.set_active(self.pinned)
        item_pin.connect("toggled", self._on_toggle_pin)
        menu.append(item_pin)

        item_align = Gtk.MenuItem(label="重新对齐窗口")
        item_align.connect("activate", lambda *_: self.realign())
        menu.append(item_align)

        menu.append(Gtk.SeparatorMenuItem())

        item_quit = Gtk.MenuItem(label="退出侧边栏服务")
        item_quit.connect("activate", lambda *_: self.quit())
        menu.append(item_quit)

        menu.show_all()
        menu.popup_at_pointer(event)

    def _on_toggle_pin(self, item: Gtk.CheckMenuItem) -> None:
        self.pinned = item.get_active()
        self.cfg["pinned"] = self.pinned
        save_config(self.cfg)
        self.handle.queue_draw()

    # ------------------------------------------------------------------
    # WebNCM 窗口查找、去边框、半透明与定位
    # ------------------------------------------------------------------
    def _set_window_xid(self, xid: int | None) -> None:
        self.window_xid = xid
        if xid is not None:
            save_window_xid(xid)

    def _find_window(self) -> Wnck.Window | None:
        self.screen.force_update()
        target_lower = WM_CLASS.lower()
        for w in self.screen.get_windows():
            if self.window_xid and w.get_xid() == self.window_xid:
                return w
            cg = (w.get_class_group_name() or "").lower()
            ci = (w.get_class_instance_name() or "").lower()
            if target_lower in cg or target_lower in ci:
                self._set_window_xid(w.get_xid())
                return w

        try:
            out = subprocess.check_output(["wmctrl", "-lxp"], text=True, stderr=subprocess.DEVNULL)
        except Exception:
            return None
        target_xid = None
        for line in out.splitlines():
            parts = line.split(None, 4)
            if len(parts) < 5:
                continue
            xid_hex, _ws, _pid, wm_cls, title = parts
            if target_lower in wm_cls.lower():
                target_xid = int(xid_hex, 16)
                break
            if self.chrome_proc and self.chrome_proc.poll() is None and "127.0.0.1" in title:
                target_xid = int(xid_hex, 16)
                break
        if target_xid is not None:
            self._set_window_xid(target_xid)
            for w in self.screen.get_windows():
                if w.get_xid() == target_xid:
                    return w
        return None

    def is_visible(self) -> bool:
        w = self._find_window()
        if w is not None:
            self.visible = not w.is_minimized()
            return self.visible
        if self.window_xid and not xid_alive(self.window_xid):
            self.window_xid = None
        self.visible = False
        return False

    def _apply_opacity_xid(self, xid: int) -> None:
        wid = f"0x{xid:x}"
        val = int(max(0.45, min(1.0, self.opacity)) * 0xFFFFFFFF)
        subprocess.run(
            ["xprop", "-id", wid, "-f", "_NET_WM_WINDOW_OPACITY", "32c", "-set", "_NET_WM_WINDOW_OPACITY", str(val)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )

    def _style_window(self, w: Wnck.Window) -> None:
        xid = w.get_xid()
        self._set_window_xid(xid)
        wid = f"0x{xid:x}"
        x, y, width, height = get_sidebar_rect()
        cmds = [
            ["xprop", "-id", wid, "-f", "_MOTIF_WM_HINTS", "32c", "-set", "_MOTIF_WM_HINTS", "0x2, 0x0, 0x0, 0x0, 0x0"],
            ["wmctrl", "-i", "-r", wid, "-b", "remove,maximized_vert,maximized_horz"],
            ["wmctrl", "-i", "-r", wid, "-b", "add,sticky,above"],
            ["wmctrl", "-i", "-r", wid, "-b", "add,skip_taskbar,skip_pager"],
            ["wmctrl", "-i", "-r", wid, "-e", f"0,{x},{y},{width},{height}"],
        ]
        for cmd in cmds:
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        self._apply_opacity_xid(xid)

    def _launch_chrome(self) -> None:
        if self.launching:
            return
        browser_bin = detect_browser_binary()
        if browser_bin is None:
            print(
                "错误: 未检测到可用的 Chromium 内核浏览器。"
                f"请先安装以下任一浏览器: {', '.join(BROWSER_CANDIDATES)}",
                file=sys.stderr,
                flush=True,
            )
            return
        self.launching = True
        prepare_chrome_profile()
        x, y, width, height = get_sidebar_rect()
        cmd = [
            browser_bin,
            f"--app={APP_URL}",
            f"--user-data-dir={PROFILE_DIR}",
            f"--class={WM_CLASS}",
            "--no-first-run",
            "--no-default-browser-check",
            f"--window-size={width},{height}",
            f"--window-position={x},{y}",
        ]
        try:
            self.chrome_proc = subprocess.Popen(
                cmd,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except OSError as exc:
            self.launching = False
            print(f"错误: 启动浏览器 ({browser_bin}) 失败: {exc}", file=sys.stderr, flush=True)
            return
        self._poll_new_window(time.monotonic() + 8.0)

    def _poll_new_window(self, deadline: float) -> None:
        w = self._find_window()
        if w is not None:
            self.launching = False
            self._set_window_xid(w.get_xid())
            self.visible = True
            self._style_window(w)
            w.unminimize(0)
            w.activate(0)
            self.last_show_ts = time.monotonic()
            for delay_ms in (200, 600, 1200):
                GLib.timeout_add(delay_ms, self._reapply_if_visible)
            self.handle.queue_draw()
            return
        if time.monotonic() < deadline and self.running:
            GLib.timeout_add(120, self._poll_new_window_cb, deadline)
        else:
            self.launching = False

    def _poll_new_window_cb(self, deadline: float) -> bool:
        self._poll_new_window(deadline)
        return False

    def _reapply_if_visible(self) -> bool:
        if self.visible:
            w = self._find_window()
            if w is not None and not w.is_minimized():
                self._style_window(w)
        return False

    # ------------------------------------------------------------------
    # 显隐控制（XWithdrawWindow/XMapWindow：隐藏彻底不占 Plank，音频不断）
    # ------------------------------------------------------------------
    def show(self) -> None:
        w = self._find_window()
        if w is not None:
            self.visible = True
            w.unminimize(0)
            self._style_window(w)
            w.activate(0)
            self.last_show_ts = time.monotonic()
            GLib.timeout_add(180, self._reapply_if_visible)
            self.handle.queue_draw()
            return

        # 窗口已被 withdraw/unmap：先从持久化状态或 X11 窗口树恢复，防止重启守护进程后重复打开新窗口
        if not (self.window_xid and xid_alive(self.window_xid)):
            recovered = load_window_xid()
            if recovered is None:
                xids = find_x11_webncm_xids()
                if xids:
                    recovered = xids[0]
            self._set_window_xid(recovered)

        if self.window_xid and xid_alive(self.window_xid) and self.x11.available():
            self.visible = True
            self.x11.map(self.window_xid)
            self.last_show_ts = time.monotonic()
            self._poll_new_window(time.monotonic() + 3.0)
            return

        self.window_xid = None
        self._launch_chrome()

    def hide(self) -> None:
        w = self._find_window()
        if w is not None:
            self._set_window_xid(w.get_xid())
        if self.window_xid and xid_alive(self.window_xid) and self.x11.available():
            # XWithdrawWindow 让 WM 将窗口移出 _NET_CLIENT_LIST 与 Plank，同时保持进程与音频存活
            self.x11.withdraw(self.window_xid)
            self.visible = False
        elif w is not None and not w.is_minimized():
            w.minimize()
            self.visible = False
        self.handle.queue_draw()

    def toggle(self) -> None:
        if self.is_visible():
            self.hide()
        else:
            self.show()

    def realign(self) -> None:
        w = self._find_window()
        if w is not None:
            self._style_window(w)

    def _is_pointer_inside_sidebar_or_handle(self) -> bool:
        display = Gdk.Display.get_default()
        if display is None:
            return False
        seat = display.get_default_seat()
        if seat is None:
            return False
        pointer = seat.get_pointer()
        if pointer is None:
            return False
        _scr, px, py = pointer.get_position()
        sx, sy, sw, sh = get_sidebar_rect()
        if sx - 4 <= px <= sx + sw + RIGHT_MARGIN + 2 and sy - 4 <= py <= sy + sh + 4:
            return True
        return self.hovered

    def _on_active_window_changed(self, _screen: Wnck.Screen, _prev: Wnck.Window | None) -> None:
        if self.pinned or not self.visible:
            return
        if time.monotonic() - self.last_show_ts < 0.55:
            return
        active = self.screen.get_active_window()
        if active is None:
            return
        cg = (active.get_class_group_name() or "").lower()
        ci = (active.get_class_instance_name() or "").lower()
        if WM_CLASS.lower() in cg or WM_CLASS.lower() in ci:
            return
        if HANDLE_WM_CLASS.lower() in cg or HANDLE_WM_CLASS.lower() in ci:
            return
        if self.blur_timer_id is not None:
            GLib.source_remove(self.blur_timer_id)
        self.blur_timer_id = GLib.timeout_add(240, self._check_blur_hide)

    def _check_blur_hide(self) -> bool:
        self.blur_timer_id = None
        if self.pinned or not self.visible:
            return False
        active = self.screen.get_active_window()
        if active is not None:
            cg = (active.get_class_group_name() or "").lower()
            ci = (active.get_class_instance_name() or "").lower()
            if WM_CLASS.lower() in cg or WM_CLASS.lower() in ci:
                return False
            if HANDLE_WM_CLASS.lower() in cg or HANDLE_WM_CLASS.lower() in ci:
                return False
        if self._is_pointer_inside_sidebar_or_handle():
            return False
        self.hide()
        return False

    # ------------------------------------------------------------------
    # Unix Socket IPC
    # ------------------------------------------------------------------
    def _start_ipc_server(self) -> None:
        if SOCKET_PATH.exists():
            try:
                SOCKET_PATH.unlink()
            except OSError:
                pass
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.bind(str(SOCKET_PATH))
        os.chmod(SOCKET_PATH, 0o600)
        sock.listen(5)
        self.server_sock = sock
        threading.Thread(target=self._ipc_loop, daemon=True).start()

    def _ipc_loop(self) -> None:
        assert self.server_sock is not None
        while self.running:
            try:
                conn, _ = self.server_sock.accept()
            except OSError:
                break
            with conn:
                try:
                    data = conn.recv(128).decode("utf-8", errors="ignore").strip().lower()
                    GLib.idle_add(self._handle_ipc_cmd, data)
                    conn.sendall(b"ok\n")
                except OSError:
                    pass

    def _handle_ipc_cmd(self, cmd: str) -> bool:
        if cmd == "toggle":
            self.toggle()
        elif cmd == "show":
            self.show()
        elif cmd == "hide":
            self.hide()
        elif cmd == "realign":
            self.realign()
        elif cmd == "quit":
            self.quit()
        return False

    def quit(self) -> None:
        if not self.running:
            return
        self.running = False
        if self.server_sock is not None:
            try:
                self.server_sock.close()
            except OSError:
                pass
        if SOCKET_PATH.exists():
            try:
                SOCKET_PATH.unlink()
            except OSError:
                pass
        Gtk.main_quit()


def main() -> int:
    arg = sys.argv[1] if len(sys.argv) > 1 else "--daemon"

    if arg in ("-h", "--help"):
        print("用法: webncm-sidebar [--daemon|--toggle|--show|--hide|--realign|--quit]")
        return 0

    if arg in ("--toggle", "--show", "--hide", "--realign", "--quit"):
        cmd = arg[2:]
        if send_ipc(cmd):
            return 0
        if cmd in ("quit", "hide", "realign"):
            return 0
        subprocess.Popen(
            [sys.argv[0], "--daemon"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        for _ in range(30):
            time.sleep(0.1)
            if send_ipc("show"):
                return 0
        return 1

    if arg == "--daemon":
        if send_ipc("ping", timeout=0.4):
            return 0
        daemon = WebNCMSidebarDaemon()
        signal.signal(signal.SIGTERM, lambda *_: GLib.idle_add(daemon.quit))
        signal.signal(signal.SIGINT, lambda *_: GLib.idle_add(daemon.quit))
        Gtk.main()
        return 0

    print(f"未知参数: {arg}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())

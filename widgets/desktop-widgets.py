#!/usr/bin/env python3
"""Catppuccin Mocha 桌面轻玻璃三卡片套件（GTK3 + Cairo + PangoCairo + Gio D-Bus）

包含 3 张常驻桌面底层卡片（默认左侧竖排，按主显示器分辨率自适应布局）及居中全透明艺术时钟：
1. WeatherTimeCard  ：实时时钟、中文日期、实时天气与未来 3 天预报（Open-Meteo + 自动地理编码）
2. SystemMonitorCard：自动探测 CPU/GPU(NVIDIA/AMD/Intel)/VRAM/功耗/RAM/ZRAM/电池(兼容台式机)与电源档位切换
3. MusicCard        ：MPRIS 音乐控制（深度联动 WebNCM 侧边栏，支持真实专辑封面与点击展开）

交互：
- Alt + 左键拖动任意卡片可调整位置，松开自动保存至 ~/.config/mint-catppuccin-desktop/widgets.json
- 右键任意卡片：刷新天气 / 复位默认左侧布局 / 切换透明度 / 退出服务
- CLI：--daemon / --quit / --reload / --reset-layout / --raise-desktop
"""

from __future__ import annotations

import base64
import hashlib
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
import urllib.parse
import urllib.request
from datetime import datetime
from pathlib import Path

import cairo
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
gi.require_version("Pango", "1.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import Gdk, GdkPixbuf, Gio, GLib, Gtk, Pango, PangoCairo  # noqa: E402

# ---------------------------------------------------------------------------
# 常量与默认配置
# ---------------------------------------------------------------------------
WM_CLASS = "mint-catppuccin-widget"
CONFIG_DIR = Path.home() / ".config" / "mint-catppuccin-desktop"
CONFIG_PATH = CONFIG_DIR / "widgets.json"
ART_CACHE_DIR = Path("/tmp/mint-catppuccin-widget-art")
WEBNCM_BIN = Path.home() / ".local" / "bin" / "webncm-sidebar"

RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
SOCKET_PATH = RUNTIME_DIR / "desktop-widgets.sock"

CARD_WIDTH = 330
WEATHER_CARD_H = 184
MONITOR_CARD_H = 238
MUSIC_CARD_H = 132

DEFAULT_WEATHER_CITY = "北京"
DEFAULT_WEATHER_LAT = 39.9042
DEFAULT_WEATHER_LON = 116.4074

DEFAULT_CONFIG = {
    "glass_alpha": 0.55,
    "weather": {
        "city": DEFAULT_WEATHER_CITY,
        "latitude": DEFAULT_WEATHER_LAT,
        "longitude": DEFAULT_WEATHER_LON,
        "refresh_minutes": 15,
    },
    "center_clock": {
        "enabled": True,
        "y": 96,
        "time_font": "Cinzel",
        "date_font": "Noto Serif CJK SC",
    },
    "positions": {
        "weather": [68, 62],
        "monitor": [68, 260],
        "music": [68, 512],
    },
}

# Catppuccin Mocha 色板 (0..1 RGB)
def hex_rgb(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    return int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0


C_BASE = hex_rgb("#1e1e2e")
C_MANTLE = hex_rgb("#181825")
C_SURFACE0 = hex_rgb("#313244")
C_SURFACE1 = hex_rgb("#45475a")
C_OVERLAY0 = hex_rgb("#6c7086")
C_OVERLAY2 = hex_rgb("#9399b2")
C_SUBTEXT0 = hex_rgb("#a6adc8")
C_TEXT = hex_rgb("#cdd6f4")
C_LAVENDER = hex_rgb("#b4befe")
C_BLUE = hex_rgb("#89b4fa")
C_TEAL = hex_rgb("#94e2d5")
C_GREEN = hex_rgb("#a6e3a1")
C_YELLOW = hex_rgb("#f9e2af")
C_PEACH = hex_rgb("#fab387")
C_RED = hex_rgb("#f38ba8")
C_MAUVE = hex_rgb("#cba6f7")

FONT_MONO = "JetBrainsMono Nerd Font"
FONT_CJK = "Noto Sans CJK SC"

WEEKDAY_ZH = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

# WMO 天气代码 -> (中文简述, Unicode 图标)
WMO_MAP: dict[int, tuple[str, str]] = {
    0: ("晴", "☀"),
    1: ("大部晴朗", "🌤"),
    2: ("多云", "⛅"),
    3: ("阴", "☁"),
    45: ("雾", "🌫"),
    48: ("冻雾", "🌫"),
    51: ("毛毛雨", "🌦"),
    53: ("小雨", "🌦"),
    55: ("中毛毛雨", "🌧"),
    56: ("冻毛毛雨", "🌧"),
    57: ("强冻雨", "🌧"),
    61: ("小雨", "🌦"),
    63: ("中雨", "🌧"),
    65: ("大雨", "🌧"),
    66: ("小冻雨", "🌧"),
    67: ("大冻雨", "🌧"),
    71: ("小雪", "🌨"),
    73: ("中雪", "🌨"),
    75: ("大雪", "❄"),
    77: ("雪粒", "❄"),
    80: ("阵雨", "🌦"),
    81: ("强阵雨", "🌧"),
    82: ("暴雨", "⛈"),
    85: ("阵雪", "🌨"),
    86: ("强阵雪", "❄"),
    95: ("雷阵雨", "⛈"),
    96: ("雷雨冰雹", "⛈"),
    99: ("强雷暴", "⛈"),
}


# ---------------------------------------------------------------------------
# 显示器布局与硬件探测工具
# ---------------------------------------------------------------------------
def get_primary_geometry() -> tuple[int, int, int, int]:
    display = Gdk.Display.get_default()
    if display is not None:
        mon = display.get_primary_monitor()
        if mon is None and display.get_n_monitors() > 0:
            mon = display.get_monitor(0)
        if mon is not None:
            geo = mon.get_geometry()
            return int(geo.x), int(geo.y), int(geo.width), int(geo.height)
    return 0, 0, 1920, 1080


def compute_default_layout() -> tuple[dict[str, list[int]], int]:
    """根据主显示器分辨率计算默认卡片位置与居中时钟 Y 坐标。

    1920x1080 下精确保持：
    - weather: [68, 62]
    - monitor: [68, 260]
    - music:   [68, 512]
    - center_clock.y: 96
    """
    mx, my, mw, mh = get_primary_geometry()
    x = mx + max(20, round(mw * 68 / 1920.0))
    gap = max(12, round(mh * 14 / 1080.0))
    y_weather = max(20, round(mh * 62 / 1080.0))
    y_monitor = y_weather + WEATHER_CARD_H + gap
    y_music = y_monitor + MONITOR_CARD_H + gap

    # 若屏幕较矮，整体上移确保底部留白
    overflow = (y_music + MUSIC_CARD_H + 16) - mh
    if overflow > 0:
        shift = min(overflow, max(0, y_weather - 12))
        y_weather -= shift
        y_monitor -= shift
        y_music -= shift

    clock_y = max(28, round(mh * 96 / 1080.0))
    positions = {
        "weather": [int(x), int(my + y_weather)],
        "monitor": [int(x), int(my + y_monitor)],
        "music": [int(x), int(my + y_music)],
    }
    return positions, int(clock_y)


def _shorten_label(text: str, max_len: int = 16) -> str:
    cleaned = re.sub(r"\s+", " ", text).strip()
    if len(cleaned) <= max_len:
        return cleaned
    return cleaned[: max_len - 1].rstrip() + "…"


def detect_cpu_label() -> str:
    """从 /proc/cpuinfo 自动提取精简 CPU 型号，失败回退 'CPU'。"""
    try:
        cpuinfo = Path("/proc/cpuinfo").read_text(encoding="utf-8", errors="ignore")
        raw = ""
        for line in cpuinfo.splitlines():
            if line.lower().startswith("model name"):
                _, val = line.split(":", 1)
                raw = val.strip()
                break
        if not raw:
            return "CPU"
        cleaned = re.sub(r"@.*$", "", raw)
        patterns = (
            r"\(R\)",
            r"\(TM\)",
            r"\bAMD\b",
            r"\bIntel\b",
            r"\bCore\b",
            r"\bProcessor\b",
            r"\bCPU\b",
            r"\bwith\s+Radeon.*$",
            r"\bwith\s+Iris.*$",
            r"\b\d+-Core\b",
        )
        for pat in patterns:
            cleaned = re.sub(pat, " ", cleaned, flags=re.IGNORECASE)
        cleaned = _shorten_label(cleaned, 16)
        return cleaned or "CPU"
    except Exception:
        return "CPU"


def _shorten_gpu_name(raw: str) -> str:
    cleaned = raw
    for pat in (
        r"\(R\)",
        r"\(TM\)",
        r"\bNVIDIA\b",
        r"\bGeForce\b",
        r"\bLaptop\s+GPU\b",
        r"\bMobile\b",
        r"\bMax-Q\b",
        r"\bDesign\b",
        r"\bSeries\b",
    ):
        cleaned = re.sub(pat, " ", cleaned, flags=re.IGNORECASE)
    return _shorten_label(cleaned, 16) or "GPU"


def _safe_float(val: str | None) -> float | None:
    if val is None:
        return None
    s = val.strip()
    if not s or s.upper() in ("N/A", "[N/A]", "NOT SUPPORTED", "[NOT SUPPORTED]"):
        return None
    try:
        return float(s)
    except ValueError:
        return None


def _read_int_file(path: Path) -> int | None:
    try:
        if path.exists():
            return int(path.read_text(encoding="utf-8").strip())
    except Exception:
        return None
    return None


def _read_drm_gpu_info() -> dict | None:
    drm_root = Path("/sys/class/drm")
    if not drm_root.exists():
        return None
    candidates = sorted(drm_root.glob("card[0-9]"))
    for card in candidates:
        dev = card / "device"
        if not dev.exists():
            continue
        driver = ""
        uevent = dev / "uevent"
        try:
            for line in uevent.read_text(encoding="utf-8", errors="ignore").splitlines():
                if line.startswith("DRIVER="):
                    driver = line.split("=", 1)[1].strip().lower()
                    break
        except Exception:
            pass

        busy_raw = _read_int_file(dev / "gpu_busy_percent")
        vram_used = _read_int_file(dev / "mem_info_vram_used")
        vram_total = _read_int_file(dev / "mem_info_vram_total")

        temp_c: float | None = None
        power_w: float | None = None
        if driver in ("amdgpu", "i915", "xe") or busy_raw is not None:
            hwmon_root = dev / "hwmon"
            if hwmon_root.exists():
                for hw in sorted(hwmon_root.glob("hwmon*")):
                    t_raw = _read_int_file(hw / "temp1_input")
                    if t_raw is not None and temp_c is None:
                        temp_c = t_raw / 1000.0
                    p_raw = _read_int_file(hw / "power1_average")
                    if p_raw is None:
                        p_raw = _read_int_file(hw / "power1_input")
                    if p_raw is not None and power_w is None:
                        power_w = p_raw / 1_000_000.0

        if busy_raw is None and temp_c is None and vram_total is None:
            continue

        if driver == "amdgpu":
            label = "AMD GPU"
        elif driver in ("i915", "xe"):
            label = "Intel GPU"
        else:
            label = "GPU"

        return {
            "available": True,
            "source": "sysfs",
            "label": label,
            "pct": float(busy_raw) if busy_raw is not None else None,
            "temp": temp_c,
            "vram_used_gb": (vram_used / (1024**3)) if vram_used is not None else None,
            "vram_total_gb": (vram_total / (1024**3)) if vram_total is not None else None,
            "power": power_w,
        }
    return None


def detect_gpu_info() -> dict:
    """优先通过 nvidia-smi 读取独显信息，其次扫描 /sys/class/drm，不可用则返回占位结果。"""
    nvidia_smi = shutil.which("nvidia-smi")
    if nvidia_smi:
        try:
            out = subprocess.check_output(
                [
                    nvidia_smi,
                    "--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw",
                    "--format=csv,noheader,nounits",
                ],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=3,
            ).strip()
            if out:
                parts = [p.strip() for p in out.splitlines()[0].split(",")]
                if len(parts) >= 5:
                    mem_used = _safe_float(parts[3])
                    mem_total = _safe_float(parts[4])
                    return {
                        "available": True,
                        "source": "nvidia",
                        "label": _shorten_gpu_name(parts[0]),
                        "pct": _safe_float(parts[1]),
                        "temp": _safe_float(parts[2]),
                        "vram_used_gb": (mem_used / 1024.0) if mem_used is not None else None,
                        "vram_total_gb": (mem_total / 1024.0) if mem_total is not None else None,
                        "power": _safe_float(parts[5]) if len(parts) >= 6 else None,
                    }
        except Exception:
            pass

    sysfs_info = _read_drm_gpu_info()
    if sysfs_info is not None:
        return sysfs_info

    return {
        "available": False,
        "source": "none",
        "label": "GPU",
        "pct": None,
        "temp": None,
        "vram_used_gb": None,
        "vram_total_gb": None,
        "power": None,
    }


def detect_battery_info() -> dict:
    """动态扫描 /sys/class/power_supply/BAT*；无电池时优雅标记为桌面交流供电。"""
    ps_root = Path("/sys/class/power_supply")
    if ps_root.exists():
        st_map = {
            "Charging": "充电中",
            "Discharging": "放电中",
            "Not charging": "供电保护",
            "Full": "已充满",
        }
        for bat in sorted(ps_root.glob("BAT*")):
            cap_file = bat / "capacity"
            if not cap_file.exists():
                continue
            try:
                pct = int(cap_file.read_text(encoding="utf-8").strip())
                raw_st = (bat / "status").read_text(encoding="utf-8").strip() if (bat / "status").exists() else ""
                return {
                    "present": True,
                    "pct": max(0, min(100, pct)),
                    "status": st_map.get(raw_st, raw_st or "未知"),
                }
            except Exception:
                continue
    return {"present": False, "pct": 0, "status": "交流供电 · 桌面端"}


# ---------------------------------------------------------------------------
# 配置与通用绘图函数
# ---------------------------------------------------------------------------
def load_config() -> dict:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    default_positions, default_clock_y = compute_default_layout()
    merged = json.loads(json.dumps(DEFAULT_CONFIG))
    merged["positions"] = default_positions
    merged["center_clock"]["y"] = default_clock_y

    if CONFIG_PATH.exists():
        try:
            data = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
            if isinstance(data.get("glass_alpha"), (int, float)):
                merged["glass_alpha"] = max(0.15, min(0.95, float(data["glass_alpha"])))
            if isinstance(data.get("weather"), dict):
                merged["weather"].update(data["weather"])
            if isinstance(data.get("center_clock"), dict):
                merged["center_clock"].update(data["center_clock"])
            if isinstance(data.get("positions"), dict):
                for k in ("weather", "monitor", "music"):
                    pos = data["positions"].get(k)
                    if isinstance(pos, list) and len(pos) == 2:
                        merged["positions"][k] = [int(pos[0]), int(pos[1])]
            return merged
        except Exception:
            pass
    save_config(merged)
    return merged


def save_config(cfg: dict) -> None:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    CONFIG_PATH.write_text(json.dumps(cfg, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def send_ipc(cmd: str, timeout: float = 1.0) -> bool:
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


def rounded_rect_path(ctx: cairo.Context, x: float, y: float, w: float, h: float, r: float) -> None:
    r = max(0.0, min(r, w / 2.0, h / 2.0))
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()


def draw_text(
    ctx: cairo.Context,
    text: str,
    x: float,
    y: float,
    font_desc_str: str,
    color: tuple[float, float, float],
    alpha: float = 1.0,
    max_width: float | None = None,
    align: str = "left",
) -> tuple[float, float]:
    layout = PangoCairo.create_layout(ctx)
    layout.set_text(text, -1)
    desc = Pango.FontDescription(font_desc_str)
    layout.set_font_description(desc)
    if max_width is not None:
        layout.set_width(int(max_width * Pango.SCALE))
        layout.set_ellipsize(Pango.EllipsizeMode.END)
    if align == "center":
        layout.set_alignment(Pango.Alignment.CENTER)
    elif align == "right":
        layout.set_alignment(Pango.Alignment.RIGHT)
    _ink, logical = layout.get_pixel_extents()
    tx = x
    if align == "right" and max_width is None:
        tx = x - logical.width
    elif align == "center" and max_width is None:
        tx = x - logical.width / 2.0
    ctx.save()
    ctx.move_to(tx, y)
    ctx.set_source_rgba(color[0], color[1], color[2], alpha)
    PangoCairo.show_layout(ctx, layout)
    ctx.restore()
    return float(logical.width), float(logical.height)


def draw_progress_bar(
    ctx: cairo.Context,
    x: float,
    y: float,
    w: float,
    h: float,
    ratio: float,
    color: tuple[float, float, float],
) -> None:
    ratio = max(0.0, min(1.0, ratio))
    r = h / 2.0
    rounded_rect_path(ctx, x, y, w, h, r)
    ctx.set_source_rgba(C_SURFACE0[0], C_SURFACE0[1], C_SURFACE0[2], 0.58)
    ctx.fill()
    if ratio > 0.01:
        fill_w = max(h, w * ratio)
        rounded_rect_path(ctx, x, y, fill_w, h, r)
        ctx.set_source_rgba(color[0], color[1], color[2], 0.92)
        ctx.fill()


def temp_color(temp: float | None, default: tuple[float, float, float]) -> tuple[float, float, float]:
    if temp is None:
        return C_SUBTEXT0
    if temp >= 84:
        return C_RED
    if temp >= 75:
        return C_PEACH
    return default


def format_duration(seconds: float) -> str:
    s = max(0, int(seconds))
    m, sec = divmod(s, 60)
    return f"{m}:{sec:02d}"


def format_uptime(seconds: float) -> str:
    total_m = int(seconds // 60)
    d, rem = divmod(total_m, 1440)
    h, m = divmod(rem, 60)
    if d > 0:
        return f"{d}天{h}小时"
    if h > 0:
        return f"{h}小时{m}分"
    return f"{m}分钟"


def point_in_rect(px: float, py: float, rect: tuple[float, float, float, float] | None) -> bool:
    if rect is None:
        return False
    rx, ry, rw, rh = rect
    return rx <= px <= rx + rw and ry <= py <= ry + rh


# ---------------------------------------------------------------------------
# 基类：半透明轻玻璃桌面底层卡片
# ---------------------------------------------------------------------------
class GlassCard(Gtk.Window):
    def __init__(self, app: "WidgetApp", card_id: str, width: int, height: int) -> None:
        super().__init__(type=Gtk.WindowType.TOPLEVEL)
        self.app = app
        self.card_id = card_id
        self.card_w = width
        self.card_h = height
        self.dragging = False
        self.drag_offset = (0.0, 0.0)
        self.hover_pos: tuple[float, float] | None = None

        self.set_title(f"Desktop Widget - {card_id}")
        self.set_wmclass(WM_CLASS, WM_CLASS)
        self.set_decorated(False)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)
        self.set_keep_below(True)
        self.stick()
        self.set_accept_focus(False)
        self.set_resizable(False)
        self.set_app_paintable(True)
        self.set_type_hint(Gdk.WindowTypeHint.DESKTOP)
        self.set_size_request(width, height)

        visual = self.get_screen().get_rgba_visual()
        if visual is not None and self.get_screen().is_composited():
            self.set_visual(visual)

        self.add_events(
            Gdk.EventMask.BUTTON_PRESS_MASK
            | Gdk.EventMask.BUTTON_RELEASE_MASK
            | Gdk.EventMask.POINTER_MOTION_MASK
            | Gdk.EventMask.LEAVE_NOTIFY_MASK
        )
        self.connect("draw", self._on_draw)
        self.connect("button-press-event", self._on_button_press)
        self.connect("button-release-event", self._on_button_release)
        self.connect("motion-notify-event", self._on_motion)
        self.connect("leave-notify-event", self._on_leave)
        self.connect("realize", lambda *_: GLib.timeout_add(120, self.apply_ewmh_hints))

        x, y = app.config["positions"].get(card_id, DEFAULT_CONFIG["positions"][card_id])
        self.move(int(x), int(y))

    def apply_ewmh_hints(self) -> bool:
        gdk_win = self.get_window()
        if gdk_win is None:
            return False
        try:
            xid = gdk_win.get_xid()
        except Exception:
            return False
        wid = f"0x{xid:x}"
        # 分两次调用，避免 EWMH 单次仅接受 2 个状态属性的限制
        for cmd in (
            ["wmctrl", "-i", "-r", wid, "-b", "add,below,sticky"],
            ["wmctrl", "-i", "-r", wid, "-b", "add,skip_taskbar,skip_pager"],
        ):
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        try:
            gdk_win.raise_()
        except Exception:
            pass
        return False

    def _on_draw(self, widget: Gtk.Widget, ctx: cairo.Context) -> bool:
        ctx.set_operator(cairo.OPERATOR_CLEAR)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)

        w = float(self.card_w)
        h = float(self.card_h)
        r = 18.0
        alpha = float(self.app.config.get("glass_alpha", 0.55))

        # 轻玻璃暗色圆角背景
        rounded_rect_path(ctx, 0.5, 0.5, w - 1.0, h - 1.0, r)
        grad = cairo.LinearGradient(0, 0, 0, h)
        grad.add_color_stop_rgba(0, C_BASE[0], C_BASE[1], C_BASE[2], min(0.95, alpha + 0.04))
        grad.add_color_stop_rgba(1, C_MANTLE[0], C_MANTLE[1], C_MANTLE[2], alpha)
        ctx.set_source(grad)
        ctx.fill_preserve()

        # 淡紫细外框
        ctx.set_source_rgba(C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.24)
        ctx.set_line_width(1.0)
        ctx.stroke()

        # 顶部柔和玻璃高光细线
        ctx.save()
        ctx.move_to(r, 1.5)
        ctx.line_to(w - r, 1.5)
        hi = cairo.LinearGradient(r, 0, w - r, 0)
        hi.add_color_stop_rgba(0, C_TEXT[0], C_TEXT[1], C_TEXT[2], 0.0)
        hi.add_color_stop_rgba(0.5, C_TEXT[0], C_TEXT[1], C_TEXT[2], 0.16)
        hi.add_color_stop_rgba(1, C_TEXT[0], C_TEXT[1], C_TEXT[2], 0.0)
        ctx.set_source(hi)
        ctx.set_line_width(1.0)
        ctx.stroke()
        ctx.restore()

        self.draw_content(ctx, w, h)
        return True

    def draw_content(self, ctx: cairo.Context, w: float, h: float) -> None:
        raise NotImplementedError

    def on_card_click(self, x: float, y: float) -> None:
        pass

    def _on_button_press(self, _w: Gtk.Widget, event: Gdk.EventButton) -> bool:
        if event.button == 3:
            self.app.show_context_menu(event)
            return True
        if event.button == 1:
            if event.state & Gdk.ModifierType.MOD1_MASK:
                # Alt + 左键拖动卡片
                self.dragging = True
                self.drag_offset = (event.x, event.y)
                return True
            self.on_card_click(event.x, event.y)
            return True
        return False

    def _on_motion(self, _w: Gtk.Widget, event: Gdk.EventMotion) -> bool:
        if self.dragging:
            nx = int(event.x_root - self.drag_offset[0])
            ny = int(event.y_root - self.drag_offset[1])
            self.move(nx, ny)
            return True
        self.hover_pos = (event.x, event.y)
        self.queue_draw()
        return False

    def _on_leave(self, *_args) -> bool:
        self.hover_pos = None
        self.queue_draw()
        return False

    def _on_button_release(self, _w: Gtk.Widget, event: Gdk.EventButton) -> bool:
        if self.dragging and event.button == 1:
            self.dragging = False
            nx, ny = self.get_position()
            self.app.config["positions"][self.card_id] = [int(nx), int(ny)]
            save_config(self.app.config)
            return True
        return False


# ---------------------------------------------------------------------------
# 壁纸居中全透明艺术时钟（无背景、无边框、完全鼠标穿透不可互动）
# ---------------------------------------------------------------------------
class CenterClockCard(Gtk.Window):
    WIDTH = 620
    HEIGHT = 168

    def __init__(self, app: "WidgetApp") -> None:
        super().__init__(type=Gtk.WindowType.TOPLEVEL)
        self.app = app
        self.set_title("Desktop Widget - center-clock")
        self.set_wmclass(WM_CLASS, WM_CLASS)
        self.set_decorated(False)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)
        self.set_keep_below(True)
        self.stick()
        self.set_accept_focus(False)
        self.set_resizable(False)
        self.set_app_paintable(True)
        self.set_type_hint(Gdk.WindowTypeHint.DESKTOP)
        self.set_size_request(self.WIDTH, self.HEIGHT)

        visual = self.get_screen().get_rgba_visual()
        if visual is not None and self.get_screen().is_composited():
            self.set_visual(visual)

        self.connect("draw", self._on_draw)
        self.connect("realize", self._on_realize)
        display = Gdk.Display.get_default()
        if display is not None:
            scr = display.get_default_screen()
            scr.connect("monitors-changed", lambda *_: self.reposition())
            scr.connect("size-changed", lambda *_: self.reposition())

        self.reposition()
        GLib.timeout_add_seconds(1, self._tick)

    def _tick(self) -> bool:
        self.queue_draw()
        return True

    def _on_realize(self, *_args) -> None:
        self.apply_click_through()
        GLib.timeout_add(150, self.apply_ewmh_hints)

    def apply_click_through(self) -> None:
        empty = cairo.Region()
        try:
            self.input_shape_combine_region(empty)
        except Exception:
            pass
        gdk_win = self.get_window()
        if gdk_win is not None:
            try:
                gdk_win.input_shape_combine_region(empty, 0, 0)
            except Exception:
                pass

    def apply_ewmh_hints(self) -> bool:
        self.apply_click_through()
        gdk_win = self.get_window()
        if gdk_win is None:
            return False
        try:
            wid = f"0x{gdk_win.get_xid():x}"
        except Exception:
            return False
        for cmd in (
            ["wmctrl", "-i", "-r", wid, "-b", "add,below,sticky"],
            ["wmctrl", "-i", "-r", wid, "-b", "add,skip_taskbar,skip_pager"],
        ):
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        try:
            gdk_win.raise_()
        except Exception:
            pass
        return False

    def reposition(self) -> None:
        mx, my, mw, _mh = get_primary_geometry()
        _positions, default_clock_y = compute_default_layout()
        cfg = self.app.config.get("center_clock", DEFAULT_CONFIG["center_clock"])
        x = mx + (mw - self.WIDTH) // 2
        y = my + int(cfg.get("y", default_clock_y))
        self.move(x, y)

    def _draw_spaced_centered(
        self,
        ctx: cairo.Context,
        text: str,
        cx: float,
        y: float,
        font_family: str,
        size_pt: float,
        letter_spacing_pt: float,
        color: tuple[float, float, float],
        alpha: float,
        weight: Pango.Weight = Pango.Weight.NORMAL,
    ) -> float:
        layout = PangoCairo.create_layout(ctx)
        desc = Pango.FontDescription()
        desc.set_family(font_family)
        desc.set_size(int(size_pt * Pango.SCALE))
        desc.set_weight(weight)
        layout.set_font_description(desc)
        attrs = Pango.AttrList()
        attrs.insert(Pango.attr_letter_spacing_new(int(letter_spacing_pt * Pango.SCALE)))
        layout.set_attributes(attrs)
        layout.set_text(text, -1)
        _ink, logical = layout.get_pixel_extents()
        tx = cx - logical.width / 2.0

        # 柔和双层阴影：暗底立体阴影 + 淡紫星光微晕
        for ox, oy, sc, sa in (
            (0, 4, (0.04, 0.04, 0.09), 0.55),
            (0, 1, (0.06, 0.06, 0.12), 0.42),
            (0, 0, C_LAVENDER, 0.20),
        ):
            ctx.save()
            ctx.move_to(tx + ox, y + oy)
            ctx.set_source_rgba(sc[0], sc[1], sc[2], sa * alpha)
            PangoCairo.show_layout(ctx, layout)
            ctx.restore()

        ctx.save()
        ctx.move_to(tx, y)
        ctx.set_source_rgba(color[0], color[1], color[2], alpha)
        PangoCairo.show_layout(ctx, layout)
        ctx.restore()
        return float(logical.height)

    def _on_draw(self, _widget: Gtk.Widget, ctx: cairo.Context) -> bool:
        ctx.set_operator(cairo.OPERATOR_CLEAR)
        ctx.paint()
        ctx.set_operator(cairo.OPERATOR_OVER)

        now = datetime.now()
        cx = self.WIDTH / 2.0
        cfg = self.app.config.get("center_clock", DEFAULT_CONFIG["center_clock"])
        time_font = str(cfg.get("time_font", "Cinzel"))
        date_font = str(cfg.get("date_font", "Noto Serif CJK SC"))

        time_str = now.strftime("%H : %M")
        self._draw_spaced_centered(
            ctx,
            time_str,
            cx,
            10,
            time_font,
            60,
            10,
            hex_rgb("#ebf0ff"),
            0.94,
            weight=Pango.Weight.MEDIUM,
        )

        # 极细居中渐变淡紫微光线
        line_w = 180.0
        grad = cairo.LinearGradient(cx - line_w / 2, 0, cx + line_w / 2, 0)
        grad.add_color_stop_rgba(0, C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.0)
        grad.add_color_stop_rgba(0.5, C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.55)
        grad.add_color_stop_rgba(1, C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.0)
        ctx.set_source(grad)
        ctx.set_line_width(1.2)
        ctx.move_to(cx - line_w / 2, 114)
        ctx.line_to(cx + line_w / 2, 114)
        ctx.stroke()

        weekday_full = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
        date_str = f"{now.year}年{now.month:02d}月{now.day:02d}日  ·  {weekday_full[now.weekday()]}"
        self._draw_spaced_centered(
            ctx,
            date_str,
            cx,
            124,
            date_font,
            13.5,
            2.2,
            C_TEXT,
            0.88,
            weight=Pango.Weight.NORMAL,
        )
        return True


# ---------------------------------------------------------------------------
# 卡片 1：时间 & 实时天气（支持 Open-Meteo 自动地理编码）
# ---------------------------------------------------------------------------
class WeatherTimeCard(GlassCard):
    def __init__(self, app: "WidgetApp") -> None:
        super().__init__(app, "weather", CARD_WIDTH, WEATHER_CARD_H)
        self.weather_data: dict | None = None
        self.weather_error = False
        self.fetching = False
        self.refresh_rect = (CARD_WIDTH - 38, 100, 24, 22)
        self.last_fetch_ts = 0.0

        GLib.timeout_add_seconds(1, self._tick_clock)
        self.trigger_fetch()

    def _tick_clock(self) -> bool:
        self.queue_draw()
        interval = max(5, int(self.app.config["weather"].get("refresh_minutes", 15))) * 60
        if time.monotonic() - self.last_fetch_ts >= interval:
            self.trigger_fetch()
        return True

    def trigger_fetch(self) -> None:
        if self.fetching:
            return
        self.fetching = True
        self.last_fetch_ts = time.monotonic()
        self.queue_draw()
        t = threading.Thread(target=self._fetch_worker, daemon=True)
        t.start()

    def _geocode_city(self, city: str) -> tuple[float, float] | None:
        query = urllib.parse.urlencode({"name": city, "count": 1, "language": "zh", "format": "json"})
        url = f"https://geocoding-api.open-meteo.com/v1/search?{query}"
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "mint-catppuccin-desktop-widgets/1.0"})
            with urllib.request.urlopen(req, timeout=8) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
            results = payload.get("results") or []
            if results:
                first = results[0]
                lat = first.get("latitude")
                lon = first.get("longitude")
                if isinstance(lat, (int, float)) and isinstance(lon, (int, float)):
                    return round(float(lat), 5), round(float(lon), 5)
        except Exception:
            pass
        return None

    def _resolve_coordinates(self, wcfg: dict) -> tuple[float, float, bool]:
        city = str(wcfg.get("city") or DEFAULT_WEATHER_CITY).strip() or DEFAULT_WEATHER_CITY
        raw_lat = wcfg.get("latitude")
        raw_lon = wcfg.get("longitude")

        need_geocode = False
        lat = DEFAULT_WEATHER_LAT
        lon = DEFAULT_WEATHER_LON

        if raw_lat is None or raw_lon is None or str(raw_lat).strip() == "" or str(raw_lon).strip() == "":
            need_geocode = True
        else:
            try:
                lat = float(raw_lat)
                lon = float(raw_lon)
                if (
                    city != DEFAULT_WEATHER_CITY
                    and abs(lat - DEFAULT_WEATHER_LAT) < 1e-4
                    and abs(lon - DEFAULT_WEATHER_LON) < 1e-4
                ):
                    need_geocode = True
            except (TypeError, ValueError):
                need_geocode = True

        if need_geocode:
            resolved = self._geocode_city(city)
            if resolved is not None:
                return resolved[0], resolved[1], True
        return lat, lon, False

    def _fetch_worker(self) -> None:
        wcfg = dict(self.app.config.get("weather") or {})
        lat, lon, geocoded = self._resolve_coordinates(wcfg)
        url = (
            f"https://api.open-meteo.com/v1/forecast?"
            f"latitude={lat}&longitude={lon}"
            f"&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m"
            f"&daily=weather_code,temperature_2m_max,temperature_2m_min"
            f"&timezone=auto&forecast_days=4"
        )
        ok_data = None
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "mint-catppuccin-desktop-widgets/1.0"})
            with urllib.request.urlopen(req, timeout=8) as resp:
                ok_data = json.loads(resp.read().decode("utf-8"))
        except Exception:
            ok_data = None

        def apply() -> bool:
            self.fetching = False
            if geocoded:
                self.app.config.setdefault("weather", {})
                self.app.config["weather"]["latitude"] = lat
                self.app.config["weather"]["longitude"] = lon
                save_config(self.app.config)
            if ok_data and "current" in ok_data:
                self.weather_data = ok_data
                self.weather_error = False
            else:
                self.weather_error = self.weather_data is None
            self.queue_draw()
            return False

        GLib.idle_add(apply)

    def on_card_click(self, x: float, y: float) -> None:
        if point_in_rect(x, y, self.refresh_rect) or self.weather_error:
            self.trigger_fetch()

    def draw_content(self, ctx: cairo.Context, w: float, h: float) -> None:
        now = datetime.now()
        city = str(self.app.config["weather"].get("city") or DEFAULT_WEATHER_CITY)

        # 左侧时间 + 中文日期
        hm = now.strftime("%H:%M")
        sec = now.strftime(":%S")
        tw, _ = draw_text(ctx, hm, 18, 18, f"{FONT_MONO} Bold 25", C_TEXT)
        draw_text(ctx, sec, 18 + tw + 1, 31, f"{FONT_MONO} 11", C_OVERLAY2)
        date_str = f"{now.month}月{now.day}日 · {WEEKDAY_ZH[now.weekday()]}"
        draw_text(ctx, date_str, 20, 68, f"{FONT_CJK} 10.2", C_SUBTEXT0)

        # 右侧当前天气（先测温度宽度，确保图标绝不重叠）
        if self.weather_data and "current" in self.weather_data:
            cur = self.weather_data["current"]
            code = int(cur.get("weather_code", 0))
            desc, icon = WMO_MAP.get(code, ("未知", "☁"))
            temp = cur.get("temperature_2m")
            temp_s = f"{temp:.1f}°" if isinstance(temp, (int, float)) else "--°"
            temp_w, _ = draw_text(ctx, temp_s, w - 18, 22, f"{FONT_MONO} Bold 18.5", C_TEXT, align="right")
            draw_text(ctx, icon, w - 18 - temp_w - 8, 21, "Sans 18", C_LAVENDER, align="right")
            draw_text(ctx, desc, w - 18, 60, f"{FONT_CJK} 9.8", C_LAVENDER, align="right")
        else:
            msg = "点击重试" if self.weather_error else "加载中…"
            draw_text(ctx, msg, w - 18, 34, f"{FONT_CJK} 10", C_OVERLAY2, align="right")

        # 中部分隔线
        ctx.set_source_rgba(C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.14)
        ctx.set_line_width(1.0)
        ctx.move_to(18, 96)
        ctx.line_to(w - 18, 96)
        ctx.stroke()

        # 城市 + 体感/湿度/风速 + 刷新按钮
        if self.weather_data and "current" in self.weather_data:
            cur = self.weather_data["current"]
            app_t = cur.get("apparent_temperature")
            hum = cur.get("relative_humidity_2m")
            wind = cur.get("wind_speed_10m")
            parts = [city]
            if isinstance(app_t, (int, float)):
                parts.append(f"体感 {app_t:.0f}°")
            if isinstance(hum, (int, float)):
                parts.append(f"湿度 {hum:.0f}%")
            if isinstance(wind, (int, float)):
                parts.append(f"风 {wind:.1f}km/h")
            info = " · ".join(parts)
        else:
            info = f"{city} · Open-Meteo 实时天气"
        draw_text(ctx, info, 18, 105, f"{FONT_CJK} 9.2", C_SUBTEXT0, max_width=w - 58)

        # 刷新图标按钮
        self.refresh_rect = (w - 38, 100, 24, 22)
        rx, ry, rw, rh = self.refresh_rect
        hover_r = self.hover_pos is not None and point_in_rect(*self.hover_pos, self.refresh_rect)
        if hover_r:
            rounded_rect_path(ctx, rx, ry, rw, rh, 6)
            ctx.set_source_rgba(C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.18)
            ctx.fill()
        draw_text(
            ctx,
            "↻",
            rx + rw / 2,
            ry + 1,
            "Sans 11",
            C_LAVENDER if (hover_r or self.fetching) else C_OVERLAY2,
            align="center",
        )

        # 未来 3 天预报
        daily = (self.weather_data or {}).get("daily") or {}
        times = daily.get("time") or []
        codes = daily.get("weather_code") or []
        tmaxs = daily.get("temperature_2m_max") or []
        tmins = daily.get("temperature_2m_min") or []
        col_w = (w - 36) / 3.0
        for idx in range(3):
            di = idx + 1
            cx = 18 + idx * col_w
            rounded_rect_path(ctx, cx + 2, 128, col_w - 4, 44, 10)
            ctx.set_source_rgba(C_SURFACE0[0], C_SURFACE0[1], C_SURFACE0[2], 0.34)
            ctx.fill()
            if di < len(times):
                try:
                    dt = datetime.strptime(times[di], "%Y-%m-%d")
                    label = "明天" if idx == 0 else WEEKDAY_ZH[dt.weekday()]
                except ValueError:
                    label = f"+{di}天"
                _d, ico = WMO_MAP.get(int(codes[di]) if di < len(codes) else 0, ("", "☁"))
                lo = tmins[di] if di < len(tmins) and isinstance(tmins[di], (int, float)) else 0
                hi = tmaxs[di] if di < len(tmaxs) and isinstance(tmaxs[di], (int, float)) else 0
                draw_text(ctx, label, cx + col_w / 2, 132, f"{FONT_CJK} 8.5", C_SUBTEXT0, align="center")
                draw_text(ctx, f"{ico} {lo:.0f}°/{hi:.0f}°", cx + col_w / 2, 150, f"{FONT_MONO} 8.8", C_TEXT, align="center")
            else:
                draw_text(ctx, "--", cx + col_w / 2, 142, f"{FONT_MONO} 9", C_OVERLAY0, align="center")


# ---------------------------------------------------------------------------
# 卡片 2：通用系统性能监控（自动探测硬件与电池/桌面供电）
# ---------------------------------------------------------------------------
class SystemMonitorCard(GlassCard):
    PROFILES = ("power-saver", "balanced", "performance")
    PROFILE_META = {
        "power-saver": ("Power Saver", C_GREEN),
        "balanced": ("Balanced", C_BLUE),
        "performance": ("Performance", C_PEACH),
    }

    def __init__(self, app: "WidgetApp") -> None:
        super().__init__(app, "monitor", CARD_WIDTH, MONITOR_CARD_H)
        self.prev_cpu: tuple[int, int] | None = None
        self.cpu_label = detect_cpu_label()
        initial_gpu = detect_gpu_info()
        initial_bat = detect_battery_info()
        self.stats = {
            "cpu_pct": 0.0,
            "cpu_temp": None,
            "gpu_available": initial_gpu["available"],
            "gpu_label": initial_gpu["label"],
            "gpu_pct": initial_gpu["pct"],
            "gpu_temp": initial_gpu["temp"],
            "vram_used_gb": initial_gpu["vram_used_gb"],
            "vram_total_gb": initial_gpu["vram_total_gb"],
            "gpu_power": initial_gpu["power"],
            "ram_pct": 0.0,
            "ram_used_gb": 0.0,
            "ram_total_gb": 0.0,
            "zram_mb": 0.0,
            "bat_present": initial_bat["present"],
            "bat_pct": initial_bat["pct"],
            "bat_status": initial_bat["status"],
            "power_profile": "balanced",
            "uptime": "--",
        }
        self.profile_rect = (CARD_WIDTH - 112, 14, 94, 22)
        self.sampling = False
        self._trigger_sample()
        GLib.timeout_add_seconds(2, self._tick)

    def _tick(self) -> bool:
        self._trigger_sample()
        return True

    def _trigger_sample(self) -> None:
        if self.sampling:
            return
        self.sampling = True
        threading.Thread(target=self._sample_worker, daemon=True).start()

    def _read_cpu_pct(self) -> float:
        try:
            line = Path("/proc/stat").read_text(encoding="utf-8").splitlines()[0]
            parts = [int(x) for x in line.split()[1:9]]
            idle = parts[3] + parts[4]
            total = sum(parts)
            if self.prev_cpu is None:
                self.prev_cpu = (idle, total)
                return float(self.stats["cpu_pct"])
            d_idle = idle - self.prev_cpu[0]
            d_total = total - self.prev_cpu[1]
            self.prev_cpu = (idle, total)
            if d_total > 0:
                return max(0.0, min(100.0, 100.0 * (1.0 - d_idle / d_total)))
        except Exception:
            pass
        return 0.0

    def _read_cpu_temp(self) -> float | None:
        fallback = None
        hwmon_root = Path("/sys/class/hwmon")
        if not hwmon_root.exists():
            return None
        for hw in sorted(hwmon_root.glob("hwmon*")):
            try:
                name = (hw / "name").read_text(encoding="utf-8").strip()
                tfile = hw / "temp1_input"
                if not tfile.exists():
                    continue
                val = int(tfile.read_text(encoding="utf-8").strip()) / 1000.0
                if name in ("k10temp", "zenpower", "coretemp"):
                    return val
                if name == "acpitz" and fallback is None:
                    fallback = val
            except Exception:
                continue
        return fallback

    def _sample_worker(self) -> None:
        s = dict(self.stats)
        s["cpu_pct"] = self._read_cpu_pct()
        s["cpu_temp"] = self._read_cpu_temp()

        # GPU（NVIDIA -> DRM sysfs -> 优雅 N/A）
        gpu = detect_gpu_info()
        s["gpu_available"] = gpu["available"]
        s["gpu_label"] = gpu["label"]
        s["gpu_pct"] = gpu["pct"]
        s["gpu_temp"] = gpu["temp"]
        s["vram_used_gb"] = gpu["vram_used_gb"]
        s["vram_total_gb"] = gpu["vram_total_gb"]
        s["gpu_power"] = gpu["power"]

        # RAM
        try:
            meminfo = {}
            for line in Path("/proc/meminfo").read_text(encoding="utf-8").splitlines():
                k, rest = line.split(":", 1)
                meminfo[k] = int(rest.strip().split()[0])  # kB
            total = max(1, meminfo.get("MemTotal", 1))
            avail = meminfo.get("MemAvailable", 0)
            used = max(0, total - avail)
            s["ram_total_gb"] = total / (1024 * 1024)
            s["ram_used_gb"] = used / (1024 * 1024)
            s["ram_pct"] = 100.0 * used / total
        except Exception:
            pass

        # ZRAM
        try:
            zram_kb = 0
            for line in Path("/proc/swaps").read_text(encoding="utf-8").splitlines()[1:]:
                if "zram" in line:
                    cols = line.split()
                    if len(cols) >= 4:
                        zram_kb += int(cols[3])
            s["zram_mb"] = zram_kb / 1024.0
        except Exception:
            pass

        # 电池（动态扫描 BAT*，无电池时显示桌面交流供电）
        bat = detect_battery_info()
        s["bat_present"] = bat["present"]
        s["bat_pct"] = bat["pct"]
        s["bat_status"] = bat["status"]

        # 电源档位
        try:
            prof = subprocess.check_output(
                ["powerprofilesctl", "get"],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=2,
            ).strip()
            if prof in self.PROFILE_META:
                s["power_profile"] = prof
        except Exception:
            pass

        # 运行时长
        try:
            up_sec = float(Path("/proc/uptime").read_text(encoding="utf-8").split()[0])
            s["uptime"] = format_uptime(up_sec)
        except Exception:
            pass

        def apply() -> bool:
            self.stats = s
            self.sampling = False
            self.queue_draw()
            return False

        GLib.idle_add(apply)

    def on_card_click(self, x: float, y: float) -> None:
        if point_in_rect(x, y, self.profile_rect):
            cur = self.stats.get("power_profile", "balanced")
            idx = self.PROFILES.index(cur) if cur in self.PROFILES else 1
            nxt = self.PROFILES[(idx + 1) % len(self.PROFILES)]

            def switch() -> None:
                subprocess.run(
                    ["powerprofilesctl", "set", nxt],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=False,
                )
                self._trigger_sample()

            threading.Thread(target=switch, daemon=True).start()

    def draw_content(self, ctx: cairo.Context, w: float, h: float) -> None:
        s = self.stats

        # 标题 + 可点击电源档位胶囊
        draw_text(ctx, "SYSTEM MONITOR", 18, 17, f"{FONT_MONO} Bold 9.2", C_SUBTEXT0)

        prof = s["power_profile"]
        p_label, p_color = self.PROFILE_META.get(prof, ("Balanced", C_BLUE))
        pw = 88.0 if prof != "performance" else 94.0
        self.profile_rect = (w - 16 - pw, 13, pw, 22)
        px, py, _, ph = self.profile_rect
        hover_p = self.hover_pos is not None and point_in_rect(*self.hover_pos, self.profile_rect)
        rounded_rect_path(ctx, px, py, pw, ph, 11)
        ctx.set_source_rgba(p_color[0], p_color[1], p_color[2], 0.28 if hover_p else 0.16)
        ctx.fill_preserve()
        ctx.set_source_rgba(p_color[0], p_color[1], p_color[2], 0.55)
        ctx.set_line_width(1.0)
        ctx.stroke()
        draw_text(ctx, p_label, px + pw / 2, py + 4, f"{FONT_MONO} Bold 7.8", p_color, align="center")

        # 1. CPU
        cpu_t = f"{s['cpu_temp']:.0f}°C" if s["cpu_temp"] is not None else "--"
        cpu_title = f"CPU · {self.cpu_label}" if self.cpu_label != "CPU" else "CPU"
        draw_text(ctx, cpu_title, 18, 49, f"{FONT_CJK} 9.5", C_TEXT, max_width=w - 138)
        draw_text(
            ctx,
            f"{s['cpu_pct']:4.1f}%  {cpu_t}",
            w - 18,
            49,
            f"{FONT_MONO} 9.2",
            temp_color(s["cpu_temp"], C_BLUE),
            align="right",
        )
        draw_progress_bar(ctx, 18, 71, w - 36, 7, s["cpu_pct"] / 100.0, C_BLUE)

        # 2. GPU
        if s["gpu_available"]:
            g_label = s["gpu_label"]
            gpu_title = f"GPU · {g_label}" if g_label != "GPU" else "GPU"
            right_parts = []
            if s["gpu_pct"] is not None:
                right_parts.append(f"{s['gpu_pct']:3.0f}%")
            right_parts.append(f"{s['gpu_temp']:.0f}°C" if s["gpu_temp"] is not None else "--")
            if s["gpu_power"] is not None:
                right_parts.append(f"{s['gpu_power']:.1f}W")
            gpu_right = "  ".join(right_parts)
            gpu_ratio = (s["gpu_pct"] / 100.0) if s["gpu_pct"] is not None else 0.0
            if s["vram_used_gb"] is not None and s["vram_total_gb"]:
                vram_text = f"VRAM  {s['vram_used_gb']:.1f} / {s['vram_total_gb']:.1f} GiB"
            else:
                vram_text = "VRAM  N/A"
            gpu_color = temp_color(s["gpu_temp"], C_GREEN)
        else:
            gpu_title = "GPU · N/A"
            gpu_right = "--"
            gpu_ratio = 0.0
            vram_text = "VRAM  N/A"
            gpu_color = C_SUBTEXT0

        draw_text(ctx, gpu_title, 18, 92, f"{FONT_CJK} 9.5", C_TEXT, max_width=w - 160)
        draw_text(ctx, gpu_right, w - 18, 92, f"{FONT_MONO} 8.8", gpu_color, align="right")
        draw_progress_bar(ctx, 18, 114, w - 36, 7, gpu_ratio, C_GREEN)
        draw_text(ctx, vram_text, 18, 126, f"{FONT_MONO} 8.2", C_OVERLAY2)

        # 3. RAM & ZRAM
        draw_text(ctx, "RAM", 18, 152, f"{FONT_MONO} Bold 9.2", C_TEXT)
        draw_text(
            ctx,
            f"{s['ram_used_gb']:.1f} / {s['ram_total_gb']:.1f} GiB ({s['ram_pct']:.0f}%)",
            w - 18,
            152,
            f"{FONT_MONO} 8.8",
            C_MAUVE,
            align="right",
        )
        draw_progress_bar(ctx, 18, 174, w - 36, 7, s["ram_pct"] / 100.0, C_MAUVE)
        draw_text(ctx, f"ZRAM  {s['zram_mb']:.0f} MiB", 18, 186, f"{FONT_MONO} 8.2", C_OVERLAY2)

        # 底部分隔线与电池/运行时长
        ctx.set_source_rgba(C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.14)
        ctx.set_line_width(1.0)
        ctx.move_to(18, 206)
        ctx.line_to(w - 18, 206)
        ctx.stroke()

        if s["bat_present"]:
            bat_ico = "󰁹" if s["bat_pct"] >= 80 else ("󰁾" if s["bat_pct"] >= 40 else "󰁻")
            bat_col = C_GREEN if s["bat_pct"] >= 40 else C_PEACH
            bat_text = f"{bat_ico} 电池 {s['bat_pct']}% · {s['bat_status']}"
        else:
            bat_col = C_TEAL
            bat_text = "交流供电 · 桌面端"
        draw_text(ctx, bat_text, 18, 213, f"{FONT_CJK} 8.8", bat_col, max_width=w - 118)
        draw_text(ctx, f"运行 {s['uptime']}", w - 18, 213, f"{FONT_CJK} 8.5", C_OVERLAY2, align="right")


# ---------------------------------------------------------------------------
# 卡片 3：音乐控制（MPRIS + 联动 WebNCM 侧边栏）
# ---------------------------------------------------------------------------
class MusicCard(GlassCard):
    def __init__(self, app: "WidgetApp") -> None:
        super().__init__(app, "music", CARD_WIDTH, MUSIC_CARD_H)
        self.bus = None
        try:
            self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        except Exception:
            self.bus = None

        self.player_bus: str | None = None
        self.status = "Stopped"
        self.title = ""
        self.artist = ""
        self.album = ""
        self.length_us = 0
        self.position_us = 0
        self.can_prev = False
        self.can_next = False
        self.art_url = ""
        self.art_pixbuf: GdkPixbuf.Pixbuf | None = None
        self.art_loading_url = ""

        # 交互热区
        self.cover_rect = (16, 16, 68, 68)
        self.btn_prev_rect = (100, 91, 26, 26)
        self.btn_play_rect = (134, 87, 34, 34)
        self.btn_next_rect = (176, 91, 26, 26)
        self.btn_sidebar_rect = (CARD_WIDTH - 44, 91, 26, 26)

        self._poll_mpris()
        GLib.timeout_add(1500, self._tick)

    def _tick(self) -> bool:
        self._poll_mpris()
        return True

    def _mpris_get_all(self, dest: str) -> dict | None:
        if self.bus is None:
            return None
        try:
            res = self.bus.call_sync(
                dest,
                "/org/mpris/MediaPlayer2",
                "org.freedesktop.DBus.Properties",
                "GetAll",
                GLib.Variant("(s)", ("org.mpris.MediaPlayer2.Player",)),
                None,
                Gio.DBusCallFlags.NONE,
                350,
                None,
            )
            return res.unpack()[0]
        except Exception:
            return None

    def _mpris_call(self, method: str) -> None:
        if self.bus is None or not self.player_bus:
            return
        try:
            self.bus.call_sync(
                self.player_bus,
                "/org/mpris/MediaPlayer2",
                "org.mpris.MediaPlayer2.Player",
                method,
                None,
                None,
                Gio.DBusCallFlags.NONE,
                400,
                None,
            )
            GLib.timeout_add(180, self._poll_once)
        except Exception:
            pass

    def _poll_once(self) -> bool:
        self._poll_mpris()
        return False

    def _poll_mpris(self) -> None:
        if self.bus is None:
            return
        try:
            names_var = self.bus.call_sync(
                "org.freedesktop.DBus",
                "/org/freedesktop/DBus",
                "org.freedesktop.DBus",
                "ListNames",
                None,
                None,
                Gio.DBusCallFlags.NONE,
                350,
                None,
            )
            all_names = names_var.unpack()[0]
        except Exception:
            return

        players = [n for n in all_names if n.startswith("org.mpris.MediaPlayer2.")]
        best_bus = None
        best_props = None
        best_score = -1

        for name in players:
            props = self._mpris_get_all(name)
            if not props:
                continue
            status = props.get("PlaybackStatus", "Stopped")
            meta = props.get("Metadata") or {}
            title = str(meta.get("xesam:title") or "")
            score = 0
            if status == "Playing":
                score += 10
            elif status == "Paused":
                score += 4
            if "webncm" in title.lower():
                score += 6
            if "chromium" in name.lower() or "chrome" in name.lower():
                score += 3
            if score > best_score:
                best_score = score
                best_bus = name
                best_props = props

        if best_props is None:
            self.player_bus = None
            self.status = "Stopped"
            self.title = ""
            self.artist = ""
            self.album = ""
            self.length_us = 0
            self.position_us = 0
            self.can_prev = False
            self.can_next = False
            self.art_url = ""
            self.art_pixbuf = None
            self.queue_draw()
            return

        self.player_bus = best_bus
        self.status = str(best_props.get("PlaybackStatus", "Stopped"))
        meta = best_props.get("Metadata") or {}
        self.title = str(meta.get("xesam:title") or "").strip()
        self.album = str(meta.get("xesam:album") or "").strip()
        artists = meta.get("xesam:artist") or []
        if isinstance(artists, (list, tuple)):
            self.artist = ", ".join(str(a).strip() for a in artists if str(a).strip())
        else:
            self.artist = str(artists).strip()
        self.length_us = int(meta.get("mpris:length") or 0)
        self.position_us = int(best_props.get("Position") or 0)
        self.can_prev = bool(best_props.get("CanGoPrevious", False))
        self.can_next = bool(best_props.get("CanGoNext", False))

        new_art = str(meta.get("mpris:artUrl") or "").strip()
        if new_art != self.art_url:
            self.art_url = new_art
            if not new_art:
                self.art_pixbuf = None
            else:
                self._load_art_async(new_art)

        self.queue_draw()

    def _load_art_async(self, url: str) -> None:
        if self.art_loading_url == url:
            return
        self.art_loading_url = url
        threading.Thread(target=self._art_worker, args=(url,), daemon=True).start()

    def _crop_square_pixbuf(self, pb: GdkPixbuf.Pixbuf, size: int) -> GdkPixbuf.Pixbuf:
        pw, ph = pb.get_width(), pb.get_height()
        if pw != ph:
            side = min(pw, ph)
            ox = (pw - side) // 2
            oy = (ph - side) // 2
            pb = pb.new_subpixbuf(ox, oy, side, side)
        return pb.scale_simple(size, size, GdkPixbuf.InterpType.BILINEAR)

    def _art_worker(self, url: str) -> None:
        pb = None
        try:
            ART_CACHE_DIR.mkdir(parents=True, exist_ok=True)
            if url.startswith("file://"):
                fpath = Path(urllib.parse.unquote(urllib.parse.urlparse(url).path))
                if fpath.exists():
                    raw_pb = GdkPixbuf.Pixbuf.new_from_file(str(fpath))
                    pb = self._crop_square_pixbuf(raw_pb, 68)
            elif url.startswith("data:image/"):
                _hdr, b64data = url.split(",", 1)
                raw_bytes = base64.b64decode(b64data)
                loader = GdkPixbuf.PixbufLoader()
                loader.write(raw_bytes)
                loader.close()
                raw_pb = loader.get_pixbuf()
                if raw_pb is not None:
                    pb = self._crop_square_pixbuf(raw_pb, 68)
            elif url.startswith(("http://", "https://")):
                hname = hashlib.sha1(url.encode("utf-8")).hexdigest()[:16]
                cache_file = ART_CACHE_DIR / f"{hname}.img"
                if not cache_file.exists() or cache_file.stat().st_size == 0:
                    req = urllib.request.Request(
                        url,
                        headers={
                            "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
                            "Referer": "https://music.126.net/",
                        },
                    )
                    with urllib.request.urlopen(req, timeout=6) as resp:
                        cache_file.write_bytes(resp.read())
                raw_pb = GdkPixbuf.Pixbuf.new_from_file(str(cache_file))
                pb = self._crop_square_pixbuf(raw_pb, 68)
        except Exception:
            pb = None

        def apply() -> bool:
            if self.art_url == url:
                self.art_pixbuf = pb
                self.queue_draw()
            return False

        GLib.idle_add(apply)

    def _toggle_webncm_sidebar(self) -> None:
        if WEBNCM_BIN.exists():
            subprocess.Popen(
                [str(WEBNCM_BIN), "--toggle"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )

    def on_card_click(self, x: float, y: float) -> None:
        if point_in_rect(x, y, self.cover_rect) or point_in_rect(x, y, self.btn_sidebar_rect):
            self._toggle_webncm_sidebar()
            return
        if point_in_rect(x, y, self.btn_play_rect):
            if self.player_bus:
                self._mpris_call("PlayPause")
            else:
                self._toggle_webncm_sidebar()
            return
        if point_in_rect(x, y, self.btn_prev_rect) and self.can_prev:
            self._mpris_call("Previous")
            return
        if point_in_rect(x, y, self.btn_next_rect) and self.can_next:
            self._mpris_call("Next")
            return
        if not self.player_bus:
            self._toggle_webncm_sidebar()

    def _draw_cover(self, ctx: cairo.Context) -> None:
        cx, cy, cw, ch = self.cover_rect
        ctx.save()
        rounded_rect_path(ctx, cx, cy, cw, ch, 13)
        ctx.clip()
        if self.art_pixbuf is not None:
            pw = self.art_pixbuf.get_width()
            ph = self.art_pixbuf.get_height()
            Gdk.cairo_set_source_pixbuf(ctx, self.art_pixbuf, cx + (cw - pw) / 2, cy + (ch - ph) / 2)
            ctx.paint()
        else:
            palettes = [
                (C_LAVENDER, C_MAUVE, "♪"),
                (C_BLUE, C_TEAL, "♫"),
                (C_MAUVE, hex_rgb("#f5c2e7"), "♩"),
                (C_PEACH, hex_rgb("#f5c2e7"), "♪"),
                (C_TEAL, C_GREEN, "♬"),
                (hex_rgb("#74c7ec"), C_LAVENDER, "♫"),
            ]
            idx = int(hashlib.sha1((self.title or "webncm").encode("utf-8")).hexdigest(), 16) % len(palettes)
            c1, c2, glyph = palettes[idx]
            grad = cairo.LinearGradient(cx, cy, cx + cw, cy + ch)
            grad.add_color_stop_rgba(0, c1[0], c1[1], c1[2], 0.50)
            grad.add_color_stop_rgba(1, c2[0], c2[1], c2[2], 0.28)
            ctx.set_source(grad)
            ctx.paint()
            draw_text(ctx, glyph, cx + cw / 2, cy + 12, "Sans Bold 26", C_TEXT, align="center")
        ctx.restore()

        hover_cov = self.hover_pos is not None and point_in_rect(*self.hover_pos, self.cover_rect)
        rounded_rect_path(ctx, cx + 0.5, cy + 0.5, cw - 1, ch - 1, 13)
        ctx.set_source_rgba(C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.72 if hover_cov else 0.26)
        ctx.set_line_width(1.2 if hover_cov else 1.0)
        ctx.stroke()

    def _draw_circle_btn(
        self,
        ctx: cairo.Context,
        rect: tuple[float, float, float, float],
        symbol: str,
        primary: bool = False,
        enabled: bool = True,
        font_sz: str = "Sans 10",
    ) -> None:
        bx, by, bw, bh = rect
        cx, cy, r = bx + bw / 2, by + bh / 2, bw / 2
        hover = enabled and self.hover_pos is not None and point_in_rect(*self.hover_pos, rect)
        ctx.arc(cx, cy, r, 0, 2 * math.pi)
        if primary:
            ctx.set_source_rgba(C_LAVENDER[0], C_LAVENDER[1], C_LAVENDER[2], 0.96 if hover else 0.82)
            ctx.fill()
            col = C_MANTLE
            al = 1.0
        else:
            ctx.set_source_rgba(C_SURFACE0[0], C_SURFACE0[1], C_SURFACE0[2], 0.75 if hover else 0.45)
            ctx.fill()
            col = C_TEXT if enabled else C_OVERLAY0
            al = 1.0 if enabled else 0.48

        layout = PangoCairo.create_layout(ctx)
        layout.set_text(symbol, -1)
        layout.set_font_description(Pango.FontDescription(font_sz))
        _ink, logical = layout.get_pixel_extents()
        ctx.save()
        ctx.move_to(cx - logical.width / 2.0, cy - logical.height / 2.0 - 0.5)
        ctx.set_source_rgba(col[0], col[1], col[2], al)
        PangoCairo.show_layout(ctx, layout)
        ctx.restore()

    def draw_content(self, ctx: cairo.Context, w: float, h: float) -> None:
        self._draw_cover(ctx)

        tx = 98.0
        tw_max = w - tx - 18.0
        if self.player_bus and self.title:
            title_s = self.title
            if self.artist and self.album and self.album.lower() != "webncm":
                sub_s = f"{self.artist} · {self.album}"
            elif self.artist:
                sub_s = self.artist
            else:
                sub_s = "正在播放" if self.status == "Playing" else "已暂停 · 点击封面打开侧边栏"
        else:
            title_s = "WebNCM 音乐"
            sub_s = "点击封面展开侧边栏播放"

        draw_text(ctx, title_s, tx, 20, f"{FONT_CJK} Bold 11", C_TEXT, max_width=tw_max)
        draw_text(ctx, sub_s, tx, 42, f"{FONT_CJK} 8.8", C_SUBTEXT0, max_width=tw_max)

        # 细进度条
        if self.length_us > 0:
            ratio = self.position_us / self.length_us
            draw_progress_bar(ctx, tx, 66, tw_max, 4, ratio, C_LAVENDER)
            draw_text(
                ctx,
                f"{format_duration(self.position_us / 1e6)} / {format_duration(self.length_us / 1e6)}",
                w - 18,
                72,
                f"{FONT_MONO} 7.2",
                C_OVERLAY2,
                align="right",
            )
        else:
            draw_progress_bar(ctx, tx, 66, tw_max, 4, 0.0, C_LAVENDER)

        # 控制按钮
        self.btn_prev_rect = (100, 91, 26, 26)
        self.btn_play_rect = (134, 87, 34, 34)
        self.btn_next_rect = (176, 91, 26, 26)
        self.btn_sidebar_rect = (w - 44, 91, 26, 26)

        self._draw_circle_btn(ctx, self.btn_prev_rect, "⏮", enabled=self.can_prev, font_sz="Sans 9.5")
        play_ico = "⏸" if self.status == "Playing" else "▶"
        self._draw_circle_btn(ctx, self.btn_play_rect, play_ico, primary=True, enabled=True, font_sz="Sans Bold 11")
        self._draw_circle_btn(ctx, self.btn_next_rect, "⏭", enabled=self.can_next, font_sz="Sans 9.5")
        self._draw_circle_btn(ctx, self.btn_sidebar_rect, "◫", enabled=True, font_sz="Sans 10")


# ---------------------------------------------------------------------------
# 主应用与 IPC
# ---------------------------------------------------------------------------
class WidgetApp:
    def __init__(self) -> None:
        self.config = load_config()
        self.running = True
        self.server_sock: socket.socket | None = None

        self.cards: dict[str, GlassCard] = {
            "weather": WeatherTimeCard(self),
            "monitor": SystemMonitorCard(self),
            "music": MusicCard(self),
        }
        self.center_clock: CenterClockCard | None = None
        if self.config.get("center_clock", {}).get("enabled", True):
            self.center_clock = CenterClockCard(self)
            self.center_clock.show_all()
        for card in self.cards.values():
            card.show_all()

        self._start_ipc_server()

    def raise_desktop_layer(self) -> None:
        if self.center_clock is not None:
            self.center_clock.apply_ewmh_hints()
        for card in self.cards.values():
            card.apply_ewmh_hints()

    def set_alpha(self, alpha: float) -> None:
        self.config["glass_alpha"] = alpha
        save_config(self.config)
        for card in self.cards.values():
            card.queue_draw()

    def reset_layout(self) -> None:
        positions, clock_y = compute_default_layout()
        self.config["positions"] = positions
        self.config.setdefault("center_clock", {})
        self.config["center_clock"]["y"] = clock_y
        save_config(self.config)
        for k, card in self.cards.items():
            x, y = self.config["positions"][k]
            card.move(int(x), int(y))
        if self.center_clock is not None:
            self.center_clock.reposition()

    def show_context_menu(self, event: Gdk.EventButton) -> None:
        menu = Gtk.Menu()

        item_refresh = Gtk.MenuItem(label="刷新天气")
        item_refresh.connect("activate", lambda *_: self.cards["weather"].trigger_fetch())  # type: ignore[attr-defined]
        menu.append(item_refresh)

        item_reset = Gtk.MenuItem(label="复位默认左侧布局")
        item_reset.connect("activate", lambda *_: self.reset_layout())
        menu.append(item_reset)

        item_alpha = Gtk.MenuItem(label="玻璃透明度")
        sub = Gtk.Menu()
        cur_a = round(float(self.config.get("glass_alpha", 0.55)), 2)
        for label, val in (("通透 (45%)", 0.45), ("轻玻璃 (55%)", 0.55), ("磨砂 (72%)", 0.72)):
            chk = Gtk.CheckMenuItem(label=label)
            chk.set_active(abs(cur_a - val) < 0.03)
            chk.connect("activate", lambda _w, v=val: self.set_alpha(v))
            sub.append(chk)
        item_alpha.set_submenu(sub)
        menu.append(item_alpha)

        menu.append(Gtk.SeparatorMenuItem())

        item_quit = Gtk.MenuItem(label="退出桌面卡片服务")
        item_quit.connect("activate", lambda *_: self.quit())
        menu.append(item_quit)

        menu.show_all()
        menu.popup_at_pointer(event)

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
                    cmd = conn.recv(128).decode("utf-8", errors="ignore").strip().lower()
                    GLib.idle_add(self._handle_cmd, cmd)
                    conn.sendall(b"ok\n")
                except OSError:
                    pass

    def _handle_cmd(self, cmd: str) -> bool:
        if cmd == "quit":
            self.quit()
        elif cmd == "reload":
            self.config = load_config()
            for k, card in self.cards.items():
                x, y = self.config["positions"][k]
                card.move(int(x), int(y))
                card.queue_draw()
            if self.center_clock is not None:
                self.center_clock.reposition()
                self.center_clock.queue_draw()
            self.cards["weather"].trigger_fetch()  # type: ignore[attr-defined]
        elif cmd == "raise-desktop":
            self.raise_desktop_layer()
        elif cmd == "reset-layout":
            self.reset_layout()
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
        print("用法: desktop-widgets [--daemon|--quit|--reload|--reset-layout|--raise-desktop]")
        return 0

    if arg in ("--quit", "--reload", "--reset-layout", "--raise-desktop"):
        send_ipc(arg[2:])
        return 0

    if arg == "--daemon":
        if send_ipc("ping", timeout=0.4):
            return 0
        app = WidgetApp()
        signal.signal(signal.SIGTERM, lambda *_: GLib.idle_add(app.quit))
        signal.signal(signal.SIGINT, lambda *_: GLib.idle_add(app.quit))
        Gtk.main()
        return 0

    print(f"未知参数: {arg}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env bash
set -euo pipefail

# 零 sudo 依赖检查脚本 — mint-catppuccin-desktop
# 检查必需系统依赖、GTK/Wnck/Cairo Python 绑定、浏览器以及可选组件。

if [[ "${EUID}" -eq 0 ]]; then
  echo "提示：无需使用 sudo 运行此脚本，以普通用户身份执行即可。" >&2
fi

MISSING_REQUIRED_CMDS=()
MISSING_APT_PKGS=()

add_apt_pkg() {
  local pkg="$1"
  local existing
  for existing in "${MISSING_APT_PKGS[@]:-}"; do
    [[ "${existing}" == "${pkg}" ]] && return 0
  done
  MISSING_APT_PKGS+=("${pkg}")
}

check_cmd() {
  local cmd="$1"
  local pkg="$2"
  local desc="$3"
  if command -v "${cmd}" >/dev/null 2>&1; then
    printf '  [OK]   %-14s (%s)\n' "${cmd}" "${desc}"
  else
    printf '  [缺失] %-14s (%s) -> apt 包: %s\n' "${cmd}" "${desc}" "${pkg}"
    MISSING_REQUIRED_CMDS+=("${cmd}")
    add_apt_pkg "${pkg}"
  fi
}

echo "==> 检查必需系统命令..."
check_cmd "sassc"        "sassc"        "编译 Colloid GTK 主题"
check_cmd "plank"        "plank"        "底部透明程序坞"
check_cmd "git"          "git"          "拉取主题与图标仓库"
check_cmd "curl"         "curl"         "下载字体、扩展与壁纸"
check_cmd "unzip"        "unzip"        "解压字体与 Cinnamon 扩展"
check_cmd "python3"      "python3"      "配置处理与桌面小组件运行"
check_cmd "xprop"        "x11-utils"    "读取 X11 窗口属性"
check_cmd "xwininfo"     "x11-utils"    "查询 X11 窗口信息"
check_cmd "wmctrl"       "wmctrl"       "控制 X11 窗口状态与位置"
check_cmd "fc-cache"     "fontconfig"   "刷新系统字体缓存"
check_cmd "xdg-user-dir" "xdg-user-dirs" "自动识别中英文图片/视频目录"

echo ""
echo "==> 检查 Python GI 绑定 (GTK3 / Wnck3 / Cairo)..."
MISSING_GI=0
if command -v python3 >/dev/null 2>&1; then
  if python3 -c "import gi; gi.require_version('Gtk', '3.0'); from gi.repository import Gtk" >/dev/null 2>&1; then
    printf '  [OK]   %-14s (python3-gi + gir1.2-gtk-3.0)\n' "GTK3 GI"
  else
    printf '  [缺失] %-14s -> apt 包: python3-gi gir1.2-gtk-3.0\n' "GTK3 GI"
    MISSING_GI=1
    add_apt_pkg "python3-gi"
    add_apt_pkg "gir1.2-gtk-3.0"
  fi

  if python3 -c "import gi; gi.require_version('Wnck', '3.0'); from gi.repository import Wnck" >/dev/null 2>&1; then
    printf '  [OK]   %-14s (gir1.2-wnck-3.0)\n' "Wnck3 GI"
  else
    printf '  [缺失] %-14s -> apt 包: gir1.2-wnck-3.0\n' "Wnck3 GI"
    MISSING_GI=1
    add_apt_pkg "gir1.2-wnck-3.0"
  fi

  if python3 -c "import cairo" >/dev/null 2>&1; then
    printf '  [OK]   %-14s (python3-cairo)\n' "PyCairo"
  else
    printf '  [缺失] %-14s -> apt 包: python3-cairo\n' "PyCairo"
    MISSING_GI=1
    add_apt_pkg "python3-cairo"
  fi
else
  MISSING_GI=1
  add_apt_pkg "python3-gi"
  add_apt_pkg "gir1.2-gtk-3.0"
  add_apt_pkg "gir1.2-wnck-3.0"
  add_apt_pkg "python3-cairo"
fi

echo ""
echo "==> 检查 Chromium 系浏览器（用于 WebNCM 侧边栏 App 模式）..."
FOUND_BROWSER=""
for browser in google-chrome chromium chromium-browser brave-browser microsoft-edge; do
  if command -v "${browser}" >/dev/null 2>&1; then
    FOUND_BROWSER="${browser}"
    break
  fi
done
if [[ -n "${FOUND_BROWSER}" ]]; then
  printf '  [OK]   检测到浏览器: %s\n' "${FOUND_BROWSER}"
else
  printf '  [警告] 未检测到 Chrome / Chromium / Brave / Edge（仅 --webncm 模块需要）\n'
fi

echo ""
echo "==> 检查可选组件..."
MISSING_OPTIONAL=()
if command -v flatpak >/dev/null 2>&1; then
  printf '  [OK]   %-14s (用于安装 Hidamari 动态壁纸)\n' "flatpak"
else
  printf '  [可选] %-14s (未安装，如需动态壁纸请安装 flatpak)\n' "flatpak"
  MISSING_OPTIONAL+=("flatpak")
fi

if command -v node >/dev/null 2>&1; then
  NODE_VER="$(node -v 2>/dev/null || echo '未知')"
  printf '  [OK]   %-14s (%s，用于 WebNCM 网关)\n' "node" "${NODE_VER}"
else
  printf '  [可选] %-14s (未安装，如需 WebNCM 请安装 Node.js 18+/22+)\n' "node"
  MISSING_OPTIONAL+=("nodejs")
fi

if command -v npm >/dev/null 2>&1; then
  NPM_VER="$(npm -v 2>/dev/null || echo '未知')"
  printf '  [OK]   %-14s (v%s，用于构建 WebNCM 前端)\n' "npm" "${NPM_VER}"
else
  printf '  [可选] %-14s (未安装，如需 WebNCM 请安装 npm)\n' "npm"
  MISSING_OPTIONAL+=("npm")
fi

echo ""
echo "==> 检查运行环境..."
SESSION_TYPE="${XDG_SESSION_TYPE:-unknown}"
if [[ "${SESSION_TYPE}" == "wayland" ]]; then
  echo "  [警告] 当前会话为 Wayland：wmctrl / xprop / XWithdrawWindow 等 X11 特性可能受限，建议使用 Cinnamon on X11。"
else
  echo "  [OK]   会话类型: ${SESSION_TYPE}"
fi

echo ""
if [[ "${#MISSING_REQUIRED_CMDS[@]}" -gt 0 || "${MISSING_GI}" -eq 1 ]]; then
  echo "缺少必需依赖，请先手动执行以下命令安装："
  echo "  sudo apt update && sudo apt install -y ${MISSING_APT_PKGS[*]}"
  if [[ "${#MISSING_OPTIONAL[@]}" -gt 0 ]]; then
    echo "可选组件（按需安装）："
    echo "  sudo apt install -y ${MISSING_OPTIONAL[*]}"
  fi
  if [[ -z "${FOUND_BROWSER}" ]]; then
    echo "浏览器建议（任选其一，用于 WebNCM 侧边栏）："
    echo "  sudo apt install -y chromium  # 或从官网安装 Google Chrome / Brave"
  fi
  exit 1
fi

echo "必需依赖已全部就绪！"
if [[ "${#MISSING_OPTIONAL[@]}" -gt 0 ]]; then
  echo "提示：如需动态壁纸或 WebNCM，可按需安装可选组件："
  echo "  sudo apt install -y ${MISSING_OPTIONAL[*]}"
  if printf '%s\n' "${MISSING_OPTIONAL[@]}" | grep -x "flatpak" >/dev/null; then
    echo "  flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo"
    echo "  flatpak install --user -y flathub io.github.jeffshee.Hidamari"
  fi
fi
exit 0

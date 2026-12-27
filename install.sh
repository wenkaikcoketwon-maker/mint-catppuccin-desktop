#!/usr/bin/env bash
set -euo pipefail

# mint-catppuccin-desktop 一键模块化安装脚本（零 sudo）
# - 左侧垂直悬浮双岛栏 (Colloid-Mocha-TopFloat + Cinnamenu@json + 4 个扩展)
# - 底部居中透明 Plank 程序坞（附带 Catppuccin-Mocha 备选皮肤）
# - 轻玻璃桌面三卡片 + 壁纸居中透明 Cinzel 艺术时钟
# - Catppuccin Mocha 暗色壁纸 + Hidamari 动态壁纸（Flatpak 用户级）
# - WebNCM 无边框隐藏式右边缘侧边栏（Super+M）
#
# 安全约定：本脚本绝不调用 sudo，首次运行会自动备份原有配置至：
#   ~/.config/mint-catppuccin-desktop/backup/

if [[ "${EUID}" -eq 0 ]]; then
  echo "错误：请以普通用户身份运行此脚本，不要使用 sudo。" >&2
  exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_SRC_DIR="${REPO_DIR}/config"
SCRIPTS_DIR="${REPO_DIR}/scripts"
WIDGETS_SRC_DIR="${REPO_DIR}/widgets"

APP_CONFIG_DIR="${HOME}/.config/mint-catppuccin-desktop"
BACKUP_DIR="${APP_CONFIG_DIR}/backup"
BACKUP_ENV="${BACKUP_DIR}/backup.env"
BACKUP_LAYOUT_ENV="${BACKUP_DIR}/backup-layout.env"
BACKUP_DESKTOP_ENV="${BACKUP_DIR}/backup-desktop.env"
PLANK_DCONF_BACKUP="${BACKUP_DIR}/plank-dock1.dconf"
GTK4_BACKUP="${BACKUP_DIR}/gtk-4.0.bak"
GTK4_ABSENT_FLAG="${BACKUP_DIR}/gtk-4.0.was-absent"
GTK3_CSS="${HOME}/.config/gtk-3.0/gtk.css"
GTK3_CSS_BACKUP="${BACKUP_DIR}/gtk-3.0-gtk.css.bak"
GTK3_ABSENT_FLAG="${BACKUP_DIR}/gtk-3.0-css.was-absent"

WIDGETS_CONF="${APP_CONFIG_DIR}/widgets.json"
WEBNCM_SIDEBAR_CONF="${APP_CONFIG_DIR}/webncm-sidebar.json"
WIDGETS_SRC="${WIDGETS_SRC_DIR}/desktop-widgets.py"
WIDGETS_BIN="${HOME}/.local/bin/desktop-widgets"
WIDGETS_AUTOSTART="${HOME}/.config/autostart/desktop-widgets.desktop"
WIDGET_WM_CLASS="mint-catppuccin-widget"

WEBNCM_SIDEBAR_SRC="${WIDGETS_SRC_DIR}/webncm-sidebar.py"
WEBNCM_SIDEBAR_BIN="${HOME}/.local/bin/webncm-sidebar"
WEBNCM_DESKTOP="${HOME}/.local/share/applications/web-ncm.desktop"
WEBNCM_AUTOSTART="${HOME}/.config/autostart/webncm-sidebar.desktop"
WEBNCM_HANDLE_WM_CLASS="webncm-edge-handle"
WEBNCM_DEPLOY_DIR="${HOME}/.local/share/mint-catppuccin-desktop/web-ncm"

COLLOID_FLOAT_NAME="Colloid-Mocha-TopFloat"
COLLOID_FLOAT_DIR="${HOME}/.themes/${COLLOID_FLOAT_NAME}"
COLLOID_REPO_URL="https://github.com/vinceliuice/Colloid-gtk-theme.git"

FONT_DIR="${HOME}/.local/share/fonts/JetBrainsMonoNerd"
FONT_ZIP_URL="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
ART_FONT_DIR="${HOME}/.local/share/fonts/ArtFonts"
CINZEL_FONT_URL="https://raw.githubusercontent.com/google/fonts/main/ofl/cinzel/Cinzel%5Bwght%5D.ttf"

HIDAMARI_APP_ID="io.github.jeffshee.Hidamari"
HIDAMARI_AUTOSTART="${HOME}/.config/autostart/hidamari.desktop"

ICONS_DIR="${HOME}/.local/share/icons"
PAPIRUS_DARK_DIR="${ICONS_DIR}/Papirus-Dark"
PAPIRUS_FOLDERS_URL="https://raw.githubusercontent.com/PapirusDevelopmentTeam/papirus-folders/master/papirus-folders"

SPICES_APPLET_DIR="${HOME}/.local/share/cinnamon/applets"
SPICES_EXT_DIR="${HOME}/.local/share/cinnamon/extensions"
SPICES_CONF_DIR="${HOME}/.config/cinnamon/spices"
SPICES_BASE_URL="https://cinnamon-spices.linuxmint.com/files"

PLANK_THEME_DIR="${HOME}/.local/share/plank/themes/Catppuccin-Mocha"
PLANK_LAUNCHERS_DIR="${HOME}/.config/plank/dock1/launchers"
PLANK_AUTOSTART="${HOME}/.config/autostart/plank.desktop"
PLANK_SCHEMA="net.launchpad.plank.dock.settings:/net/launchpad/plank/docks/dock1/"

STARSHIP_CONF="${HOME}/.config/starship.toml"
BAT_THEME_DIR="${HOME}/.config/bat/themes"
BAT_THEME_FILE="${BAT_THEME_DIR}/Catppuccin Mocha.tmTheme"
BAT_THEME_URL="https://raw.githubusercontent.com/catppuccin/bat/main/themes/Catppuccin%20Mocha.tmTheme"
BTOP_THEME_DIR="${HOME}/.config/btop/themes"
BTOP_THEME_FILE="${BTOP_THEME_DIR}/catppuccin_mocha.theme"
BTOP_THEME_URL="https://raw.githubusercontent.com/catppuccin/btop/main/themes/catppuccin_mocha.theme"
BTOP_CONF="${HOME}/.config/btop/btop.conf"
MANGOHUD_CONF="${HOME}/.config/MangoHud/MangoHud.conf"
FLAMESHOT_CONF="${HOME}/.config/flameshot/flameshot.ini"
COPYQ_CONF="${HOME}/.config/copyq/copyq.conf"

SHELL_MARK_BEGIN="# >>> mint-catppuccin-theme >>>"
SHELL_MARK_END="# <<< mint-catppuccin-theme <<<"
CSS_MARK_BEGIN="/* >>> mint-catppuccin-float-panel >>> */"
CSS_MARK_END="/* <<< mint-catppuccin-float-panel <<< */"
GTK3_MARK_BEGIN="/* >>> mint-catppuccin-theme >>> */"
GTK3_MARK_END="/* <<< mint-catppuccin-theme <<< */"

EXTENSIONS=(
  "BlurCinnamon@klangman"
  "RoundedCorners@klangman"
  "cinnamon-maximus@fmete"
  "compiz-windows-effect@hermes83.github.com"
)
CONFLICT_EXTENSION="transparent-panels@germanfr"

# ---------------------------------------------------------------------------
# 参数解析
# ---------------------------------------------------------------------------

MODE="install"
FORCE=0
SKIP_HIDAMARI=0
MOD_ALL=0
MOD_THEME=0
MOD_DOCK=0
MOD_WIDGETS=0
MOD_WALLPAPER=0
MOD_WEBNCM=0
ANY_MOD_FLAG=0

CITY="北京"
CITY_SET=0
LAT="39.9042"
LAT_SET=0
LON="116.4074"
LON_SET=0
DOCK_THEME="Transparent"
DOCK_THEME_SET=0

usage() {
  cat <<'EOF'
用法:
  bash install.sh [模块选项] [配置选项]

模块选项（不指定时默认等同 --all，可多选组合）:
  --all                 安装全部模块（主题、程序坞、壁纸、卡片与时钟、WebNCM）
  --theme               仅安装 GTK/Cinnamon 主题、左侧双岛栏、扩展、字体、图标与已装 CLI 配色
  --dock                仅配置 Plank 程序坞（备选皮肤、自动探测常用应用、自启）
  --widgets             仅部署桌面轻玻璃三卡片与居中透明 Cinzel 艺术时钟
  --wallpaper           仅下载 Catppuccin 暗色壁纸并可选配置 Hidamari 动态壁纸
  --webncm              仅部署 WebNCM 应用与隐藏式右边缘侧边栏（Super+M）

配置与运维选项:
  --city <城市>         桌面天气卡片城市名称（默认: 北京）
  --lat <纬度>          桌面天气卡片纬度（默认: 39.9042）
  --lon <经度>          桌面天气卡片经度（默认: 116.4074）
  --dock-theme <名称>   Plank 皮肤: Transparent | Catppuccin-Mocha（默认: Transparent）
  --skip-hidamari       壁纸模块跳过 Flatpak Hidamari 动态壁纸安装
  --force               强制重新下载/重写主题与模板配置
  --check-deps          仅运行依赖检查脚本 scripts/check-deps.sh
  --rollback            从 ~/.config/mint-catppuccin-desktop/backup/ 恢复首次运行前的备份
  -h, --help            显示此帮助信息
EOF
}

require_arg() {
  local opt="$1"
  local val="${2:-}"
  if [[ -z "${val}" ]]; then
    echo "错误：选项 ${opt} 缺少参数值。" >&2
    exit 1
  fi
}

while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --all)           MOD_ALL=1; ANY_MOD_FLAG=1 ;;
    --theme)         MOD_THEME=1; ANY_MOD_FLAG=1 ;;
    --dock)          MOD_DOCK=1; ANY_MOD_FLAG=1 ;;
    --widgets)       MOD_WIDGETS=1; ANY_MOD_FLAG=1 ;;
    --wallpaper)     MOD_WALLPAPER=1; ANY_MOD_FLAG=1 ;;
    --webncm)        MOD_WEBNCM=1; ANY_MOD_FLAG=1 ;;
    --rollback)      MODE="rollback" ;;
    --check-deps)    MODE="check-deps" ;;
    --force)         FORCE=1 ;;
    --skip-hidamari) SKIP_HIDAMARI=1 ;;
    --city)
      require_arg "$1" "${2:-}"
      CITY="$2"; CITY_SET=1; shift ;;
    --city=*)
      CITY="${1#*=}"; require_arg "--city" "${CITY}"; CITY_SET=1 ;;
    --lat)
      require_arg "$1" "${2:-}"
      LAT="$2"; LAT_SET=1; shift ;;
    --lat=*)
      LAT="${1#*=}"; require_arg "--lat" "${LAT}"; LAT_SET=1 ;;
    --lon)
      require_arg "$1" "${2:-}"
      LON="$2"; LON_SET=1; shift ;;
    --lon=*)
      LON="${1#*=}"; require_arg "--lon" "${LON}"; LON_SET=1 ;;
    --dock-theme)
      require_arg "$1" "${2:-}"
      DOCK_THEME="$2"; DOCK_THEME_SET=1; shift ;;
    --dock-theme=*)
      DOCK_THEME="${1#*=}"; require_arg "--dock-theme" "${DOCK_THEME}"; DOCK_THEME_SET=1 ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "未知参数: $1（使用 --help 查看说明）" >&2
      exit 1
      ;;
  esac
  shift
done

if [[ "${MODE}" == "check-deps" ]]; then
  exec bash "${SCRIPTS_DIR}/check-deps.sh"
fi

if [[ "${DOCK_THEME}" != "Transparent" && "${DOCK_THEME}" != "Catppuccin-Mocha" ]]; then
  echo "错误：--dock-theme 仅支持 Transparent 或 Catppuccin-Mocha，当前输入: ${DOCK_THEME}" >&2
  exit 1
fi

if ! python3 -c "import sys; float(sys.argv[1]); float(sys.argv[2])" "${LAT}" "${LON}" >/dev/null 2>&1; then
  echo "错误：--lat / --lon 必须为合法数字（当前: lat=${LAT}, lon=${LON}）" >&2
  exit 1
fi

if [[ "${ANY_MOD_FLAG}" -eq 0 || "${MOD_ALL}" -eq 1 ]]; then
  MOD_THEME=1
  MOD_DOCK=1
  MOD_WIDGETS=1
  MOD_WALLPAPER=1
  MOD_WEBNCM=1
fi

FAILED_STEPS=()
warn_fail() {
  local label="$1"
  echo "  [警告] ${label}" >&2
  FAILED_STEPS+=("${label}")
}

TMPDIR_WORK="$(mktemp -d)"
cleanup() {
  rm -rf "${TMPDIR_WORK}"
}
trap cleanup EXIT

# ---------------------------------------------------------------------------
# 通用工具函数
# ---------------------------------------------------------------------------

resolve_xdg_dir() {
  local kind="$1"
  local fallback="$2"
  local out=""
  if command -v xdg-user-dir >/dev/null 2>&1; then
    out="$(xdg-user-dir "${kind}" 2>/dev/null || true)"
  fi
  if [[ -n "${out}" && "${out}" != "${HOME}" ]]; then
    echo "${out}"
  else
    echo "${HOME}/${fallback}"
  fi
}

replace_managed_block() {
  local target="$1"
  local block_file="$2"
  local mark_begin="$3"
  local mark_end="$4"

  python3 - "${target}" "${block_file}" "${mark_begin}" "${mark_end}" <<'PY'
import sys
from pathlib import Path

target = Path(sys.argv[1])
block = Path(sys.argv[2]).read_text(encoding="utf-8").rstrip("\n") + "\n"
mark_begin, mark_end = sys.argv[3], sys.argv[4]

target.parent.mkdir(parents=True, exist_ok=True)
lines = target.read_text(encoding="utf-8").splitlines(keepends=True) if target.exists() else []

out = []
skip = False
replaced = False
for line in lines:
    stripped = line.rstrip("\r\n")
    if stripped == mark_begin:
        skip = True
        if not replaced:
            out.append(block)
            replaced = True
        continue
    if stripped == mark_end:
        skip = False
        continue
    if not skip:
        out.append(line)

if not replaced:
    if out and not out[-1].endswith("\n"):
        out[-1] += "\n"
    if out and out[-1].strip() != "":
        out.append("\n")
    out.append(block)

target.write_text("".join(out), encoding="utf-8")
print(f"  已更新: {target} ({'替换托管块' if replaced else '追加托管块'})")
PY
}

remove_managed_block() {
  local target="$1"
  local mark_begin="$2"
  local mark_end="$3"

  [[ -f "${target}" ]] || return 0
  python3 - "${target}" "${mark_begin}" "${mark_end}" <<'PY'
import sys
from pathlib import Path

target = Path(sys.argv[1])
mark_begin, mark_end = sys.argv[2], sys.argv[3]
lines = target.read_text(encoding="utf-8").splitlines(keepends=True)

out = []
skip = False
removed = False
for line in lines:
    stripped = line.rstrip("\r\n")
    if stripped == mark_begin:
        skip = True
        removed = True
        continue
    if stripped == mark_end:
        skip = False
        continue
    if not skip:
        out.append(line)

if removed:
    while out and out[-1].strip() == "":
        out.pop()
    if out and not out[-1].endswith("\n"):
        out[-1] += "\n"
    target.write_text("".join(out), encoding="utf-8")
    print(f"  已移除托管块: {target}")
PY
}

detect_colloid_theme_name() {
  local match
  match="$(find "${HOME}/.themes" -maxdepth 1 -mindepth 1 -type d -name 'Colloid-*Purple*Dark*Catppuccin*' 2>/dev/null | sort | head -n 1 || true)"
  if [[ -n "${match}" ]]; then
    basename "${match}"
    return 0
  fi
  return 1
}

reload_cinnamon_theme() {
  local target="$1"
  gsettings set org.cinnamon.theme name 'Mint-Y-Dark-Aqua' >/dev/null 2>&1 || true
  sleep 0.8
  gsettings set org.cinnamon.theme name "${target}" >/dev/null 2>&1 || true
}

force_reload_wm_theme() {
  local target="$1"
  gsettings set org.cinnamon.desktop.wm.preferences theme 'Mint-Y-Dark-Aqua' >/dev/null 2>&1 || true
  sleep 0.5
  gsettings set org.cinnamon.desktop.wm.preferences theme "${target}" >/dev/null 2>&1 || true
}

seed_spice_config() {
  local schema_path="$1"
  local target_json="$2"
  local overrides_json="$3"

  python3 - "${schema_path}" "${target_json}" "${overrides_json}" <<'PY'
import copy, json, sys
from pathlib import Path

schema_path = Path(sys.argv[1])
target_path = Path(sys.argv[2])
overrides = json.loads(sys.argv[3])

if not schema_path.exists():
    print(f"  [跳过] 未找到 schema: {schema_path}")
    sys.exit(0)

schema = json.loads(schema_path.read_text(encoding="utf-8"))
if target_path.exists():
    data = json.loads(target_path.read_text(encoding="utf-8"))
else:
    data = {}
    for k, v in schema.items():
        if isinstance(v, dict):
            entry = copy.deepcopy(v)
            if "default" in entry:
                entry["value"] = copy.deepcopy(entry["default"])
            data[k] = entry

for k, val in overrides.items():
    if k in data and isinstance(data[k], dict):
        data[k]["value"] = val
    elif k in schema and isinstance(schema[k], dict):
        entry = copy.deepcopy(schema[k])
        entry["value"] = val
        data[k] = entry

target_path.parent.mkdir(parents=True, exist_ok=True)
target_path.write_text(json.dumps(data, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")
print(f"  已写入插件配置: {target_path}")
PY
}

ensure_rounded_corners_exclusion() {
  local rc_conf="${SPICES_CONF_DIR}/RoundedCorners@klangman/RoundedCorners@klangman.json"
  [[ -f "${rc_conf}" ]] || return 0
  python3 - "${rc_conf}" "$@" <<'PY'
import json, sys
from pathlib import Path

path = Path(sys.argv[1])
classes = sys.argv[2:]
data = json.loads(path.read_text(encoding="utf-8"))
excl = data.get("windows-exclusion-list")
if not (isinstance(excl, dict) and isinstance(excl.get("value"), list)):
    sys.exit(0)

items = excl["value"]
changed = False
for cls in classes:
    if not any(isinstance(i, dict) and i.get("application") == cls for i in items):
        items.append({"enabled": True, "application": cls})
        changed = True
        print(f"  已将 {cls} 加入 RoundedCorners 排除列表")
if changed:
    path.write_text(json.dumps(data, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")
PY
}

find_desktop_file() {
  local name="$1"
  local candidate
  for candidate in \
    "${HOME}/.local/share/applications/${name}" \
    "/usr/share/applications/${name}" \
    "/usr/local/share/applications/${name}" \
    "${HOME}/.local/share/flatpak/exports/share/applications/${name}" \
    "/var/lib/flatpak/exports/share/applications/${name}"; do
    if [[ -f "${candidate}" ]]; then
      echo "${candidate}"
      return 0
    fi
  done
  return 1
}

backup_current_state() {
  echo "==> [备份] 备份首次运行前的系统外观、GTK、Plank 与 Shell 配置..."
  mkdir -p "${BACKUP_DIR}"

  if [[ ! -f "${BACKUP_ENV}" ]]; then
    python3 - "${BACKUP_ENV}" <<'PY'
import shlex, subprocess, sys
from pathlib import Path

def gget(schema, key):
    try:
        return subprocess.check_output(["gsettings", "get", schema, key], text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ""

keys = [
    ("ORIG_CINN_GTK_THEME", "org.cinnamon.desktop.interface", "gtk-theme"),
    ("ORIG_CINN_ICON_THEME", "org.cinnamon.desktop.interface", "icon-theme"),
    ("ORIG_CINN_CURSOR_THEME", "org.cinnamon.desktop.interface", "cursor-theme"),
    ("ORIG_CINN_FONT_NAME", "org.cinnamon.desktop.interface", "font-name"),
    ("ORIG_GNOME_GTK_THEME", "org.gnome.desktop.interface", "gtk-theme"),
    ("ORIG_GNOME_ICON_THEME", "org.gnome.desktop.interface", "icon-theme"),
    ("ORIG_GNOME_FONT_NAME", "org.gnome.desktop.interface", "font-name"),
    ("ORIG_GNOME_MONO_FONT", "org.gnome.desktop.interface", "monospace-font-name"),
    ("ORIG_GNOME_COLOR_SCHEME", "org.gnome.desktop.interface", "color-scheme"),
    ("ORIG_CINN_THEME_NAME", "org.cinnamon.theme", "name"),
    ("ORIG_WM_THEME", "org.cinnamon.desktop.wm.preferences", "theme"),
    ("ORIG_WM_TITLEBAR_FONT", "org.cinnamon.desktop.wm.preferences", "titlebar-font"),
    ("ORIG_PANELS_HEIGHT", "org.cinnamon", "panels-height"),
    ("ORIG_ENABLED_EXT", "org.cinnamon", "enabled-extensions"),
    ("ORIG_PICTURE_URI", "org.cinnamon.desktop.background", "picture-uri"),
    ("ORIG_TERM_DEFAULT", "org.gnome.Terminal.ProfilesList", "default"),
]
lines = [f"{k}={shlex.quote(gget(s, key))}" for k, s, key in keys]
Path(sys.argv[1]).write_text("\n".join(lines) + "\n", encoding="utf-8")
PY
    echo "  已创建 gsettings 备份: ${BACKUP_ENV}"
  else
    echo "  保留现有 gsettings 备份: ${BACKUP_ENV}"
  fi

  if [[ ! -f "${BACKUP_LAYOUT_ENV}" ]]; then
    python3 - "${BACKUP_LAYOUT_ENV}" <<'PY'
import shlex, subprocess, sys
from pathlib import Path

def gget(schema, key):
    try:
        return subprocess.check_output(["gsettings", "get", schema, key], text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ""

keys = [
    ("ORIG_PANELS_ENABLED", "org.cinnamon", "panels-enabled"),
    ("ORIG_ENABLED_APPLETS", "org.cinnamon", "enabled-applets"),
    ("ORIG_WM_BUTTON_LAYOUT", "org.cinnamon.desktop.wm.preferences", "button-layout"),
]
lines = [f"{k}={shlex.quote(gget(s, key))}" for k, s, key in keys]
Path(sys.argv[1]).write_text("\n".join(lines) + "\n", encoding="utf-8")
PY
    echo "  已创建面板布局备份: ${BACKUP_LAYOUT_ENV}"
  fi

  if [[ ! -f "${BACKUP_DESKTOP_ENV}" ]]; then
    python3 - "${BACKUP_DESKTOP_ENV}" <<'PY'
import shlex, subprocess, sys
from pathlib import Path

def gget(schema, key):
    try:
        return subprocess.check_output(["gsettings", "get", schema, key], text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ""

keys = [
    ("ORIG_SHOW_DESKTOP_ICONS", "org.nemo.desktop", "show-desktop-icons"),
    ("ORIG_CUSTOM_KEYBINDINGS", "org.cinnamon.desktop.keybindings", "custom-list"),
    ("ORIG_TERM_HEADERBAR", "org.gnome.Terminal.Legacy.Settings", "headerbar"),
]
lines = [f"{k}={shlex.quote(gget(s, key))}" for k, s, key in keys]
Path(sys.argv[1]).write_text("\n".join(lines) + "\n", encoding="utf-8")
PY
    echo "  已创建桌面设置备份: ${BACKUP_DESKTOP_ENV}"
  fi

  if [[ ! -f "${PLANK_DCONF_BACKUP}" ]] && command -v dconf >/dev/null 2>&1; then
    dconf dump /net/launchpad/plank/docks/dock1/ > "${PLANK_DCONF_BACKUP}" 2>/dev/null || true
    echo "  已备份 Plank dconf: ${PLANK_DCONF_BACKUP}"
  fi

  if [[ ! -d "${GTK4_BACKUP}" && ! -f "${GTK4_ABSENT_FLAG}" ]]; then
    if [[ -d "${HOME}/.config/gtk-4.0" ]]; then
      cp -a "${HOME}/.config/gtk-4.0" "${GTK4_BACKUP}"
      echo "  已备份: ${GTK4_BACKUP}"
    else
      touch "${GTK4_ABSENT_FLAG}"
    fi
  fi

  if [[ ! -f "${GTK3_CSS_BACKUP}" && ! -f "${GTK3_ABSENT_FLAG}" ]]; then
    if [[ -f "${GTK3_CSS}" ]]; then
      cp -a "${GTK3_CSS}" "${GTK3_CSS_BACKUP}"
      echo "  已备份: ${GTK3_CSS_BACKUP}"
    else
      touch "${GTK3_ABSENT_FLAG}"
    fi
  fi

  local rc_name rc_src rc_bak
  for rc_name in ".bashrc" ".zshrc"; do
    rc_src="${HOME}/${rc_name}"
    rc_bak="${BACKUP_DIR}/${rc_name}.bak"
    if [[ -f "${rc_src}" && ! -f "${rc_bak}" ]]; then
      cp -a "${rc_src}" "${rc_bak}"
      echo "  已备份: ${rc_bak}"
    fi
  done

  local cfg_file cfg_bak
  for cfg_file in "${FLAMESHOT_CONF}" "${COPYQ_CONF}" "${MANGOHUD_CONF}" "${BTOP_CONF}" "${WEBNCM_DESKTOP}"; do
    if [[ -f "${cfg_file}" ]]; then
      cfg_bak="${BACKUP_DIR}/$(basename "${cfg_file}").bak"
      if [[ ! -f "${cfg_bak}" ]]; then
        cp -a "${cfg_file}" "${cfg_bak}"
        echo "  已备份: ${cfg_bak}"
      fi
    fi
  done
}

# ---------------------------------------------------------------------------
# 回滚模式
# ---------------------------------------------------------------------------

do_rollback() {
  echo "==> [1/5] 恢复 gsettings 外观、面板布局与扩展..."
  if [[ ! -f "${BACKUP_ENV}" ]]; then
    echo "错误：未找到备份文件 ${BACKUP_ENV}，无法自动回滚。" >&2
    exit 1
  fi

  # shellcheck disable=SC1090
  source "${BACKUP_ENV}"

  [[ -n "${ORIG_CINN_GTK_THEME:-}" ]]   && gsettings set org.cinnamon.desktop.interface gtk-theme "${ORIG_CINN_GTK_THEME}" || true
  [[ -n "${ORIG_CINN_ICON_THEME:-}" ]]  && gsettings set org.cinnamon.desktop.interface icon-theme "${ORIG_CINN_ICON_THEME}" || true
  [[ -n "${ORIG_CINN_CURSOR_THEME:-}" ]] && gsettings set org.cinnamon.desktop.interface cursor-theme "${ORIG_CINN_CURSOR_THEME}" || true
  [[ -n "${ORIG_CINN_FONT_NAME:-}" ]]   && gsettings set org.cinnamon.desktop.interface font-name "${ORIG_CINN_FONT_NAME}" || true
  [[ -n "${ORIG_GNOME_GTK_THEME:-}" ]]  && gsettings set org.gnome.desktop.interface gtk-theme "${ORIG_GNOME_GTK_THEME}" || true
  [[ -n "${ORIG_GNOME_ICON_THEME:-}" ]] && gsettings set org.gnome.desktop.interface icon-theme "${ORIG_GNOME_ICON_THEME}" || true
  [[ -n "${ORIG_GNOME_FONT_NAME:-}" ]]  && gsettings set org.gnome.desktop.interface font-name "${ORIG_GNOME_FONT_NAME}" || true
  [[ -n "${ORIG_GNOME_MONO_FONT:-}" ]]  && gsettings set org.gnome.desktop.interface monospace-font-name "${ORIG_GNOME_MONO_FONT}" || true
  [[ -n "${ORIG_GNOME_COLOR_SCHEME:-}" ]] && gsettings set org.gnome.desktop.interface color-scheme "${ORIG_GNOME_COLOR_SCHEME}" || true
  [[ -n "${ORIG_CINN_THEME_NAME:-}" ]]  && gsettings set org.cinnamon.theme name "${ORIG_CINN_THEME_NAME}" || true
  [[ -n "${ORIG_WM_THEME:-}" ]]         && gsettings set org.cinnamon.desktop.wm.preferences theme "${ORIG_WM_THEME}" || true
  [[ -n "${ORIG_WM_TITLEBAR_FONT:-}" ]] && gsettings set org.cinnamon.desktop.wm.preferences titlebar-font "${ORIG_WM_TITLEBAR_FONT}" || true
  [[ -n "${ORIG_PANELS_HEIGHT:-}" ]]    && gsettings set org.cinnamon panels-height "${ORIG_PANELS_HEIGHT}" || true
  [[ -n "${ORIG_ENABLED_EXT:-}" ]]      && gsettings set org.cinnamon enabled-extensions "${ORIG_ENABLED_EXT}" || true
  [[ -n "${ORIG_PICTURE_URI:-}" ]]      && gsettings set org.cinnamon.desktop.background picture-uri "${ORIG_PICTURE_URI}" || true
  [[ -n "${ORIG_TERM_DEFAULT:-}" ]]     && gsettings set org.gnome.Terminal.ProfilesList default "${ORIG_TERM_DEFAULT}" || true

  if [[ -f "${BACKUP_LAYOUT_ENV}" ]]; then
    # shellcheck disable=SC1090
    source "${BACKUP_LAYOUT_ENV}"
    [[ -n "${ORIG_PANELS_ENABLED:-}" ]]  && gsettings set org.cinnamon panels-enabled "${ORIG_PANELS_ENABLED}" || true
    [[ -n "${ORIG_ENABLED_APPLETS:-}" ]] && gsettings set org.cinnamon enabled-applets "${ORIG_ENABLED_APPLETS}" || true
    [[ -n "${ORIG_WM_BUTTON_LAYOUT:-}" ]] && gsettings set org.cinnamon.desktop.wm.preferences button-layout "${ORIG_WM_BUTTON_LAYOUT}" || true
    echo "  已恢复面板布局、小程序列表与窗口按钮位置。"
  fi

  if [[ -f "${BACKUP_DESKTOP_ENV}" ]]; then
    # shellcheck disable=SC1090
    source "${BACKUP_DESKTOP_ENV}"
    [[ -n "${ORIG_SHOW_DESKTOP_ICONS:-}" ]] && gsettings set org.nemo.desktop show-desktop-icons "${ORIG_SHOW_DESKTOP_ICONS}" || true
    [[ -n "${ORIG_CUSTOM_KEYBINDINGS:-}" ]] && gsettings set org.cinnamon.desktop.keybindings custom-list "${ORIG_CUSTOM_KEYBINDINGS}" || true
    [[ -n "${ORIG_TERM_HEADERBAR:-}" ]]     && gsettings set org.gnome.Terminal.Legacy.Settings headerbar "${ORIG_TERM_HEADERBAR}" || true
    echo "  已恢复桌面图标设置、终端头栏与快捷键列表。"
  fi

  echo "==> [2/5] 停止守护进程并移除开机自启..."
  pkill -x plank >/dev/null 2>&1 || true
  rm -f "${PLANK_AUTOSTART}" "${WEBNCM_AUTOSTART}" "${WIDGETS_AUTOSTART}" "${HIDAMARI_AUTOSTART}"
  [[ -x "${WEBNCM_SIDEBAR_BIN}" ]] && "${WEBNCM_SIDEBAR_BIN}" --quit >/dev/null 2>&1 || true
  [[ -x "${WIDGETS_BIN}" ]] && "${WIDGETS_BIN}" --quit >/dev/null 2>&1 || true
  command -v flatpak >/dev/null 2>&1 && flatpak kill "${HIDAMARI_APP_ID}" >/dev/null 2>&1 || true

  if [[ -f "${PLANK_DCONF_BACKUP}" ]] && command -v dconf >/dev/null 2>&1; then
    dconf reset -f /net/launchpad/plank/docks/dock1/ >/dev/null 2>&1 || true
    if [[ -s "${PLANK_DCONF_BACKUP}" ]]; then
      dconf load /net/launchpad/plank/docks/dock1/ < "${PLANK_DCONF_BACKUP}" >/dev/null 2>&1 || true
    fi
    echo "  已恢复 Plank dconf 配置。"
  fi

  echo "==> [3/5] 恢复 gtk-3.0、gtk-4.0 与应用配置..."
  if [[ -f "${GTK3_CSS_BACKUP}" ]]; then
    mkdir -p "$(dirname "${GTK3_CSS}")"
    cp -a "${GTK3_CSS_BACKUP}" "${GTK3_CSS}"
    echo "  已恢复: ${GTK3_CSS}"
  elif [[ -f "${GTK3_ABSENT_FLAG}" ]]; then
    rm -f "${GTK3_CSS}"
    echo "  已移除原先不存在的 ${GTK3_CSS}"
  else
    remove_managed_block "${GTK3_CSS}" "${GTK3_MARK_BEGIN}" "${GTK3_MARK_END}"
  fi

  if [[ -d "${GTK4_BACKUP}" ]]; then
    rm -rf "${HOME}/.config/gtk-4.0"
    cp -a "${GTK4_BACKUP}" "${HOME}/.config/gtk-4.0"
    echo "  已恢复: ~/.config/gtk-4.0"
  elif [[ -f "${GTK4_ABSENT_FLAG}" ]]; then
    rm -rf "${HOME}/.config/gtk-4.0"
    echo "  已移除原先不存在的 ~/.config/gtk-4.0"
  fi

  local cfg_file cfg_bak
  for cfg_file in "${FLAMESHOT_CONF}" "${COPYQ_CONF}" "${MANGOHUD_CONF}" "${BTOP_CONF}" "${WEBNCM_DESKTOP}"; do
    cfg_bak="${BACKUP_DIR}/$(basename "${cfg_file}").bak"
    if [[ -f "${cfg_bak}" ]]; then
      mkdir -p "$(dirname "${cfg_file}")"
      cp -a "${cfg_bak}" "${cfg_file}"
      echo "  已恢复: ${cfg_file}"
    fi
  done

  echo "==> [4/5] 移除 Shell 主题托管块..."
  remove_managed_block "${HOME}/.bashrc" "${SHELL_MARK_BEGIN}" "${SHELL_MARK_END}"
  remove_managed_block "${HOME}/.zshrc" "${SHELL_MARK_BEGIN}" "${SHELL_MARK_END}"

  echo "==> [5/5] 重启 CopyQ 与 Flameshot（如已安装）..."
  if command -v copyq >/dev/null 2>&1; then
    copyq exit >/dev/null 2>&1 || true
    sleep 0.3
    setsid copyq </dev/null >/dev/null 2>&1 &
  fi
  if command -v flameshot >/dev/null 2>&1; then
    pkill -x flameshot >/dev/null 2>&1 || true
    sleep 0.3
    setsid flameshot </dev/null >/dev/null 2>&1 &
  fi

  echo ""
  echo "回滚完成！备份仍保留在 ${BACKUP_DIR}，下载的主题/字体/图标/扩展已保留。"
}

if [[ "${MODE}" == "rollback" ]]; then
  do_rollback
  exit 0
fi

# ---------------------------------------------------------------------------
# 模块：主题与 Cinnamon 左侧悬浮双岛栏 (--theme)
# ---------------------------------------------------------------------------

install_spice() {
  local kind="$1"
  local uuid="$2"
  local dest_root="$3"
  local target_dir="${dest_root}/${uuid}"

  if [[ "${FORCE}" -eq 0 && -f "${target_dir}/metadata.json" ]]; then
    echo "  已安装 ${kind}: ${uuid}，跳过。"
    return 0
  fi

  local zip_file="${TMPDIR_WORK}/${uuid}.zip"
  if curl -fsSL --retry 2 "${SPICES_BASE_URL}/${kind}/${uuid}.zip" -o "${zip_file}"; then
    rm -rf "${target_dir}"
    unzip -qo "${zip_file}" -d "${dest_root}"
    echo "  已安装 ${kind}: ${uuid}"
  else
    warn_fail "${kind} 下载失败: ${uuid}"
    return 1
  fi
}

run_theme_module() {
  echo ""
  echo "==================== [主题模块] ===================="
  local missing=()
  local cmd
  for cmd in sassc git curl unzip fc-cache python3; do
    command -v "${cmd}" >/dev/null 2>&1 || missing+=("${cmd}")
  done
  if [[ "${#missing[@]}" -gt 0 ]]; then
    echo "错误：主题模块缺少依赖: ${missing[*]}" >&2
    echo "请先运行 bash scripts/check-deps.sh 查看安装建议。" >&2
    exit 1
  fi

  echo "==> 安装 JetBrainsMono Nerd Font 与 Cinzel 艺术字体..."
  if [[ "${FORCE}" -eq 1 ]] || ! fc-list : family 2>/dev/null | grep -i "JetBrainsMono Nerd" >/dev/null; then
    local font_zip="${TMPDIR_WORK}/JetBrainsMono.zip"
    if curl -fSL --retry 2 -o "${font_zip}" "${FONT_ZIP_URL}"; then
      mkdir -p "${FONT_DIR}"
      unzip -qo -j "${font_zip}" '*.ttf' -d "${FONT_DIR}"
      fc-cache -f "${FONT_DIR}" >/dev/null 2>&1 || true
      echo "  字体安装完成: ${FONT_DIR}"
    else
      warn_fail "JetBrainsMono Nerd Font 下载失败"
    fi
  else
    echo "  JetBrainsMono Nerd Font 已安装，跳过。"
  fi

  if [[ "${FORCE}" -eq 1 || ! -s "${ART_FONT_DIR}/Cinzel.ttf" ]]; then
    mkdir -p "${ART_FONT_DIR}"
    if curl -fSL --retry 2 -o "${ART_FONT_DIR}/Cinzel.ttf" "${CINZEL_FONT_URL}"; then
      fc-cache -f "${ART_FONT_DIR}" >/dev/null 2>&1 || true
      echo "  艺术字体安装完成: Cinzel"
    else
      warn_fail "Cinzel 艺术字体下载失败"
    fi
  else
    echo "  Cinzel 艺术字体已安装，跳过。"
  fi

  echo "==> 编译安装 Colloid-Purple-Dark-Catppuccin 与左侧双岛悬浮变体..."
  mkdir -p "${HOME}/.themes"
  local colloid_theme_name=""
  colloid_theme_name="$(detect_colloid_theme_name || true)"
  if [[ "${FORCE}" -eq 1 || -z "${colloid_theme_name}" || ! -f "${HOME}/.themes/${colloid_theme_name}/cinnamon/cinnamon.css" ]]; then
    local colloid_src="${TMPDIR_WORK}/Colloid-gtk-theme"
    if git clone --depth 1 "${COLLOID_REPO_URL}" "${colloid_src}"; then
      (
        cd "${colloid_src}"
        ./install.sh -d "${HOME}/.themes" -t purple -c dark -s standard --tweaks catppuccin rimless normal
      )
      colloid_theme_name="$(detect_colloid_theme_name || true)"
    else
      echo "错误：无法克隆 Colloid-gtk-theme 仓库。" >&2
      exit 1
    fi
  fi

  if [[ -z "${colloid_theme_name}" || ! -f "${HOME}/.themes/${colloid_theme_name}/cinnamon/cinnamon.css" ]]; then
    echo "错误：未检测到编译完成的 Colloid Purple Dark Catppuccin 主题。" >&2
    exit 1
  fi
  echo "  基础主题就绪: ${colloid_theme_name}"

  rm -rf "${COLLOID_FLOAT_DIR}"
  cp -a "${HOME}/.themes/${colloid_theme_name}" "${COLLOID_FLOAT_DIR}"
  if [[ -f "${COLLOID_FLOAT_DIR}/index.theme" ]]; then
    sed -i -E "s/^Name=.*/Name=${COLLOID_FLOAT_NAME}/" "${COLLOID_FLOAT_DIR}/index.theme"
    sed -i -E "s/^(GtkTheme|MetacityTheme)=.*/\1=${colloid_theme_name}/" "${COLLOID_FLOAT_DIR}/index.theme"
  fi

  replace_managed_block \
    "${COLLOID_FLOAT_DIR}/cinnamon/cinnamon.css" \
    "${CONFIG_SRC_DIR}/cinnamon/float-panel.css" \
    "${CSS_MARK_BEGIN}" "${CSS_MARK_END}"

  replace_managed_block \
    "${GTK3_CSS}" \
    "${CONFIG_SRC_DIR}/cinnamon/gtk3-headerbar.css" \
    "${GTK3_MARK_BEGIN}" "${GTK3_MARK_END}"

  echo "==> 安装用户级 Papirus-Dark 图标与 cat-mocha-lavender 文件夹配色..."
  mkdir -p "${ICONS_DIR}"
  local papirus_ok=0
  if [[ "${FORCE}" -eq 1 || ! -d "${PAPIRUS_DARK_DIR}" || ! -d "${ICONS_DIR}/Papirus" ]]; then
    if curl -fsSL --max-time 25 https://git.io/papirus-icon-theme-install 2>/dev/null | env DESTDIR="${ICONS_DIR}" sh >/dev/null 2>&1; then
      [[ -d "${PAPIRUS_DARK_DIR}" && -d "${ICONS_DIR}/Papirus" ]] && papirus_ok=1
    fi
    if [[ "${papirus_ok}" -eq 0 ]]; then
      local papirus_repo="${TMPDIR_WORK}/papirus-icon-theme"
      if git clone --depth 1 https://github.com/PapirusDevelopmentTeam/papirus-icon-theme.git "${papirus_repo}"; then
        rm -rf "${ICONS_DIR}/Papirus" "${PAPIRUS_DARK_DIR}"
        cp -a "${papirus_repo}/Papirus" "${ICONS_DIR}/"
        cp -a "${papirus_repo}/Papirus-Dark" "${ICONS_DIR}/"
        papirus_ok=1
      else
        warn_fail "Papirus 图标主题克隆失败"
      fi
    fi
  else
    echo "  Papirus-Dark 已存在，跳过图标包安装。"
    papirus_ok=1
  fi

  if [[ "${papirus_ok}" -eq 1 ]]; then
    local folder_link=""
    folder_link="$(readlink "${PAPIRUS_DARK_DIR}/48x48/places/folder.svg" 2>/dev/null || true)"
    if [[ "${FORCE}" -eq 1 || "${folder_link}" != *"cat-mocha-lavender"* ]]; then
      local pf_repo="${TMPDIR_WORK}/catppuccin-papirus-folders"
      if git clone --depth 1 https://github.com/catppuccin/papirus-folders.git "${pf_repo}" \
         && cp -rf "${pf_repo}/src/"* "${ICONS_DIR}/Papirus/" \
         && curl -fSL --retry 2 -o "${TMPDIR_WORK}/papirus-folders" "${PAPIRUS_FOLDERS_URL}"; then
        chmod +x "${TMPDIR_WORK}/papirus-folders"
        if "${TMPDIR_WORK}/papirus-folders" -C cat-mocha-lavender --theme Papirus-Dark -u >/dev/null 2>&1; then
          echo "  已设置 Papirus-Dark 文件夹配色: cat-mocha-lavender"
        else
          warn_fail "papirus-folders 执行失败"
        fi
        command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -f "${PAPIRUS_DARK_DIR}" >/dev/null 2>&1 || true
      else
        warn_fail "catppuccin/papirus-folders 下载失败"
      fi
    else
      echo "  Papirus-Dark 已使用 cat-mocha-lavender，跳过。"
    fi
  fi

  echo "==> 安装 Cinnamenu@json 与 4 个 Cinnamon 增强扩展..."
  mkdir -p "${SPICES_APPLET_DIR}" "${SPICES_EXT_DIR}" "${SPICES_CONF_DIR}"
  install_spice "applets" "Cinnamenu@json" "${SPICES_APPLET_DIR}" || true
  local ext
  for ext in "${EXTENSIONS[@]}"; do
    install_spice "extensions" "${ext}" "${SPICES_EXT_DIR}" || true
  done

  local cm_schema="${SPICES_APPLET_DIR}/Cinnamenu@json/5.8/settings-schema.json"
  local cm_conf="${SPICES_CONF_DIR}/Cinnamenu@json/0.json"
  if [[ -f "${cm_schema}" && ( "${FORCE}" -eq 1 || ! -f "${cm_conf}" ) ]]; then
    seed_spice_config "${cm_schema}" "${cm_conf}" \
      '{"applications-view-mode": 1, "menu-icon-custom": true, "menu-icon": "view-app-grid-symbolic", "menu-icon-size-custom": true, "menu-icon-size": 18, "menu-label": "", "show-sidebar": true, "use-box-style": true, "use-tile-style": true}'
  fi

  local rc_schema="${SPICES_EXT_DIR}/RoundedCorners@klangman/6.0/settings-schema.json"
  local rc_conf="${SPICES_CONF_DIR}/RoundedCorners@klangman/RoundedCorners@klangman.json"
  if [[ -f "${rc_schema}" && ( "${FORCE}" -eq 1 || ! -f "${rc_conf}" ) ]]; then
    seed_spice_config "${rc_schema}" "${rc_conf}" \
      '{"auto-include": true, "corner-radius": 12, "corners-top": true, "corners-bottom": true, "disable-maximized": true, "disable-tiled": true, "border-width": 1, "border-color": "rgba(180,190,254,0.22)", "border-color-unfocused": "rgba(88,91,112,0.18)", "shadow-enabled": true, "shadow-size": 18, "shadow-opacity": 42}'
  fi
  ensure_rounded_corners_exclusion "${WIDGET_WM_CLASS}" "${WEBNCM_HANDLE_WM_CLASS}"

  local bc_schema="${SPICES_EXT_DIR}/BlurCinnamon@klangman/6.0/settings-schema.json"
  local bc_conf="${SPICES_CONF_DIR}/BlurCinnamon@klangman/BlurCinnamon@klangman.json"
  if [[ -f "${bc_schema}" && ( "${FORCE}" -eq 1 || ! -f "${bc_conf}" ) ]]; then
    seed_spice_config "${bc_schema}" "${bc_conf}" \
      '{"enable-overview-effects": true, "enable-expo-effects": true, "enable-panels-effects": false, "enable-popup-effects": true, "enable-appswitcher-effects": true}'
  fi

  echo "==> 应用主题、左侧垂直悬浮双岛栏与扩展（并强制 Muffin 重载帧 CSS）..."
  gsettings set org.cinnamon.desktop.interface gtk-theme "${colloid_theme_name}"
  gsettings set org.cinnamon.desktop.interface font-name "Noto Sans CJK SC 10"
  gsettings set org.gnome.desktop.interface gtk-theme "${colloid_theme_name}"
  gsettings set org.gnome.desktop.interface font-name "Noto Sans CJK SC 10"
  gsettings set org.gnome.desktop.interface color-scheme "prefer-dark"
  gsettings set org.gnome.desktop.interface monospace-font-name "JetBrainsMono Nerd Font 11"
  if [[ -d "${PAPIRUS_DARK_DIR}" ]]; then
    gsettings set org.cinnamon.desktop.interface icon-theme "Papirus-Dark"
    gsettings set org.gnome.desktop.interface icon-theme "Papirus-Dark"
  fi

  # 强制切换一次窗口管理器主题，确保 Muffin 立即重载含 transition: none; 的帧 CSS
  force_reload_wm_theme "${colloid_theme_name}"
  gsettings set org.cinnamon.desktop.wm.preferences titlebar-font "Noto Sans CJK SC Bold 10"
  gsettings set org.cinnamon.desktop.wm.preferences button-layout ":minimize,maximize,close"

  # 左侧垂直悬浮双岛栏（1:0:left / 1:40，移除 calendar@cinnamon.org）
  gsettings set org.cinnamon panels-enabled "['1:0:left']"
  gsettings set org.cinnamon panels-height "['1:40']"
  gsettings set org.cinnamon enabled-applets "['panel1:left:0:Cinnamenu@json:0', 'panel1:right:0:systray@cinnamon.org:3', 'panel1:right:1:xapp-status@cinnamon.org:4', 'panel1:right:2:notifications@cinnamon.org:5', 'panel1:right:3:printers@cinnamon.org:6', 'panel1:right:4:removable-drives@cinnamon.org:7', 'panel1:right:5:keyboard@cinnamon.org:8', 'panel1:right:6:favorites@cinnamon.org:9', 'panel1:right:7:network@cinnamon.org:10', 'panel1:right:8:sound@cinnamon.org:11', 'panel1:right:9:power@cinnamon.org:12', 'panel1:right:10:cornerbar@cinnamon.org:14']"

  # 启用 4 个扩展并停用冲突的 transparent-panels@germanfr
  python3 - "${SPICES_EXT_DIR}" "${CONFLICT_EXTENSION}" "${EXTENSIONS[@]}" <<'PY'
import subprocess, sys
from pathlib import Path

ext_dir = Path(sys.argv[1])
conflict = sys.argv[2]
candidates = sys.argv[3:]
enabled = [u for u in candidates if u != conflict and (ext_dir / u / "metadata.json").exists()]
val = "[" + ", ".join(repr(u) for u in enabled) + "]"
subprocess.check_call(["gsettings", "set", "org.cinnamon", "enabled-extensions", val])
print("  已启用扩展:", enabled)
PY

  # GTK4 符号链接
  mkdir -p "${HOME}/.config/gtk-4.0"
  local item
  for item in gtk.css gtk-dark.css assets; do
    if [[ -e "${HOME}/.themes/${colloid_theme_name}/gtk-4.0/${item}" ]]; then
      ln -sfn "${HOME}/.themes/${colloid_theme_name}/gtk-4.0/${item}" "${HOME}/.config/gtk-4.0/${item}"
    fi
  done

  reload_cinnamon_theme "${COLLOID_FLOAT_NAME}"
  gsettings set org.nemo.desktop show-desktop-icons false >/dev/null 2>&1 || true

  # GNOME Terminal 配置（若存在 schema）
  if gsettings list-schemas 2>/dev/null | grep -x "org.gnome.Terminal.ProfilesList" >/dev/null; then
    echo "==> 配置 GNOME Terminal (headerbar=true + Catppuccin Mocha)..."
    python3 - <<'PY'
import ast, subprocess, uuid

def gget(schema, key):
    return subprocess.check_output(["gsettings", "get", schema, key], text=True).strip()

def gset(schema, key, val):
    subprocess.check_call(["gsettings", "set", schema, key, val])

def dwrite(path, val):
    subprocess.check_call(["dconf", "write", path, val])

raw_list = gget("org.gnome.Terminal.ProfilesList", "list")
if raw_list.startswith("@as "):
    raw_list = raw_list[4:]
profiles = ast.literal_eval(raw_list)

target_uuid = None
for p in profiles:
    try:
        name = subprocess.check_output(
            ["dconf", "read", f"/org/gnome/terminal/legacy/profiles:/:{p}/visible-name"],
            text=True
        ).strip().strip("'")
    except subprocess.CalledProcessError:
        name = ""
    if name == "Catppuccin Mocha":
        target_uuid = p
        break

if target_uuid is None:
    target_uuid = str(uuid.uuid4())
    profiles.append(target_uuid)
    gset("org.gnome.Terminal.ProfilesList", "list", "[" + ", ".join(repr(p) for p in profiles) + "]")

base = f"/org/gnome/terminal/legacy/profiles:/:{target_uuid}"
dwrite(f"{base}/visible-name", "'Catppuccin Mocha'")
dwrite(f"{base}/use-theme-colors", "false")
dwrite(f"{base}/background-color", "'#1e1e2e'")
dwrite(f"{base}/foreground-color", "'#cdd6f4'")
dwrite(f"{base}/cursor-colors-set", "true")
dwrite(f"{base}/cursor-background-color", "'#f5e0dc'")
dwrite(f"{base}/cursor-foreground-color", "'#1e1e2e'")
dwrite(f"{base}/highlight-colors-set", "true")
dwrite(f"{base}/highlight-background-color", "'#585b70'")
dwrite(f"{base}/highlight-foreground-color", "'#cdd6f4'")
dwrite(f"{base}/bold-is-bright", "false")
palette = [
    "#45475a", "#f38ba8", "#a6e3a1", "#f9e2af",
    "#89b4fa", "#f5c2e7", "#94e2d5", "#bac2de",
    "#585b70", "#f38ba8", "#a6e3a1", "#f9e2af",
    "#89b4fa", "#f5c2e7", "#94e2d5", "#a6adc8",
]
dwrite(f"{base}/palette", "[" + ", ".join(repr(c) for c in palette) + "]")
dwrite(f"{base}/use-system-font", "false")
dwrite(f"{base}/font", "'JetBrainsMono Nerd Font 11'")
dwrite(f"{base}/use-transparent-background", "true")
dwrite(f"{base}/background-transparency-percent", "8")
dwrite(f"{base}/default-size-columns", "110")
dwrite(f"{base}/default-size-rows", "30")
gset("org.gnome.Terminal.ProfilesList", "default", repr(target_uuid))
PY
    gsettings set org.gnome.Terminal.Legacy.Settings headerbar true >/dev/null 2>&1 || true
  fi

  # 可选 CLI 工具配色（检测到已安装才写入/更新，否则跳过不报错）
  echo "==> 按需配置已安装的 CLI / 工具 Catppuccin Mocha 配色..."
  if command -v starship >/dev/null 2>&1 || [[ -x "${HOME}/.local/bin/starship" ]]; then
    mkdir -p "$(dirname "${STARSHIP_CONF}")"
    cp -f "${CONFIG_SRC_DIR}/cli/starship.toml" "${STARSHIP_CONF}"
    echo "  已更新 Starship: ${STARSHIP_CONF}"
  else
    echo "  [跳过] 未检测到 starship"
  fi

  local has_bat=0 bat_cmd=""
  if command -v batcat >/dev/null 2>&1; then
    has_bat=1; bat_cmd="batcat"
  elif command -v bat >/dev/null 2>&1; then
    has_bat=1; bat_cmd="bat"
  fi
  if [[ "${has_bat}" -eq 1 ]]; then
    mkdir -p "${BAT_THEME_DIR}"
    if [[ "${FORCE}" -eq 1 || ! -f "${BAT_THEME_FILE}" ]]; then
      if curl -fSL --retry 2 -o "${BAT_THEME_FILE}" "${BAT_THEME_URL}"; then
        "${bat_cmd}" cache --build >/dev/null 2>&1 || true
        echo "  已更新 ${bat_cmd} 主题: Catppuccin Mocha"
      else
        warn_fail "bat 主题下载失败"
      fi
    fi
  else
    echo "  [跳过] 未检测到 bat / batcat"
  fi

  if command -v btop >/dev/null 2>&1; then
    mkdir -p "${BTOP_THEME_DIR}"
    if [[ "${FORCE}" -eq 1 || ! -f "${BTOP_THEME_FILE}" ]]; then
      curl -fSL --retry 2 -o "${BTOP_THEME_FILE}" "${BTOP_THEME_URL}" || warn_fail "btop 主题下载失败"
    fi
    if [[ -f "${BTOP_CONF}" ]]; then
      if grep '^color_theme' "${BTOP_CONF}" >/dev/null 2>&1; then
        sed -i 's|^color_theme\s*=.*|color_theme = "catppuccin_mocha"|' "${BTOP_CONF}"
      else
        echo 'color_theme = "catppuccin_mocha"' >> "${BTOP_CONF}"
      fi
      if grep '^theme_background' "${BTOP_CONF}" >/dev/null 2>&1; then
        sed -i 's|^theme_background\s*=.*|theme_background = False|' "${BTOP_CONF}"
      else
        echo 'theme_background = False' >> "${BTOP_CONF}"
      fi
    else
      cp -f "${CONFIG_SRC_DIR}/cli/btop.conf.snippet" "${BTOP_CONF}"
    fi
    echo "  已更新 btop: ${BTOP_CONF}"
  else
    echo "  [跳过] 未检测到 btop"
  fi

  # Shell 托管块：仅在检测到相应工具或 shell rc 文件存在时写入
  local has_fzf=0 has_eza=0 has_starship=0
  command -v fzf >/dev/null 2>&1 && has_fzf=1
  command -v eza >/dev/null 2>&1 && has_eza=1
  (command -v starship >/dev/null 2>&1 || [[ -x "${HOME}/.local/bin/starship" ]]) && has_starship=1
  if [[ "${has_bat}" -eq 1 || "${has_fzf}" -eq 1 || "${has_eza}" -eq 1 || "${has_starship}" -eq 1 ]]; then
    local shell_name rc_file block_file
    for shell_name in zsh bash; do
      rc_file="${HOME}/.${shell_name}rc"
      [[ -f "${rc_file}" ]] || continue
      block_file="${TMPDIR_WORK}/shell-block-${shell_name}"
      {
        echo "${SHELL_MARK_BEGIN}"
        [[ "${has_bat}" -eq 1 ]] && echo 'export BAT_THEME="Catppuccin Mocha"'
        [[ "${has_fzf}" -eq 1 ]] && echo 'export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:-} --color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8,fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc,marker:#b4befe,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8,border:#313244"'
        [[ "${has_eza}" -eq 1 ]] && echo 'export EZA_COLORS="da=38;2;147;153;178:uu=38;2;180;190;254:sn=38;2;166;227;161:sb=38;2;166;227;161"'
        if [[ "${has_starship}" -eq 1 ]]; then
          echo "if command -v starship >/dev/null 2>&1; then"
          echo "  eval \"\$(starship init ${shell_name})\""
          echo "fi"
        fi
        echo "${SHELL_MARK_END}"
      } > "${block_file}"
      replace_managed_block "${rc_file}" "${block_file}" "${SHELL_MARK_BEGIN}" "${SHELL_MARK_END}"
    done
  fi

  if command -v mangohud >/dev/null 2>&1; then
    mkdir -p "$(dirname "${MANGOHUD_CONF}")"
    if [[ ! -f "${MANGOHUD_CONF}" || "${FORCE}" -eq 1 ]]; then
      cp -f "${CONFIG_SRC_DIR}/cli/MangoHud.conf" "${MANGOHUD_CONF}"
    else
      python3 - "${MANGOHUD_CONF}" "${CONFIG_SRC_DIR}/cli/MangoHud.conf" "${SHELL_MARK_BEGIN}" "${SHELL_MARK_END}" <<'PY'
import sys
from pathlib import Path

target = Path(sys.argv[1])
template = Path(sys.argv[2]).read_text(encoding="utf-8").splitlines()
mark_begin, mark_end = sys.argv[3], sys.argv[4]

colors = {}
in_block = False
for line in template:
    s = line.strip()
    if s == mark_begin:
        in_block = True
        continue
    if s == mark_end:
        in_block = False
        continue
    if in_block and "=" in s and not s.startswith("#"):
        k, v = s.split("=", 1)
        colors[k.strip()] = v.strip()

raw_lines = target.read_text(encoding="utf-8").splitlines()
outside = []
skip = False
for line in raw_lines:
    if line.strip() == mark_begin:
        skip = True; continue
    if line.strip() == mark_end:
        skip = False; continue
    if not skip:
        outside.append(line)

updated = set()
new_out = []
for line in outside:
    s = line.strip()
    if s and not s.startswith("#") and "=" in s:
        k = s.split("=", 1)[0].strip()
        if k in colors:
            new_out.append(f"{k}={colors[k]}")
            updated.add(k)
            continue
    new_out.append(line)

missing = [f"{k}={v}" for k, v in colors.items() if k not in updated]
if missing:
    if new_out and new_out[-1].strip() != "":
        new_out.append("")
    new_out.append(mark_begin)
    new_out.extend(missing)
    new_out.append(mark_end)
target.write_text("\n".join(new_out).rstrip("\n") + "\n", encoding="utf-8")
PY
    fi
    echo "  已更新 MangoHud: ${MANGOHUD_CONF}"
  else
    echo "  [跳过] 未检测到 mangohud"
  fi

  if command -v flameshot >/dev/null 2>&1; then
    pkill -x flameshot >/dev/null 2>&1 || true
    sleep 0.2
    mkdir -p "$(dirname "${FLAMESHOT_CONF}")"
    if [[ ! -f "${FLAMESHOT_CONF}" ]]; then
      cp -f "${CONFIG_SRC_DIR}/cli/flameshot.ini" "${FLAMESHOT_CONF}"
    else
      python3 - "${FLAMESHOT_CONF}" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
updates = {"uiColor": "#b4befe", "contrastUiColor": "#1e1e2e", "drawColor": "#f38ba8"}
lines = path.read_text(encoding="utf-8").splitlines()
out, in_general, seen_general, written = [], False, False, set()
for line in lines:
    s = line.strip()
    if s.startswith("[") and s.endswith("]"):
        if in_general:
            for k, v in updates.items():
                if k not in written:
                    out.append(f"{k}={v}"); written.add(k)
        in_general = (s == "[General]")
        seen_general = seen_general or in_general
        out.append(line)
        continue
    if in_general and "=" in s and not s.startswith(("#", ";")):
        k = s.split("=", 1)[0].strip()
        if k in updates:
            out.append(f"{k}={updates[k]}"); written.add(k)
            continue
    out.append(line)
if not seen_general:
    out.insert(0, "[General]")
    for k, v in updates.items():
        out.append(f"{k}={v}")
elif in_general:
    for k, v in updates.items():
        if k not in written:
            out.append(f"{k}={v}")
path.write_text("\n".join(out).rstrip("\n") + "\n", encoding="utf-8")
PY
    fi
    setsid flameshot </dev/null >/dev/null 2>&1 &
    echo "  已更新 Flameshot: ${FLAMESHOT_CONF}"
  else
    echo "  [跳过] 未检测到 flameshot"
  fi

  if command -v copyq >/dev/null 2>&1; then
    copyq exit >/dev/null 2>&1 || true
    sleep 0.3
    mkdir -p "$(dirname "${COPYQ_CONF}")"
    python3 - "${COPYQ_CONF}" "${CONFIG_SRC_DIR}/cli/copyq-theme.ini" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
theme_block = Path(sys.argv[2]).read_text(encoding="utf-8").strip()
lines = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
out, in_theme = [], False
for line in lines:
    s = line.strip()
    if s.startswith("[") and s.endswith("]"):
        in_theme = (s == "[Theme]")
        if in_theme:
            continue
    if not in_theme:
        out.append(line)
while out and out[-1].strip() == "":
    out.pop()
if out:
    out.append("")
out.append(theme_block)
path.write_text("\n".join(out) + "\n", encoding="utf-8")
PY
    setsid copyq </dev/null >/dev/null 2>&1 &
    echo "  已更新 CopyQ [Theme]: ${COPYQ_CONF}"
  else
    echo "  [跳过] 未检测到 copyq"
  fi
}

# ---------------------------------------------------------------------------
# 模块：Plank 底部程序坞 (--dock)
# ---------------------------------------------------------------------------

run_dock_module() {
  echo ""
  echo "==================== [程序坞模块] ===================="
  if ! command -v plank >/dev/null 2>&1; then
    echo "错误：未检测到 plank，请先运行 bash scripts/check-deps.sh 查看安装建议。" >&2
    exit 1
  fi

  pkill -x plank >/dev/null 2>&1 || true
  mkdir -p "${PLANK_THEME_DIR}" "${PLANK_LAUNCHERS_DIR}" "$(dirname "${PLANK_AUTOSTART}")"

  cp -f "${CONFIG_SRC_DIR}/plank/Catppuccin-Mocha.dock.theme" "${PLANK_THEME_DIR}/dock.theme"
  echo "  已安装备选皮肤: ${PLANK_THEME_DIR}/dock.theme"

  # 自动探测本机已安装应用（firefox / nemo / Terminal / 浏览器 / web-ncm）
  rm -f "${PLANK_LAUNCHERS_DIR}"/*.dockitem
  local pinned=()
  local app_file=""

  for name in firefox.desktop nemo.desktop org.gnome.Terminal.desktop; do
    app_file="$(find_desktop_file "${name}" || true)"
    [[ -n "${app_file}" ]] && pinned+=("${app_file}")
  done

  for browser_desktop in google-chrome.desktop chromium.desktop chromium-browser.desktop brave-browser.desktop microsoft-edge.desktop; do
    app_file="$(find_desktop_file "${browser_desktop}" || true)"
    if [[ -n "${app_file}" ]]; then
      pinned+=("${app_file}")
      break
    fi
  done

  if [[ -f "${WEBNCM_DESKTOP}" ]]; then
    pinned+=("${WEBNCM_DESKTOP}")
  fi

  local dock_items_py="["
  local dpath base item_name
  for dpath in "${pinned[@]}"; do
    base="$(basename "${dpath}" .desktop)"
    item_name="${base}.dockitem"
    cat > "${PLANK_LAUNCHERS_DIR}/${item_name}" <<EOF
[PlankDockItemPreferences]
Launcher=file://${dpath}
EOF
    [[ "${dock_items_py}" != "[" ]] && dock_items_py+=", "
    dock_items_py+="'${item_name}'"
  done
  dock_items_py+="]"

  local current_theme=""
  current_theme="$(gsettings get "${PLANK_SCHEMA}" theme 2>/dev/null || echo "''")"
  if [[ "${DOCK_THEME_SET}" -eq 1 || -z "${current_theme}" || "${current_theme}" == "''" || "${current_theme}" == "'Default'" ]]; then
    gsettings set "${PLANK_SCHEMA}" theme "'${DOCK_THEME}'"
    echo "  Plank 主题已设为: ${DOCK_THEME}"
  else
    echo "  保留现有 Plank 主题: ${current_theme}"
  fi

  gsettings set "${PLANK_SCHEMA}" position "'bottom'"
  gsettings set "${PLANK_SCHEMA}" alignment "'center'"
  gsettings set "${PLANK_SCHEMA}" items-alignment "'center'"
  gsettings set "${PLANK_SCHEMA}" icon-size 44
  gsettings set "${PLANK_SCHEMA}" zoom-enabled true
  gsettings set "${PLANK_SCHEMA}" zoom-percent 135
  gsettings set "${PLANK_SCHEMA}" hide-mode "'intelligent'"
  gsettings set "${PLANK_SCHEMA}" show-dock-item false
  gsettings set "${PLANK_SCHEMA}" dock-items "${dock_items_py}"

  cat > "${PLANK_AUTOSTART}" <<'EOF'
[Desktop Entry]
Type=Application
Name=Plank
Comment=Centered dock for mint-catppuccin-desktop
Exec=plank
Icon=plank
Terminal=false
StartupNotify=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=2
EOF

  sleep 0.3
  setsid plank </dev/null >/dev/null 2>&1 &
  echo "  已启动 Plank（固定应用数: ${#pinned[@]}）"
}

# ---------------------------------------------------------------------------
# 模块：壁纸与 Hidamari 动态壁纸 (--wallpaper)
# ---------------------------------------------------------------------------

run_wallpaper_module() {
  echo ""
  echo "==================== [壁纸模块] ===================="
  local pictures_dir videos_dir wallpaper_dir video_wallpaper_dir
  pictures_dir="$(resolve_xdg_dir "PICTURES" "Pictures")"
  videos_dir="$(resolve_xdg_dir "VIDEOS" "Videos")"
  wallpaper_dir="${pictures_dir}/Wallpapers/catppuccin"
  video_wallpaper_dir="${videos_dir}/Wallpapers"

  mkdir -p "${wallpaper_dir}"
  local wall_files=(
    "Clearnight.jpg"
    "Cloudsnight.jpg"
    "Rainnight.jpg"
    "forrest.png"
    "shaded_landscape.png"
    "evening-sky.png"
    "tropic_island_night.jpg"
  )
  local wall_base="https://raw.githubusercontent.com/zhichaoh/catppuccin-wallpapers/main/landscapes"
  local wf dest selected_wall=""
  for wf in "${wall_files[@]}"; do
    dest="${wallpaper_dir}/${wf}"
    if [[ "${FORCE}" -eq 1 || ! -s "${dest}" ]]; then
      if ! curl -fSL --retry 2 -o "${dest}" "${wall_base}/${wf}"; then
        rm -f "${dest}"
        warn_fail "壁纸下载失败: ${wf}"
        continue
      fi
    fi
    if [[ "${wf}" == "Clearnight.jpg" && -s "${dest}" ]]; then
      selected_wall="${dest}"
    elif [[ -z "${selected_wall}" && -s "${dest}" ]]; then
      selected_wall="${dest}"
    fi
  done

  if [[ -n "${selected_wall}" ]]; then
    local wall_uri
    wall_uri="$(python3 -c 'import pathlib, sys; print(pathlib.Path(sys.argv[1]).resolve().as_uri())' "${selected_wall}")"
    gsettings set org.cinnamon.desktop.background picture-uri "${wall_uri}"
    echo "  已设置静态壁纸: ${selected_wall}"
  else
    warn_fail "未能获取任何壁纸，保留原设置"
  fi

  mkdir -p "${video_wallpaper_dir}" "$(dirname "${HIDAMARI_AUTOSTART}")"
  if [[ "${SKIP_HIDAMARI}" -eq 1 ]]; then
    echo "  已传 --skip-hidamari，跳过 Hidamari 安装。"
    return 0
  fi

  if ! command -v flatpak >/dev/null 2>&1; then
    echo "  [跳过] 未检测到 flatpak，跳过 Hidamari 动态壁纸安装。"
    return 0
  fi

  flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 || true
  if ! flatpak info "${HIDAMARI_APP_ID}" >/dev/null 2>&1; then
    if flatpak install --user -y flathub "${HIDAMARI_APP_ID}"; then
      echo "  已安装用户级 Hidamari: ${HIDAMARI_APP_ID}"
    else
      warn_fail "Hidamari 安装失败（可稍后手动执行 flatpak install --user flathub ${HIDAMARI_APP_ID}）"
      return 0
    fi
  else
    echo "  Hidamari 已安装，跳过下载。"
  fi

  flatpak override --user "${HIDAMARI_APP_ID}" --filesystem=xdg-videos/Wallpapers:ro >/dev/null 2>&1 || true
  local hidamari_cfg="${HOME}/.var/app/${HIDAMARI_APP_ID}/config/hidamari/config.json"
  mkdir -p "$(dirname "${hidamari_cfg}")"
  python3 - "${hidamari_cfg}" "${video_wallpaper_dir}" <<'PY'
import json, sys
from pathlib import Path

cfg_path = Path(sys.argv[1])
vid_dir = Path(sys.argv[2])
videos = sorted([p for p in vid_dir.iterdir() if p.suffix.lower() in (".mp4", ".webm", ".mkv")]) if vid_dir.exists() else []
data = {}
if cfg_path.exists():
    try:
        data = json.loads(cfg_path.read_text(encoding="utf-8"))
    except Exception:
        data = {}

data.setdefault("version", 4)
data.setdefault("mode", "MODE_VIDEO")
data["is_mute"] = True
data["is_pause_when_maximized"] = True
data["is_pause_when_fullscreen"] = True
data.setdefault("is_detect_maximized", True)
data.setdefault("is_first_time", False)
if videos and not data.get("data_source"):
    data["data_source"] = {"Default": str(videos[0])}

cfg_path.write_text(json.dumps(data, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")
print(f"  已写入 Hidamari 配置: {cfg_path}")
PY

  cat > "${HIDAMARI_AUTOSTART}" <<EOF
[Desktop Entry]
Type=Application
Name=Hidamari
Comment=Video wallpaper for Linux (auto-pause when maximized/fullscreen)
Exec=flatpak run ${HIDAMARI_APP_ID} -b
Icon=${HIDAMARI_APP_ID}
Terminal=false
StartupNotify=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=2
EOF

  if [[ -n "$(ls -A "${video_wallpaper_dir}" 2>/dev/null || true)" ]]; then
    flatpak kill "${HIDAMARI_APP_ID}" >/dev/null 2>&1 || true
    sleep 0.3
    setsid flatpak run "${HIDAMARI_APP_ID}" -b </dev/null >/dev/null 2>&1 &
    sleep 1.0
    [[ -x "${WIDGETS_BIN}" ]] && "${WIDGETS_BIN}" --raise-desktop >/dev/null 2>&1 || true
    echo "  已在后台启动 Hidamari 动态壁纸"
  else
    echo "  提示：${video_wallpaper_dir} 暂无视频文件，放入 MP4/WebM 后打开 Hidamari 选择即可。"
  fi
}

# ---------------------------------------------------------------------------
# 模块：轻玻璃桌面三卡片与居中艺术时钟 (--widgets)
# ---------------------------------------------------------------------------

run_widgets_module() {
  echo ""
  echo "==================== [卡片与时钟模块] ===================="
  mkdir -p "${HOME}/.local/bin" "${APP_CONFIG_DIR}" "$(dirname "${WIDGETS_AUTOSTART}")"

  if [[ ! -f "${WIDGETS_SRC}" ]]; then
    warn_fail "未找到 ${WIDGETS_SRC}，跳过桌面卡片安装"
    return 0
  fi

  cp -f "${WIDGETS_SRC}" "${WIDGETS_BIN}"
  chmod +x "${WIDGETS_BIN}"
  echo "  已安装: ${WIDGETS_BIN}"

  python3 - "${CONFIG_SRC_DIR}/widgets/desktop-widgets.example.json" "${WIDGETS_CONF}" \
    "${FORCE}" "${CITY}" "${CITY_SET}" "${LAT}" "${LAT_SET}" "${LON}" "${LON_SET}" <<'PY'
import json, sys
from pathlib import Path

example_path = Path(sys.argv[1])
target_path = Path(sys.argv[2])
force = sys.argv[3] == "1"
city, city_set = sys.argv[4], sys.argv[5] == "1"
lat, lat_set = float(sys.argv[6]), sys.argv[7] == "1"
lon, lon_set = float(sys.argv[8]), sys.argv[9] == "1"

if target_path.exists() and not force:
    data = json.loads(target_path.read_text(encoding="utf-8"))
    if city_set or lat_set or lon_set:
        weather = data.setdefault("weather", {})
        if city_set:
            weather["city"] = city
        if lat_set:
            weather["latitude"] = lat
        if lon_set:
            weather["longitude"] = lon
        target_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"  已更新城市配置: {target_path}")
    else:
        print(f"  保留现有卡片配置: {target_path}")
else:
    data = json.loads(example_path.read_text(encoding="utf-8"))
    weather = data.setdefault("weather", {})
    weather["city"] = city
    weather["latitude"] = lat
    weather["longitude"] = lon
    target_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"  已写入卡片配置: {target_path}")
PY

  ensure_rounded_corners_exclusion "${WIDGET_WM_CLASS}" "${WEBNCM_HANDLE_WM_CLASS}"

  cat > "${WIDGETS_AUTOSTART}" <<EOF
[Desktop Entry]
Type=Application
Name=Mint Catppuccin Desktop Widgets
Comment=Catppuccin Mocha translucent desktop cards and center art clock
Exec=${WIDGETS_BIN} --daemon
Icon=preferences-desktop-display
Terminal=false
StartupNotify=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=5
EOF

  "${WIDGETS_BIN}" --quit >/dev/null 2>&1 || true
  sleep 0.3
  setsid "${WIDGETS_BIN}" --daemon </dev/null >/dev/null 2>&1 &
  echo "  已启动桌面轻玻璃三卡片与居中艺术时钟服务"
}

# ---------------------------------------------------------------------------
# 模块：WebNCM 与隐藏式右边缘侧边栏 (--webncm)
# ---------------------------------------------------------------------------

run_webncm_module() {
  echo ""
  echo "==================== [WebNCM 模块] ===================="
  mkdir -p "${HOME}/.local/bin" "${APP_CONFIG_DIR}" "$(dirname "${WEBNCM_DESKTOP}")" "$(dirname "${WEBNCM_AUTOSTART}")"

  if [[ -f "${SCRIPTS_DIR}/setup-webncm.sh" ]]; then
    if ! bash "${SCRIPTS_DIR}/setup-webncm.sh"; then
      warn_fail "scripts/setup-webncm.sh 执行失败（可稍后单独重试）"
    fi
  else
    echo "  [提示] 未找到 scripts/setup-webncm.sh，跳过 WebNCM 服务部署。"
  fi

  if [[ ! -f "${WEBNCM_SIDEBAR_SRC}" ]]; then
    warn_fail "未找到 ${WEBNCM_SIDEBAR_SRC}，跳过 WebNCM 侧边栏安装"
    return 0
  fi

  cp -f "${WEBNCM_SIDEBAR_SRC}" "${WEBNCM_SIDEBAR_BIN}"
  chmod +x "${WEBNCM_SIDEBAR_BIN}"
  echo "  已安装: ${WEBNCM_SIDEBAR_BIN}"

  if [[ "${FORCE}" -eq 1 || ! -f "${WEBNCM_SIDEBAR_CONF}" ]]; then
    cp -f "${CONFIG_SRC_DIR}/widgets/webncm-sidebar.example.json" "${WEBNCM_SIDEBAR_CONF}"
    echo "  已写入侧边栏配置: ${WEBNCM_SIDEBAR_CONF}"
  else
    echo "  保留现有侧边栏配置: ${WEBNCM_SIDEBAR_CONF}"
  fi

  if [[ -f "${WEBNCM_DESKTOP}" ]]; then
    python3 - "${WEBNCM_DESKTOP}" "${WEBNCM_SIDEBAR_BIN}" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
bin_path = sys.argv[2]
lines = path.read_text(encoding="utf-8").splitlines()
out, replaced_exec, replaced_wm = [], False, False
for line in lines:
    if line.startswith("Exec="):
        out.append(f"Exec={bin_path} --toggle"); replaced_exec = True
    elif line.startswith("StartupWMClass="):
        out.append("StartupWMClass=WebNCM-Sidebar"); replaced_wm = True
    else:
        out.append(line)
if not replaced_exec:
    out.append(f"Exec={bin_path} --toggle")
if not replaced_wm:
    out.append("StartupWMClass=WebNCM-Sidebar")
path.write_text("\n".join(out) + "\n", encoding="utf-8")
PY
  else
    local icon_value="multimedia-audio-player"
    [[ -f "${WEBNCM_DEPLOY_DIR}/frontend/public/icon.png" ]] && icon_value="${WEBNCM_DEPLOY_DIR}/frontend/public/icon.png"
    cat > "${WEBNCM_DESKTOP}" <<EOF
[Desktop Entry]
Type=Application
Name=WebNCM
Comment=Borderless hiding sidebar for WebNCM
Exec=${WEBNCM_SIDEBAR_BIN} --toggle
Icon=${icon_value}
Terminal=false
Categories=AudioVideo;Audio;Player;
StartupWMClass=WebNCM-Sidebar
EOF
  fi
  echo "  已就绪启动器: ${WEBNCM_DESKTOP}"

  # 幂等注册 Super+M 自定义快捷键（不覆盖用户已占用的槽位）
  python3 - "${WEBNCM_SIDEBAR_BIN}" <<'PY'
import ast, subprocess, sys

bin_path = sys.argv[1]
raw = subprocess.check_output(["gsettings", "get", "org.cinnamon.desktop.keybindings", "custom-list"], text=True).strip()
if raw.startswith("@as "):
    raw = raw[4:]
lst = ast.literal_eval(raw)

target_slot = None
for slot in lst:
    try:
        cmd = subprocess.check_output(
            ["dconf", "read", f"/org/cinnamon/desktop/keybindings/custom-keybindings/{slot}/command"],
            text=True, stderr=subprocess.DEVNULL
        ).strip().strip("'")
    except subprocess.CalledProcessError:
        cmd = ""
    if "webncm-sidebar" in cmd:
        target_slot = slot
        break

if target_slot is None:
    idx = 0
    while f"custom{idx}" in lst:
        idx += 1
    target_slot = f"custom{idx}"
    lst.append(target_slot)
    subprocess.check_call([
        "gsettings", "set", "org.cinnamon.desktop.keybindings", "custom-list",
        "[" + ", ".join(repr(x) for x in lst) + "]",
    ])

base = f"/org/cinnamon/desktop/keybindings/custom-keybindings/{target_slot}"
subprocess.check_call(["dconf", "write", f"{base}/name", "'WebNCM 侧边栏'"])
subprocess.check_call(["dconf", "write", f"{base}/command", f"'{bin_path} --toggle'"])
subprocess.check_call(["dconf", "write", f"{base}/binding", "['<Super>m']"])
print(f"  已绑定快捷键 {target_slot}: Super + M -> WebNCM 侧边栏")
PY

  ensure_rounded_corners_exclusion "${WEBNCM_HANDLE_WM_CLASS}"

  cat > "${WEBNCM_AUTOSTART}" <<EOF
[Desktop Entry]
Type=Application
Name=WebNCM Sidebar Handle
Comment=Borderless auto-hiding WebNCM right-edge sidebar controller
Exec=${WEBNCM_SIDEBAR_BIN} --daemon
Icon=multimedia-audio-player
Terminal=false
StartupNotify=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=3
EOF

  "${WEBNCM_SIDEBAR_BIN}" --quit >/dev/null 2>&1 || true
  sleep 0.3
  setsid "${WEBNCM_SIDEBAR_BIN}" --daemon </dev/null >/dev/null 2>&1 &
  echo "  已启动 WebNCM 右边缘呼出条守护进程"
}

# ---------------------------------------------------------------------------
# 主流程执行
# ---------------------------------------------------------------------------

backup_current_state

[[ "${MOD_THEME}" -eq 1 ]]     && run_theme_module
[[ "${MOD_WALLPAPER}" -eq 1 ]] && run_wallpaper_module
[[ "${MOD_WEBNCM}" -eq 1 ]]    && run_webncm_module
[[ "${MOD_DOCK}" -eq 1 ]]      && run_dock_module
[[ "${MOD_WIDGETS}" -eq 1 ]]   && run_widgets_module

echo ""
echo "==================== 安装完成 ===================="
echo "配置目录：${APP_CONFIG_DIR}"
echo "  - 桌面卡片配置：${WIDGETS_CONF}"
echo "  - WebNCM 侧边栏：${WEBNCM_SIDEBAR_CONF}"
echo "  - 首次运行备份：${BACKUP_DIR}"
echo "如需回滚：bash \"${REPO_DIR}/install.sh\" --rollback"
echo "提示：若窗口标题栏或圆角尚未完全生效，请注销重登或按 Ctrl+Alt+Esc 重载 Cinnamon。"
if [[ "${#FAILED_STEPS[@]}" -gt 0 ]]; then
  echo ""
  echo "以下非致命步骤出现警告："
  printf '  - %s\n' "${FAILED_STEPS[@]}"
fi

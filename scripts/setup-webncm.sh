#!/usr/bin/env bash
set -euo pipefail

# WebNCM 一键部署脚本（零 sudo）
# - 同步仓库 apps/web-ncm/ -> ~/.local/share/mint-catppuccin-desktop/web-ncm（保留已有 data/ 运行数据）
# - 自动检测 node/npm（含 fnm/nvm 常见路径），安装依赖并构建 frontend/dist
# - 可选创建 services/furigana-api/.venv（失败或不可用时仅警告并跳过）
# - 写入 ~/.local/bin/webncm-ctl、桌面入口 ~/.local/share/applications/web-ncm.desktop
#   与自启动 ~/.config/autostart/webncm-backend.desktop

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_DIR="$REPO_ROOT/apps/web-ncm"
BASE_SHARE="${XDG_DATA_HOME:-$HOME/.local/share}/mint-catppuccin-desktop"
DEPLOY_DIR="$BASE_SHARE/web-ncm"
RUN_DIR="$BASE_SHARE/run"
START_SCRIPT_DST="$BASE_SHARE/start-webncm.sh"
LOCAL_BIN="$HOME/.local/bin"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
AUTOSTART_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"

if [ ! -d "$SRC_DIR/services/gateway" ] || [ ! -d "$SRC_DIR/frontend" ]; then
  echo "错误: 未在仓库中找到完整的 apps/web-ncm/ 源码 ($SRC_DIR)。" >&2
  exit 1
fi

load_node_env() {
  export PATH="$HOME/.local/share/fnm:$HOME/.local/bin:$PATH"
  if command -v fnm >/dev/null 2>&1; then
    eval "$(fnm env --shell bash 2>/dev/null || true)"
  fi
  local nvm_dir="${NVM_DIR:-$HOME/.nvm}"
  if [ -s "$nvm_dir/nvm.sh" ]; then
    # shellcheck disable=SC1090
    source "$nvm_dir/nvm.sh" --no-use >/dev/null 2>&1 || true
    if ! command -v node >/dev/null 2>&1; then
      nvm use default >/dev/null 2>&1 || nvm use --lts >/dev/null 2>&1 || true
    fi
  fi
}

load_node_env

if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
  echo "错误: 未检测到 node 或 npm。请先安装 Node.js (>= 20，可使用 fnm / nvm 或发行版软件源)。" >&2
  exit 1
fi

NODE_MAJOR="$(node -p "process.versions.node.split('.')[0]")"
if [ "$NODE_MAJOR" -lt 20 ]; then
  echo "错误: 需要 Node.js >= 20（当前版本: $(node -v)）。" >&2
  exit 1
fi

echo "==> [1/5] 同步 WebNCM 源码至 $DEPLOY_DIR（保留已有 data/ 运行数据）..."
mkdir -p "$DEPLOY_DIR" "$RUN_DIR" "$LOCAL_BIN" "$APPS_DIR" "$AUTOSTART_DIR"

if command -v rsync >/dev/null 2>&1; then
  rsync -a --delete \
    --exclude '/data/' \
    --exclude '/frontend/node_modules/' \
    --exclude '/frontend/dist/' \
    --exclude '/services/gateway/node_modules/' \
    --exclude '/services/furigana-api/.venv/' \
    "$SRC_DIR/" "$DEPLOY_DIR/"
else
  # 无 rsync 时采用受控复制，保留 data/ 与已安装依赖目录
  tar -C "$SRC_DIR" \
    --exclude='./data' \
    --exclude='./frontend/node_modules' \
    --exclude='./frontend/dist' \
    --exclude='./services/gateway/node_modules' \
    --exclude='./services/furigana-api/.venv' \
    -cf - . | tar -C "$DEPLOY_DIR" -xf -
fi

mkdir -p "$DEPLOY_DIR/data/backgrounds" "$DEPLOY_DIR/data/plugin-configs"
if [ -f "$SRC_DIR/data/furigana-overrides.example.json" ] && [ ! -f "$DEPLOY_DIR/data/furigana-overrides.example.json" ]; then
  cp -f "$SRC_DIR/data/furigana-overrides.example.json" "$DEPLOY_DIR/data/furigana-overrides.example.json"
fi
if [ ! -f "$DEPLOY_DIR/data/furigana-overrides.json" ] && [ -f "$DEPLOY_DIR/data/furigana-overrides.example.json" ]; then
  cp "$DEPLOY_DIR/data/furigana-overrides.example.json" "$DEPLOY_DIR/data/furigana-overrides.json"
fi

echo "==> [2/5] 安装根目录（如有）与 gateway 依赖..."
if [ -f "$DEPLOY_DIR/package.json" ]; then
  (
    cd "$DEPLOY_DIR"
    if [ -f package-lock.json ]; then
      npm ci --omit=dev
    else
      npm install --omit=dev
    fi
  )
fi
(
  cd "$DEPLOY_DIR/services/gateway"
  if [ -f package-lock.json ]; then
    npm ci --omit=dev
  else
    npm install --omit=dev
  fi
)

echo "==> [3/5] 安装前端依赖并构建 frontend/dist..."
(
  cd "$DEPLOY_DIR/frontend"
  if [ -f package-lock.json ]; then
    npm ci
  else
    npm install
  fi
  npm run build
)

echo "==> [4/5] 配置可选日语振假名服务 (services/furigana-api/.venv)..."
FURI_DIR="$DEPLOY_DIR/services/furigana-api"
if [ -f "$FURI_DIR/requirements.txt" ] && command -v python3 >/dev/null 2>&1; then
  if command -v uv >/dev/null 2>&1; then
    if (cd "$FURI_DIR" && { [ -d .venv ] || uv venv .venv; } && uv pip install --python .venv/bin/python -r requirements.txt); then
      echo "已就绪: furigana-api 虚拟环境（via uv）。"
    else
      echo "警告: 使用 uv 配置 furigana-api 失败，已跳过（不影响核心音乐播放功能）。" >&2
    fi
  elif python3 -c 'import venv' >/dev/null 2>&1; then
    if (cd "$FURI_DIR" && { [ -d .venv ] || python3 -m venv .venv; } && .venv/bin/pip install --upgrade pip && .venv/bin/pip install -r requirements.txt); then
      echo "已就绪: furigana-api 虚拟环境（via python3 -m venv）。"
    else
      echo "警告: 安装 furigana-api Python 依赖失败，已跳过（不影响核心音乐播放功能）。" >&2
    fi
  else
    echo "警告: python3 -m venv 不可用，已跳过可选日语振假名服务（不影响核心音乐播放功能）。" >&2
  fi
else
  echo "警告: 未检测到 python3 或 requirements.txt，已跳过可选日语振假名服务。" >&2
fi

echo "==> [5/5] 写入启停命令、应用菜单与自启动项..."
cp -f "$REPO_ROOT/scripts/start-webncm.sh" "$START_SCRIPT_DST"
chmod +x "$START_SCRIPT_DST"
ln -sfn "$START_SCRIPT_DST" "$LOCAL_BIN/webncm-ctl"

cat > "$APPS_DIR/web-ncm.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=WebNCM
Comment=WebNCM 半透明侧边栏网易云音乐客户端
Exec=$LOCAL_BIN/webncm-sidebar --toggle
Icon=multimedia-audio-player
Terminal=false
Categories=AudioVideo;Audio;Player;
StartupWMClass=WebNCM-Sidebar
EOF

cat > "$AUTOSTART_DIR/webncm-backend.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=WebNCM Backend
Comment=WebNCM 本地网关与可选日语振假名服务
Exec=$LOCAL_BIN/webncm-ctl start
Terminal=false
X-GNOME-Autostart-enabled=true
EOF

chmod 644 "$APPS_DIR/web-ncm.desktop" "$AUTOSTART_DIR/webncm-backend.desktop"

echo ""
echo "WebNCM 部署完成！"
echo "  部署目录: $DEPLOY_DIR"
echo "  启停命令: webncm-ctl {start|stop|restart|status}"
echo "  启动服务: $LOCAL_BIN/webncm-ctl start"
echo "  打开界面: $LOCAL_BIN/webncm-sidebar --toggle  (或 http://127.0.0.1:4321)"

#!/usr/bin/env bash
set -euo pipefail

# WebNCM 后台服务启停管理脚本（网关 127.0.0.1:4321 + 可选日语振假名 127.0.0.1:4322）
# 零 sudo，所有 PID 与日志存放在 ~/.local/share/mint-catppuccin-desktop/run/

BASE_SHARE="${XDG_DATA_HOME:-$HOME/.local/share}/mint-catppuccin-desktop"
APP_DIR="${WEBNCM_APP_DIR:-$BASE_SHARE/web-ncm}"
RUN_DIR="${WEBNCM_RUN_DIR:-$BASE_SHARE/run}"
DATA_DIR="${WEBNCM_DATA_DIR:-$APP_DIR/data}"

GATEWAY_HOST="${GATEWAY_HOST:-127.0.0.1}"
GATEWAY_PORT="${GATEWAY_PORT:-4321}"
NCM_API_HOST="${NCM_API_HOST:-127.0.0.1}"
NCM_API_PORT="${NCM_API_PORT:-30488}"
FURIGANA_HOST="${FURIGANA_HOST:-127.0.0.1}"
FURIGANA_PORT="${FURIGANA_PORT:-4322}"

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

is_running() {
  local pidfile="$1"
  [ -f "$pidfile" ] || return 1
  local pid
  pid="$(cat "$pidfile" 2>/dev/null || true)"
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}

start_services() {
  load_node_env
  mkdir -p "$RUN_DIR" "$DATA_DIR/backgrounds" "$DATA_DIR/plugin-configs"

  if [ ! -f "$APP_DIR/services/gateway/index.mjs" ]; then
    echo "错误: 未找到 WebNCM 部署目录 ($APP_DIR)，请先运行 scripts/setup-webncm.sh。" >&2
    exit 1
  fi

  if ! command -v node >/dev/null 2>&1; then
    echo "错误: 未检测到 node，请先安装 Node.js (>= 20)。" >&2
    exit 1
  fi

  # 1. 可选日语振假名微服务
  local furi_pid="$RUN_DIR/furigana.pid"
  local furi_py="$APP_DIR/services/furigana-api/.venv/bin/python"
  local furi_app="$APP_DIR/services/furigana-api/app.py"
  if is_running "$furi_pid"; then
    echo "furigana-api 已在运行 (PID $(cat "$furi_pid"))"
  elif [ -x "$furi_py" ] && [ -f "$furi_app" ]; then
    (
      cd "$APP_DIR/services/furigana-api"
      env \
        FURIGANA_HOST="$FURIGANA_HOST" \
        FURIGANA_PORT="$FURIGANA_PORT" \
        WEBNCM_DATA_DIR="$DATA_DIR" \
        nohup "$furi_py" "$furi_app" > "$RUN_DIR/furigana.log" 2>&1 < /dev/null &
      echo $! > "$furi_pid"
    )
    echo "已启动 furigana-api (PID $(cat "$furi_pid"), http://$FURIGANA_HOST:$FURIGANA_PORT)"
  else
    rm -f "$furi_pid"
    echo "提示: 未配置 furigana-api 虚拟环境，已跳过（不影响核心音乐播放功能）。"
  fi

  # 2. 核心统一网关（静态前端 + NCM API + 插件）
  local gw_pid="$RUN_DIR/gateway.pid"
  if is_running "$gw_pid"; then
    echo "gateway 已在运行 (PID $(cat "$gw_pid"))"
  else
    if [ ! -d "$APP_DIR/frontend/dist" ]; then
      echo "警告: 未找到 frontend/dist，请确认已运行 setup-webncm.sh 完成前端构建。" >&2
    fi
    (
      cd "$APP_DIR/services/gateway"
      env \
        GATEWAY_HOST="$GATEWAY_HOST" \
        GATEWAY_PORT="$GATEWAY_PORT" \
        NCM_API_HOST="$NCM_API_HOST" \
        NCM_API_PORT="$NCM_API_PORT" \
        FURIGANA_URL="http://$FURIGANA_HOST:$FURIGANA_PORT" \
        WEBNCM_DATA_DIR="$DATA_DIR" \
        nohup node "$APP_DIR/services/gateway/index.mjs" > "$RUN_DIR/gateway.log" 2>&1 < /dev/null &
      echo $! > "$gw_pid"
    )
    echo "已启动 gateway (PID $(cat "$gw_pid"), http://$GATEWAY_HOST:$GATEWAY_PORT)"
  fi
}

stop_one() {
  local name="$1"
  local pidfile="$RUN_DIR/$name.pid"
  if [ ! -f "$pidfile" ]; then
    echo "$name 未运行"
    return 0
  fi
  local pid
  pid="$(cat "$pidfile" 2>/dev/null || true)"
  if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
    rm -f "$pidfile"
    echo "$name 未运行（已清理过期 PID 文件）"
    return 0
  fi

  kill "$pid" 2>/dev/null || true
  local i
  for i in $(seq 1 25); do
    if ! kill -0 "$pid" 2>/dev/null; then
      break
    fi
    sleep 0.2
  done
  if kill -0 "$pid" 2>/dev/null; then
    kill -9 "$pid" 2>/dev/null || true
  fi
  rm -f "$pidfile"
  echo "已停止 $name (PID $pid)"
}

stop_services() {
  mkdir -p "$RUN_DIR"
  stop_one gateway
  stop_one furigana
}

status_services() {
  local gw_ok=0
  if is_running "$RUN_DIR/gateway.pid"; then
    echo "gateway: 运行中 (PID $(cat "$RUN_DIR/gateway.pid"), http://$GATEWAY_HOST:$GATEWAY_PORT)"
    gw_ok=1
  else
    echo "gateway: 已停止"
  fi
  if is_running "$RUN_DIR/furigana.pid"; then
    echo "furigana-api: 运行中 (PID $(cat "$RUN_DIR/furigana.pid"), http://$FURIGANA_HOST:$FURIGANA_PORT)"
  else
    echo "furigana-api: 已停止（可选）"
  fi
  [ "$gw_ok" -eq 1 ]
}

cmd="${1:-start}"
case "$cmd" in
  start)
    start_services
    ;;
  stop)
    stop_services
    ;;
  restart)
    stop_services
    start_services
    ;;
  status)
    status_services
    ;;
  -h|--help)
    echo "用法: $(basename "$0") {start|stop|restart|status}"
    ;;
  *)
    echo "未知操作: $cmd（支持: start | stop | restart | status）" >&2
    exit 1
    ;;
esac

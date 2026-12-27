# WebNCM 集成、部署与使用指南

本仓库嵌入了干净的 **`Web NetEase Cloud Music-Linux`** 源码（`apps/web-ncm/`），并针对 Cinnamon 左侧双岛 + 桌面轻玻璃三卡片工作流做了深度侧边栏集成。

> [!IMPORTANT]
> 本项目仅用于个人学习、技术研究与 Linux 桌面美化，严禁用于商业用途。与网易公司无隶属或官方合作关系，请使用本人合法账号登录并遵守当地法律法规与平台服务条款。

---

## 1. 架构说明

WebNCM 采用轻量的本地三层架构：

```text
┌─────────────────────────────────────────────────────────────────┐
│  webncm-sidebar (GTK3 + X11 守护进程)                            │
│  右边缘 6px 淡紫胶囊 / Super+M / Plank 图标                      │
│  无边框浏览器 App 窗口 (默认 82% 透明, XWithdrawWindow 彻底隐身)   │
└───────────────────────────────┬─────────────────────────────────┘
                                │ 访问 http://127.0.0.1:4321
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  Vue 3 + Pinia 前端 (frontend/dist)                              │
│  - 12 套双色调亚克力预设 + 6 区域独立透明磨砂                      │
│  - 侧边栏 <= 960px 自动进入全屏纯歌词模式                         │
│  - navigator.mediaSession 联动桌面音乐卡真实专辑封面与切歌         │
└───────────────────────────────┬─────────────────────────────────┘
                                │ HTTP / 代理请求
          ┌─────────────────────┴─────────────────────┐
          ▼                                           ▼
┌──────────────────────────────┐     ┌──────────────────────────────┐
│  Node.js Gateway             │     │  Python furigana-api (可选)   │
│  services/gateway/index.mjs  │     │  services/furigana-api/app.py│
│  监听 127.0.0.1:4321         │     │  监听 127.0.0.1:4322         │
│  静态前端托管 + /api/ncm 代理 │     │  FastAPI + fugashi + jaconv  │
│                              │     │  本地 SQLite 缓存 + 日语注音  │
└──────────────────────────────┘     └──────────────────────────────┘
```

- **部署目录**：`~/.local/share/mint-catppuccin-desktop/web-ncm`
- **PID 与日志目录**：`~/.local/share/mint-catppuccin-desktop/run/`
- **侧边栏配置**：`~/.config/mint-catppuccin-desktop/webncm-sidebar.json`
- **侧边栏窗口类**：`StartupWMClass=WebNCM-Sidebar`

---

## 2. 部署与日常启停

### 自动化部署

通过主安装器（推荐）：

```bash
./install.sh --webncm
```

或单独运行部署脚本（零 `sudo`）：

```bash
./scripts/setup-webncm.sh
```

`setup-webncm.sh` 会自动完成：
1. 将仓库 `apps/web-ncm/` 同步复制到 `~/.local/share/mint-catppuccin-desktop/web-ncm`（**保留用户已有 `data/` 运行数据不被覆盖**）。
2. 自动探测 `node` / `npm`（兼容 `PATH`、`fnm`、`nvm` 常见路径），安装 `services/gateway` 与 `frontend` 依赖并构建 `frontend/dist`。
3. 如系统支持 `uv` 或 `python3 -m venv`，可选创建 `services/furigana-api/.venv` 并安装振假名依赖（缺失时友好跳过，不影响核心音乐播放）。
4. 创建 `~/.local/bin/webncm-ctl`、`~/.local/share/applications/web-ncm.desktop` 与 `~/.config/autostart/webncm-backend.desktop`。

### 日常启停命令

```bash
# 使用部署后注册的快捷命令
webncm-ctl start     # 后台启动 Gateway（与可选 furigana-api）
webncm-ctl stop      # 优雅停止所有 WebNCM 后端进程
webncm-ctl restart   # 重启服务
webncm-ctl status    # 查看运行状态与监听端口

# 或直接调用仓库脚本
./scripts/start-webncm.sh start|stop|restart|status
```

### 侧边栏显隐控制

```bash
webncm-sidebar --show      # 展开侧边栏
webncm-sidebar --hide      # 隐藏侧边栏（后台不断音，彻底移出任务栏与 Plank）
webncm-sidebar --toggle    # 切换显隐（等同 Super + M 与 Plank 图标点击）
webncm-sidebar --realign   # 重新对齐尺寸、无边框与透明度
webncm-sidebar --quit      # 退出侧边栏守护进程
```

---

## 3. 扫码登录与 Cookie 本地隔离

### 登录步骤

1. 确认后端已启动（`webncm-ctl status` 显示监听 `127.0.0.1:4321`）。
2. 按 `Super + M` 或点击右边缘淡紫胶囊展开侧边栏。
3. 点击右上角账号按钮 → 选择**扫码登录** → 使用手机网易云音乐 App 扫码确认（也支持手动导入 Cookie）。
4. 登录成功后自动同步个人歌单与「我喜欢的音乐」。

### 隐私与本地隔离说明

- 登录 Cookie **仅保存在本机** `~/.local/share/mint-catppuccin-desktop/web-ncm/data/` 目录下（文件权限收紧为 `0o600`），仅本机 `127.0.0.1:4321` 网关可读。
- 仓库 `.gitignore` 已强制忽略 `apps/web-ncm/data/*`（仅保留 `.gitkeep` 与 `*.example.json`）、`.env`、`*.log`、`node_modules/`、`.venv/` 与 `frontend/dist/`。
- `setup-webncm.sh` 升级覆盖源码时会保留用户已有 `data/` 目录，不会冲掉登录态或自定义背景/词典。

---

## 4. 侧边栏集成亮点

### MPRIS 真实专辑封面联动桌面音乐卡

嵌入版 `apps/web-ncm/frontend/src/stores/player.ts` 已接入 `navigator.mediaSession` 元数据与控制动作：
- 播放歌曲时自动向系统 MPRIS 广播曲名、歌手、专辑与**真实专辑封面 URL**；
- 左侧桌面轻玻璃音乐卡片自动拉取并缓存封面至 `/tmp/mint-catppuccin-widget-art/`（无封面曲目按歌名哈希分配柔和双色渐变底）；
- 直接在桌面音乐卡片点击 `⏮` / `⏯` / `⏭` 即可切歌与暂停，无需展开侧边栏。

### 侧边栏 `<= 960px` 全屏纯歌词排版

嵌入版 `apps/web-ncm/frontend/src/components/LyricStage.vue` 针对窄宽侧边栏（默认 `SIDEBAR_WIDTH=620`）自动切换为**纯歌词全屏模式**：
- 自动隐藏左侧封面与大号歌名区，将整个半透明侧边栏留给居中滚动歌词与精简底部控制图标；
- 搭配默认 `82%` 窗口透明度，实现桌面壁纸之上悬浮滚动歌词的通透效果。

### 日语振假名、翻译、柔焦与时间偏移

在歌词舞台底部控制栏可实时切换：
- **`振`**：开关基于 `fugashi`（MeCab + UniDic-lite）的日语 `<ruby>` 振假名注音（自动剥离送假名，不污染中文翻译行）；
- **`译`**：开关中文翻译显示；
- **`柔焦`**：为非当前行歌词启用渐进柔焦虚化，突出正在演唱的一句；
- **时间偏移**：支持 `-0.5s` / `+0.5s` 微调歌词同步延迟。

---

## 5. 常见问题排查

### ① 打开侧边栏白屏或提示无法连接 `127.0.0.1:4321`

```bash
# 查看后端状态与端口
webncm-ctl status
# 查看后端启动日志
ls -la ~/.local/share/mint-catppuccin-desktop/run/
tail -n 60 ~/.local/share/mint-catppuccin-desktop/run/*.log
# 尝试重启后端
webncm-ctl restart
```

### ② 找不到支持 `--app=` 模式的浏览器

`webncm-sidebar` 会自动探测 `google-chrome-stable`、`google-chrome`、`chromium`、`chromium-browser`、`brave-browser`、`microsoft-edge`。若全部缺失，请安装任意一款 Chromium 系浏览器（如 `chromium` 或 Chrome）后重试。

### ③ 振假名功能未生效（但音乐播放正常）

说明可选的 Python `furigana-api` 虚拟环境未安装或未启动。安装 `python3-venv` 后重新执行 `./scripts/setup-webncm.sh` 并重启服务即可：

```bash
sudo apt install -y python3-venv
./scripts/setup-webncm.sh
webncm-ctl restart
```

### ④ 侧边栏出现重复图标或打开了两个窗口

```bash
# 检查实际窗口数与 WM_CLASS
xwininfo -root -tree | grep -i webncm-sidebar
# 确认 ~/.local/share/applications/web-ncm.desktop 中包含：
# StartupWMClass=WebNCM-Sidebar
# 重启侧边栏守护进程重新对齐
webncm-sidebar --quit && setsid ~/.local/bin/webncm-sidebar --daemon </dev/null >/dev/null 2>&1 &
```

### ⑤ 桌面音乐卡不显示专辑封面或切歌无效

确认浏览器窗口未完全关闭（隐藏请用 `Super + M` / 胶囊点击触发 `XWithdrawWindow`），并检查 MPRIS 是否在线：

```bash
dbus-send --session --dest=org.freedesktop.DBus --type=method_call --print-reply \
  /org/freedesktop/DBus org.freedesktop.DBus.ListNames | grep -i mpris
```

更多关于 WebNCM 上游设计、插件 SDK 与第三方许可的详情，请参考 [apps/web-ncm/README.md](../apps/web-ncm/README.md) 与 [apps/web-ncm/THIRD_PARTY_NOTICES.md](../apps/web-ncm/THIRD_PARTY_NOTICES.md)。

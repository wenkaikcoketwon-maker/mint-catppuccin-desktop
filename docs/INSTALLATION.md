# 安装与回滚指南

本文档说明 `mint-catppuccin-desktop` 的支持环境、系统依赖、`install.sh` 全部参数、首次配置步骤及完整卸载回滚方法。

---

## 1. 支持环境

| 项目 | 要求 |
| :--- | :--- |
| 操作系统 | Linux Mint 22.x（基于 Ubuntu 24.04 LTS） |
| 桌面环境 | Cinnamon 6.x |
| 显示协议 | **X11**（推荐且唯一完整支持） |
| 用户权限 | 普通用户（`install.sh`、`scripts/check-deps.sh`、`scripts/setup-webncm.sh` 均**零 `sudo`**） |
| 浏览器（WebNCM 侧边栏） | 自动探测 Chrome / Chromium / Brave / Edge 任意其一 |
| Node.js（可选，WebNCM 必需） | `20+`（推荐 `22+`） |
| Python（卡片/侧边栏/振假名） | 系统 `python3`（推荐 `3.12+`）+ `python3-gi`、`gir1.2-wnck-3.0` |

> [!WARNING]
> **关于 Wayland 会话**：桌面卡片层级管理、`webncm-sidebar` 的 `XWithdrawWindow` 彻底隐身、窗口 XID 持久化防多开、`xprop` 透明度控制与 `wmctrl` 激活均强依赖 **X11** 协议。在 Wayland 会话下这些特性不可用，请在登录界面选择 **Cinnamon (X11)**。

检查当前会话类型：

```bash
echo "$XDG_SESSION_TYPE"   # 应输出 x11
```

---

## 2. 前置依赖安装

运行仓库自带的零 `sudo` 依赖检查脚本：

```bash
./install.sh --check-deps
# 或直接运行：
./scripts/check-deps.sh
```

一次性安装全部推荐依赖：

```bash
sudo apt update && sudo apt install -y \
  sassc plank git curl unzip \
  python3-gi gir1.2-wnck-3.0 python3-venv \
  x11-utils wmctrl fontconfig xdg-user-dirs
```

### 各依赖用途说明

| 包名 | 用途 | 是否必需 |
| :--- | :--- | :--- |
| `sassc` | 编译 `Colloid-Purple-Dark-Catppuccin` GTK/WM 主题 | `--theme` 必需 |
| `plank` | 底部透明程序坞 | `--dock` 必需 |
| `git` / `curl` / `unzip` | 拉取主题源码、字体压缩包、图标与壁纸 | 必需 |
| `python3-gi` / `gir1.2-wnck-3.0` | GTK3/Cairo/Wnck 运行时，驱动桌面卡片与 WebNCM 侧边栏 | `--widgets` / `--webncm` 必需 |
| `x11-utils`（`xprop` / `xwininfo`） | 侧边栏无边框、透明度与防多开 XID 校验 | `--webncm` 必需 |
| `wmctrl` | 窗口检测、激活与桌面控制 | `--webncm` 必需 |
| `python3-venv` | 为可选日语振假名服务 `furigana-api` 创建独立虚拟环境 | 可选 |
| `fontconfig` / `xdg-user-dirs` | 刷新 `fc-cache` 与兼容中英文 `PICTURES` / `VIDEOS` 目录 | 推荐 |

### WebNCM 额外依赖（Node.js 20+ / 22+）

若未安装 Node.js 或版本低于 20，推荐使用 `fnm`、`nvm` 或 NodeSource 用户级/官方安装 `Node.js 22 LTS`：

```bash
# 示例：使用 fnm 用户级安装（无需 sudo）
curl -fsSL https://fnm.vercel.app/install | bash
source ~/.bashrc   # 或 ~/.zshrc
fnm install 22
node -v && npm -v
```

`scripts/setup-webncm.sh` 会自动探测 `PATH` 及常见 `fnm` / `nvm` 目录中的 `node` 与 `npm`。

### 动态壁纸可选依赖（Flatpak）

若希望启用 Hidamari 动态视频壁纸，确保系统已启用 `flatpak`（Linux Mint 22 默认自带），脚本会以 `--user` 方式安装 `io.github.jeffshee.Hidamari`；若不需要可在安装时加 `--skip-hidamari`。

---

## 3. `install.sh` 参数详解

```text
用法:
  ./install.sh [选项]
```

| 参数 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `--all` | 默认启用 | 运行全部 5 个模块（`theme` + `dock` + `widgets` + `wallpaper` + `webncm`） |
| `--theme` | - | 安装字体、编译 Colloid 主题、配置左侧垂直悬浮双岛栏、`Cinnamenu@json` 与 4 个扩展、`Papirus-Dark` 图标、GTK3/4 修正、GNOME Terminal 及已安装的 CLI/桌面工具配色 |
| `--dock` | - | 安装 `Catppuccin-Mocha` 备选皮肤，按 `--dock-theme` 设置皮肤，自动探测本机已安装应用生成 Plank `.dockitem` 并配置开机自启 |
| `--widgets` | - | 部署 `desktop-widgets.py` 至 `~/.local/bin/desktop-widgets`，写入 `~/.config/mint-catppuccin-desktop/widgets.json`，将 `mint-catppuccin-widget` 加入 `RoundedCorners` 排除列表并启动 |
| `--wallpaper` | - | 兼容中英文 `xdg-user-dir` 下载 Catppuccin 暗色壁纸到 `Wallpapers/catppuccin/`，默认设为 `Clearnight.jpg`，并可选安装/配置 Flatpak 用户级 Hidamari |
| `--webncm` | - | 调用 `scripts/setup-webncm.sh` 部署 WebNCM 到 `~/.local/share/mint-catppuccin-desktop/web-ncm`，部署 `webncm-sidebar.py` 至 `~/.local/bin/webncm-sidebar`，注册 `Super + M` 快捷键与自启 |
| `--city <城市>` | `"北京"` | 指定天气卡片默认城市（支持中文/英文城市名） |
| `--lat <纬度>` | `39.9042` | 显式指定天气纬度（与 `--lon` 配合跳过地理编码） |
| `--lon <经度>` | `116.4074` | 显式指定天气经度 |
| `--dock-theme <皮肤>` | `Transparent` | Plank 皮肤：`Transparent`（默认全透明）或 `Catppuccin-Mocha`（毛玻璃底栏） |
| `--skip-hidamari` | 关闭 | 在 `--all` 或 `--wallpaper` 模式下跳过 Hidamari Flatpak 安装与配置 |
| `--force` | 关闭 | 强制重新下载/编译/覆盖主题资源与配置 |
| `--rollback` | - | 从 `~/.config/mint-catppuccin-desktop/backup/` 恢复首次运行前的备份 |
| `--check-deps` | - | 仅调用 `scripts/check-deps.sh` 检查依赖后退出 |
| `-h`, `--help` | - | 显示帮助信息 |

> 模块参数（`--theme`、`--dock`、`--widgets`、`--wallpaper`、`--webncm`）支持自由多选组合；一旦指定了任意模块参数，脚本仅执行所选模块。

---

## 4. 典型安装场景示例

### 场景 A：完整安装（推荐新手）

```bash
./install.sh --all --city "上海"
```

### 场景 B：只装桌面轻玻璃三卡片与居中艺术时钟

```bash
./install.sh --widgets --city "杭州"
```

### 场景 C：只装主题与悬浮双岛栏（不动现有程序坞与壁纸）

```bash
./install.sh --theme
```

### 场景 D：完整安装但跳过动态壁纸 Hidamari，并使用毛玻璃 Plank 皮肤

```bash
./install.sh --all --skip-hidamari --dock-theme Catppuccin-Mocha
```

### 场景 E：仅更新 WebNCM 侧边栏与前端

```bash
./install.sh --webncm
```

### 场景 F：指定精确城市经纬度

```bash
./install.sh --widgets --city "Chengdu" --lat 30.5728 --lon 104.0668
```

---

## 5. 安装后首次配置步骤

1. **注销并重新登录一次**  
   主题切换时已运行的 GTK 应用可能仍保留旧内存样式；注销重登后所有窗口头栏、圆角与字体会彻底刷新。
2. **扫码登录 WebNCM**  
   按 `Super + M` 或点击右边缘淡紫胶囊展开侧边栏 → 点击右上角账号入口 → 使用手机网易云音乐 App 扫码登录。登录态仅保存于本地 `~/.local/share/mint-catppuccin-desktop/web-ncm/data/`（权限 `0o600`），不会上传或写入仓库。详细说明见 [WEBNCM.md](WEBNCM.md)。
3. **添加动态壁纸视频（如已启用 Hidamari）**  
   将喜欢的暗色循环 `MP4` / `WebM` 视频放入系统视频目录下的 `Wallpapers/` 文件夹：
   - 英文系统：`~/Videos/Wallpapers/`
   - 中文系统：`~/视频/Wallpapers/`
   然后在应用菜单打开 **Hidamari** 选择该视频即可。若启动动态壁纸后卡片被遮挡，执行：
   ```bash
   desktop-widgets --raise-desktop
   ```
4. **确认 `Cinnamenu` 与扩展**  
   如左上角开始菜单或圆角/模糊效果未按预期呈现，按 `Ctrl + Alt + Esc` 重启一次 Cinnamon 外壳，或打开「系统设置 → 扩展」确认 `transparent-panels@germanfr` 保持**停用**状态。

---

## 6. 回滚与完整卸载

### 一键回滚系统设置

首次运行 `install.sh` 时，脚本会自动把原有 `gsettings`、`gtk-3.0/gtk.css`、`gtk-4.0`、Plank `dconf` 与 Shell 配置备份至 `~/.config/mint-catppuccin-desktop/backup/`。随时可执行：

```bash
./install.sh --rollback
```

回滚后建议注销重登一次以完全恢复原桌面外观。

### 彻底停止并清理所有组件文件

`--rollback` 默认保留已下载的字体、图标、主题源码与 WebNCM 数据。如需彻底卸载，可按需执行：

```bash
# 1. 停止后台守护进程与 WebNCM 服务
desktop-widgets --quit 2>/dev/null || true
webncm-sidebar --quit 2>/dev/null || true
webncm-ctl stop 2>/dev/null || true

# 2. 移除用户级脚本、自启与桌面入口
rm -f ~/.local/bin/desktop-widgets ~/.local/bin/webncm-sidebar ~/.local/bin/webncm-ctl
rm -f ~/.local/share/applications/web-ncm.desktop
rm -f ~/.config/autostart/desktop-widgets.desktop \
      ~/.config/autostart/webncm-sidebar.desktop \
      ~/.config/autostart/webncm-backend.desktop \
      ~/.config/autostart/plank.desktop \
      ~/.config/autostart/hidamari.desktop

# 3. 移除配置与部署数据（注意：此操作会删除 WebNCM 本地 Cookie 与个性化坐标）
rm -rf ~/.config/mint-catppuccin-desktop
rm -rf ~/.local/share/mint-catppuccin-desktop

# 4. 可选：移除主题、字体、图标与壁纸
rm -rf ~/.themes/Colloid-Purple-Dark-Catppuccin ~/.themes/Colloid-Mocha-TopFloat
rm -rf ~/.local/share/plank/themes/Catppuccin-Mocha
rm -rf ~/.local/share/fonts/JetBrainsMonoNerd ~/.local/share/fonts/ArtFonts
rm -rf ~/.local/share/icons/Papirus ~/.local/share/icons/Papirus-Dark
rm -rf "$(xdg-user-dir PICTURES)/Wallpapers/catppuccin"

# 5. 可选：卸载用户级 Hidamari
flatpak uninstall --user -y io.github.jeffshee.Hidamari 2>/dev/null || true
```

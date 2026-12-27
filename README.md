# Mint Catppuccin Desktop

[![License: MIT](https://img.shields.io/badge/License-MIT-b4befe.svg)](./LICENSE)
[![Linux Mint](https://img.shields.io/badge/Linux%20Mint-22.x%20%7C%20Cinnamon%206.x-a6e3a1.svg)](https://linuxmint.com/)
[![Display Server](https://img.shields.io/badge/Session-X11-89b4fa.svg)](https://www.x.org/)
[![Palette](https://img.shields.io/badge/Palette-Catppuccin%20Mocha%20Lavender-cba6f7.svg)](https://catppuccin.com/palette)

一套专为 **Linux Mint 22.x / Cinnamon 6.x (X11)** 打造的 **Catppuccin Mocha (Lavender)** 全栈桌面美化与效率组件仓库。零 `sudo` 用户级部署，模块化按需安装，自动备份，支持一键回滚。

![桌面效果预览](docs/assets/preview.jpg)

> 预览图为纯桌面视图（已对天气卡片中的城市名称做模糊处理，不含个人聊天、浏览器或账号信息）。

---

## 核心特性

- **左侧垂直悬浮双岛栏（`Colloid-Mocha-TopFloat`）**  
  透明底栏搭配上/下圆角胶囊岛：上岛精简为网格化 `Cinnamenu@json` 开始菜单，下岛承载系统托盘、网络/音量/电源与胶囊化显示桌面按钮，移除冗杂时钟，视觉更舒展。
- **底部透明 Plank 程序坞**  
  默认 `Transparent` 全透明风格（内置 `Catppuccin-Mocha` 备选皮肤），支持自动探测本机已安装应用生成固定图标、`intelligent` 智能避让与悬停缩放。
- **轻玻璃三卡片套件（`desktop-widgets`）**  
  - **时间与天气卡**：实时时钟、当前温度与体感/湿度/风速、未来 3 天预报；支持配置城市名后**自动地理编码**解析经纬度。
  - **系统监控卡**：自动识别 CPU 型号、GPU（优先 `nvidia-smi`，兼容 `amdgpu`/`i915`/`xe` sysfs 探测，无独立显卡自动优雅降级）、内存/ZRAM 与电池状态（台式机自动显示交流供电）。
  - **MPRIS 音乐控制卡**：联动播放器与 WebNCM 真实专辑封面，支持播放/暂停/切歌及点击呼出侧边栏。
- **壁纸居中全透明 `Cinzel` 艺术时钟**  
  采用 `Cinzel` + `Noto Serif CJK SC` 衬线字体，全透明背景且鼠标完全穿透，不遮挡操作。
- **Hidamari 动态壁纸支持**  
  默认拉取 Catppuccin 暗色静态壁纸，并可选通过 Flatpak 用户级安装配置 `Hidamari` 视频壁纸（静音、窗口最大化或全屏时自动暂停）。
- **WebNCM 半透明无边框隐藏式侧边栏（`webncm-sidebar`）**  
  右边缘 6px 淡紫呼出胶囊，支持悬停展开 / `Super + M` / Plank 图标三种呼出方式；隐藏时通过 `XWithdrawWindow` 彻底移出任务栏与程序坞而不断音；内置**侧边栏 `<= 960px` 全屏纯歌词模式**与本地**日语振假名（`<ruby>` Furigana）**标注。
- **统一终端与桌面工具配色**  
  对已安装的 `GNOME Terminal`、`Starship`、`bat`、`btop`、`fzf`、`eza`、`MangoHud`、`Flameshot`、`CopyQ` 自动写入 Catppuccin Mocha 配色（未安装则自动跳过，绝不报错）。

---

## 目录结构

```text
mint-catppuccin-desktop/
├── install.sh                    # 模块化主安装器（零 sudo，支持 --rollback）
├── LICENSE                       # MIT 许可证
├── README.md                     # 项目总览
├── config/
│   ├── cinnamon/                 # 悬浮双岛 CSS 与 GTK3 头栏微调 CSS
│   ├── plank/                    # Plank Catppuccin-Mocha 备选皮肤
│   ├── widgets/                  # 桌面卡片与侧边栏配置模板
│   └── cli/                      # Starship / Shell / btop / MangoHud / Flameshot / CopyQ
├── widgets/
│   ├── desktop-widgets.py        # 轻玻璃三卡片 + 居中艺术时钟守护进程
│   └── webncm-sidebar.py         # 右边缘胶囊 + WebNCM 半透明侧边栏守护进程
├── scripts/
│   ├── check-deps.sh             # 系统依赖检测（零 sudo）
│   ├── setup-webncm.sh           # 部署嵌入式 WebNCM 应用与快捷方式
│   └── start-webncm.sh           # WebNCM 后端 start/stop/restart/status 管理
├── apps/
│   └── web-ncm/                  # 干净嵌入的 WebNCM 源码（Vue 3 + Gateway + 可选振假名）
└── docs/
    ├── assets/preview.jpg        # 桌面与 WebNCM 侧边栏完整效果预览图
    ├── INSTALLATION.md           # 环境要求、完整安装参数、首配与卸载回滚
    ├── CUSTOMIZATION.md          # 各组件深度自定义、调试与已知问题根治
    ├── PLUGINS.md                # 插件、扩展、主题、字体与上游开源清单
    └── WEBNCM.md                 # WebNCM 架构、部署、登录与纯歌词/振假名说明
```

---

## 3 步极速安装

> 前提：Linux Mint 22.x / Cinnamon 6.x **X11 会话**（建议先在系统设置确认非 Wayland）。

```bash
# 1. 克隆仓库并检查依赖（零 sudo，会打印缺失包的一行 apt 命令）
git clone https://github.com/wenkaikcoketwon-maker/mint-catppuccin-desktop.git
cd mint-catppuccin-desktop
./install.sh --check-deps

# 2. 一次性安装所需系统依赖（请根据第 1 步提示增减）
sudo apt update && sudo apt install -y \
  sassc plank git curl unzip python3-gi gir1.2-wnck-3.0 x11-utils wmctrl python3-venv

# 3. 执行用户级安装（脚本自身不调用 sudo，首次运行自动备份原有配置）
./install.sh --all --city "北京"
```

安装完成后**注销并重新登录一次**，即可让所有 GTK 应用、窗口边框与面板字体完全生效。

---

## 模块化参数速查

| 参数 | 作用 |
| :--- | :--- |
| `--all` | 安装/更新全部模块（默认） |
| `--theme` | 仅安装 GTK/WM/Cinnamon 悬浮双岛、扩展、图标、字体与终端/CLI 配色 |
| `--dock` | 仅安装 Plank 皮肤、自动探测固定应用并启动程序坞 |
| `--widgets` | 仅部署轻玻璃三卡片与居中艺术时钟 |
| `--wallpaper` | 仅下载 Catppuccin 暗色壁纸并可选配置 Hidamari |
| `--webncm` | 仅部署嵌入式 WebNCM 应用、`webncm-sidebar` 侧边栏与 `Super+M` 快捷键 |
| `--city <城市>` | 指定天气城市（默认 `北京`），未显式传经纬度时支持自动地理编码 |
| `--dock-theme <名称>` | 选择 Plank 皮肤：`Transparent`（默认）或 `Catppuccin-Mocha` |
| `--rollback` | 从 `~/.config/mint-catppuccin-desktop/backup/` 恢复首次运行前的备份 |
| `--check-deps` | 仅检查系统依赖与运行时环境，不修改任何配置 |

更多参数（`--lat`、`--lon`、`--force`、`--skip-hidamari`、`-h/--help`）详见 [docs/INSTALLATION.md](docs/INSTALLATION.md)。

---

## 快捷键速查

| 快捷键 / 操作 | 功能 |
| :--- | :--- |
| `Super + M` | 展开 / 隐藏 WebNCM 半透明侧边栏（后台不断音） |
| 右边缘淡紫胶囊（悬停 / 左键） | 展开 / 切换 WebNCM 侧边栏 |
| 右边缘淡紫胶囊（右键） | 切换透明度（`72%` / `82%` / `90%` / `100%`）、钉住、重对齐或退出 |
| `Alt + 左键拖动` 桌面卡片 | 自由调整卡片位置并自动保存 |
| 右键桌面卡片 | 切换透明度（`45%` / `55%` / `72%`）、刷新天气、复位布局或退出 |
| `Ctrl + 右键` Plank 空白处 | 打开 Plank 程序坞首选项 |
| `Ctrl + Alt + Esc` | 重启 Cinnamon 外壳（面板/扩展/主题异常时急救） |

---

## 文档导航

- [INSTALLATION.md](docs/INSTALLATION.md) — 支持环境、依赖安装、全量参数示例、首配指引与完整卸载回滚
- [CUSTOMIZATION.md](docs/CUSTOMIZATION.md) — 卡片/时钟、双岛栏、Plank、WebNCM 胶囊、已知标题栏 Bug 根治与 CLI 配色定制
- [PLUGINS.md](docs/PLUGINS.md) — 全部 Cinnamon 扩展、面板小程序、独立组件、主题/字体/工具上游链接与许可证
- [WEBNCM.md](docs/WEBNCM.md) — WebNCM 三层架构、部署启停、扫码登录、Cookie 隔离、`<= 960px` 纯歌词模式与排错

---

## 开源致谢与协议

本项目基于 [Catppuccin](https://github.com/catppuccin/catppuccin)、[Colloid-gtk-theme](https://github.com/vinceliuice/Colloid-gtk-theme)、[Papirus](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme)、[Cinnamon Spices](https://cinnamon-spices.linuxmint.com/)、[Hidamari](https://github.com/jeffshee/hidamari)、[Plank](https://launchpad.net/plank)、[Starship](https://starship.rs/) 及 `Web NetEase Cloud Music-Linux` 生态构建，完整致谢与第三方许可证见 [docs/PLUGINS.md](docs/PLUGINS.md) 与 [apps/web-ncm/THIRD_PARTY_NOTICES.md](apps/web-ncm/THIRD_PARTY_NOTICES.md)。

仓库自有脚本与配置以 [MIT License](LICENSE) 发布。使用 WebNCM 时请遵守当地法律法规与平台服务条款，仅用于个人学习与技术研究。

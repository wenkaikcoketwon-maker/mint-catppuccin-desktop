# 插件、扩展、主题与开源资源清单

本文档分类列出 `mint-catppuccin-desktop` 使用的全部 Cinnamon 扩展、面板小程序、独立组件、主题/图标/光标/字体、终端与桌面工具，以及对应的上游开源链接与许可证。

---

## 1. Cinnamon 扩展

路径：`~/.local/share/cinnamon/extensions/`（配置：`~/.config/cinnamon/spices/`）

| 扩展 ID | 默认状态 | 作用 | 上游来源 / 许可 |
| :--- | :--- | :--- | :--- |
| `BlurCinnamon@klangman` | **已启用** | 弹窗、总览与窗口切换器毛玻璃模糊（建议关闭面板模糊，避免透明双岛间隙泛雾） | [Cinnamon Spices](https://cinnamon-spices.linuxmint.com/extensions/view/102) / GPL-3.0 |
| `RoundedCorners@klangman` | **已启用** | 窗口 `12px` 圆角、淡紫细边框与阴影（自动排除 `mint-catppuccin-widget` 与 `webncm-edge-handle`） | [Cinnamon Spices](https://cinnamon-spices.linuxmint.com/extensions/view/109) / GPL-3.0 |
| `cinnamon-maximus@fmete` | **已启用** | 窗口最大化时自动隐藏原生标题栏，增加纵向可视空间 | [Cinnamon Spices](https://cinnamon-spices.linuxmint.com/extensions/view/29) / GPL-3.0 |
| `compiz-windows-effect@hermes83.github.com` | **已启用** | 窗口拖动物理阻尼 / 果冻动效 | [Cinnamon Spices](https://cinnamon-spices.linuxmint.com/extensions/view/81) / GPL-3.0 |
| `transparent-panels@germanfr` | **停用（冲突）** | 若用户此前已安装，与悬浮双岛自定义 CSS 冲突，`install.sh` 会自动停用 | [Cinnamon Spices](https://cinnamon-spices.linuxmint.com/extensions/view/42) / GPL-3.0 |

---

## 2. Cinnamon 面板小程序（左侧垂直悬浮双岛栏）

| 所属区域 | 小程序 ID | 作用 | 来源 |
| :--- | :--- | :--- | :--- |
| 上岛（`panel1:left`） | `Cinnamenu@json` | 网格化极简图标开始菜单（无冗余文字，适配 Mocha 圆角与淡紫高亮） | [Cinnamon Spices](https://cinnamon-spices.linuxmint.com/applets/view/322) / GPL-2.0+ |
| 下岛（`panel1:right`） | `systray@cinnamon.org` | 传统系统托盘图标 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `xapp-status@cinnamon.org` | XApp 状态图标 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `notifications@cinnamon.org` | 系统通知中心 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `printers@cinnamon.org` | 打印机状态 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `removable-drives@cinnamon.org` | 可移动设备管理 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `keyboard@cinnamon.org` | 键盘布局 / 输入法指示器 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `favorites@cinnamon.org` | 快速收藏 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `network@cinnamon.org` | 网络连接状态 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `sound@cinnamon.org` | 音量与媒体控制 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `power@cinnamon.org` | 电源与电池状态 | Cinnamon 内置 |
| 下岛（`panel1:right`） | `cornerbar@cinnamon.org` | 胶囊化显示桌面按钮 | Cinnamon 内置 |

> 注：方案已移除面板上的 `calendar@cinnamon.org` 时钟小程序，由壁纸居中全透明 `Cinzel` 艺术时钟与左上角时间天气卡片接管时间展示。

---

## 3. 独立桌面组件

| 组件 | 形态 / 安装位置 | 作用 | 上游 / 许可 |
| :--- | :--- | :--- | :--- |
| **Plank** | 系统包 + `dconf /net/launchpad/plank/` | 底部透明程序坞（默认 `Transparent`，备选 `Catppuccin-Mocha`） | [launchpad.net/plank](https://launchpad.net/plank) / GPL-3.0 |
| **Hidamari** | Flatpak `--user`（`io.github.jeffshee.Hidamari`） | 动态视频壁纸引擎（静音、最大化/全屏自动暂停，可选安装） | [jeffshee/hidamari](https://github.com/jeffshee/hidamari) / GPL-3.0 |
| **`desktop-widgets`** | 仓库自研（`~/.local/bin/desktop-widgets`） | 左侧轻玻璃三卡片（时间天气 / 自动探测监控 / MPRIS 音乐）+ 居中全透明 `Cinzel` 艺术时钟 | 本仓库 / MIT |
| **`webncm-sidebar`** | 仓库自研（`~/.local/bin/webncm-sidebar`） | 右边缘淡紫呼出胶囊 + WebNCM 半透明无边框侧边栏（含 XID 持久化防多开） | 本仓库 / MIT |
| **WebNCM (`apps/web-ncm`)** | 嵌入源码部署至 `~/.local/share/mint-catppuccin-desktop/web-ncm` | 暗色磨砂网易云音乐 Web 客户端（Vue 3 + Gateway + 可选日语振假名） | 详表见 [apps/web-ncm/THIRD_PARTY_NOTICES.md](../apps/web-ncm/THIRD_PARTY_NOTICES.md) |

---

## 4. 主题、图标、光标与字体

| 类别 | 组件 | 上游仓库 | 许可证 |
| :--- | :--- | :--- | :--- |
| GTK / WM / GTK4 主题 | `Colloid-Purple-Dark-Catppuccin`（`sassc` 编译：`--tweaks catppuccin rimless normal`） | [vinceliuice/Colloid-gtk-theme](https://github.com/vinceliuice/Colloid-gtk-theme) | GPL-3.0 |
| Cinnamon 面板主题 | `Colloid-Mocha-TopFloat`（基于 Colloid 注入 `mint-catppuccin-float-panel` CSS 托管块） | 本仓库 + Colloid 上游 | GPL-3.0 / MIT |
| 图标主题 | `Papirus-Dark` | [PapirusDevelopmentTeam/papirus-icon-theme](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme) | GPL-3.0 |
| 文件夹配色 | `cat-mocha-lavender` | [catppuccin/papirus-folders](https://github.com/catppuccin/papirus-folders) | MIT |
| 光标主题（可选参考） | `Bibata-Modern-Classic` | [ful1e5/Bibata_Cursor](https://github.com/ful1e5/Bibata_Cursor) | GPL-3.0 |
| 等宽 / 图标字体 | `JetBrainsMono Nerd Font` | [ryanoasis/nerd-fonts](https://github.com/ryanoasis/nerd-fonts) | SIL OFL 1.1 / MIT |
| 居中艺术时钟英文衬线体 | `Cinzel` | [google/fonts (Cinzel)](https://github.com/google/fonts/tree/main/ofl/cinzel) | SIL OFL 1.1 |
| 界面 / 衬线中文字体 | `Noto Sans CJK SC` / `Noto Serif CJK SC` | [notofonts/noto-cjk](https://github.com/notofonts/noto-cjk) | SIL OFL 1.1 |
| 静态暗色壁纸 | `catppuccin-wallpapers`（默认 `Clearnight.jpg`） | [zhichaoh/catppuccin-wallpapers](https://github.com/zhichaoh/catppuccin-wallpapers) | 见仓库说明 |

---

## 5. CLI 与桌面效率工具配色适配

> 以下工具均为**已安装才应用配色，未安装自动跳过**。

| 工具 | 配色来源 | 上游仓库 | 许可证 |
| :--- | :--- | :--- | :--- |
| **Starship** | `catppuccin_mocha` 双行提示符 | [starship/starship](https://github.com/starship/starship) / [catppuccin/starship](https://github.com/catppuccin/starship) | ISC / MIT |
| **GNOME Terminal** | `Catppuccin Mocha` 配置文件（CSD `headerbar=true`） | [catppuccin/gnome-terminal](https://github.com/catppuccin/gnome-terminal) | MIT |
| **`bat`** | `Catppuccin Mocha.tmTheme` | [catppuccin/bat](https://github.com/catppuccin/bat) | MIT |
| **`btop`** | `catppuccin_mocha.theme`（透明背景） | [catppuccin/btop](https://github.com/catppuccin/btop) | MIT |
| **`fzf`** | `FZF_DEFAULT_OPTS` Mocha 色值 | [catppuccin/fzf](https://github.com/catppuccin/fzf) | MIT |
| **`eza`** | `EZA_COLORS` 环境变量 | [eza-community/eza](https://github.com/eza-community/eza) | MIT |
| **MangoHud** | Mocha 色值托管块 | [catppuccin/mangohud](https://github.com/catppuccin/mangohud) | MIT |
| **Flameshot** | Mocha Lavender UI 色值 | [flameshot-org/flameshot](https://github.com/flameshot-org/flameshot) | GPL-3.0 |
| **CopyQ** | 仅 `[Theme]` 段 Mocha 配色 | [hluk/CopyQ](https://github.com/hluk/CopyQ) | GPL-3.0 |

---

## 6. 更多开源美化参考

- **Catppuccin 官方**：[catppuccin.com/ports](https://catppuccin.com/ports) · [catppuccin.com/palette](https://catppuccin.com/palette)
- **壁纸合集**：[orangci/walls-catppuccin-mocha](https://github.com/orangci/walls-catppuccin-mocha)
- **Cinnamon 社区**：[cinnamon-spices.linuxmint.com](https://cinnamon-spices.linuxmint.com) · [cinnamon-look.org](https://www.cinnamon-look.org)
- **Starship 预设库**：[starship.rs/presets](https://starship.rs/presets/)

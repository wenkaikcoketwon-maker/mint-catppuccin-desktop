# 深度自定义与调试指南

本文档覆盖桌面卡片与居中艺术时钟、左侧垂直悬浮双岛栏、底部 Plank 程序坞、WebNCM 右边缘呼出胶囊与侧边栏、标题栏透明/黑条问题根治，以及壁纸与终端/CLI 配色定制。

---

## 1. 桌面轻玻璃三卡片与居中艺术时钟（`desktop-widgets`）

### 配置文件

路径：`~/.config/mint-catppuccin-desktop/widgets.json`（模板见 [config/widgets/desktop-widgets.example.json](../config/widgets/desktop-widgets.example.json)）：

```json
{
  "glass_alpha": 0.55,
  "weather": {
    "city": "北京",
    "latitude": 39.9042,
    "longitude": 116.4074,
    "refresh_minutes": 15
  },
  "positions": {
    "weather": [68, 62],
    "monitor": [68, 260],
    "music": [68, 512]
  },
  "center_clock": {
    "enabled": true,
    "y": 96,
    "time_font": "Cinzel",
    "date_font": "Noto Serif CJK SC"
  }
}
```

### 自动城市地理编码

只需将 `weather.city` 改为任意城市名（如 `"成都"`、`"Tokyo"`），同时将 `latitude` 与 `longitude` 设为 `null`（或删除这两行），执行 `desktop-widgets --reload` 后守护进程会调用 **Open-Meteo Geocoding API** 自动解析经纬度并回写缓存到配置中，无需手工查坐标。

### 硬件与分辨率自适应

- **CPU**：自动读取 `/proc/cpuinfo` 并精简核心型号展示，失败时回退为 `CPU`。
- **GPU**：优先通过 `nvidia-smi` 获取型号、占用、温度、显存与功耗；无 NVIDIA 时自动扫描 `/sys/class/drm/card*/device/gpu_busy_percent` 与 `amdgpu` / `i915` / `xe` 的 `hwmon` 温度；均不可用时优雅显示 `GPU · N/A`。
- **电池**：自动扫描 `/sys/class/power_supply/BAT*`（兼容 `BAT0`、`BAT1` 等）；台式机无电池时显示 `交流供电 · 桌面端`。
- **默认布局**：按主显示器分辨率自动定位（`1920×1080` 下保持左侧 `x=68`、`weather: [68, 62]`、`monitor: [68, 260]`、`music: [68, 512]`、`center_clock.y: 96`）。

### 交互操作

- **`Alt + 左键拖动`**：移动任意左侧卡片，松手自动保存坐标。
- **右键任意卡片**：切换毛玻璃透明度（`45%` / `55%` / `72%`）、**刷新天气**、复位默认左侧布局、退出服务。
- **居中艺术时钟**：全透明且鼠标完全穿透（不可点击/拖动）；如不想显示，将 `center_clock.enabled` 设为 `false` 后重载即可。
- **音乐卡联动**：点击封面或播放/切歌按钮可控制 MPRIS 播放器，并在播放时自动显示真实专辑封面；点击按钮可联动呼出 WebNCM 侧边栏。

### 常用 CLI 与排错

```bash
desktop-widgets --reload         # 修改 widgets.json 后即时重载
desktop-widgets --reset-layout   # 恢复默认左侧竖排坐标
desktop-widgets --raise-desktop  # Hidamari 动态壁纸遮挡卡片时重新置顶到桌面层
desktop-widgets --quit           # 停止守护进程

# 前台运行查看实时报错日志
desktop-widgets --quit && python3 ~/.local/bin/desktop-widgets --daemon

# 检查 MPRIS 播放器注册情况
dbus-send --session --dest=org.freedesktop.DBus --type=method_call --print-reply \
  /org/freedesktop/DBus org.freedesktop.DBus.ListNames | grep -i mpris

# 检查桌面卡片 X11 窗口
xwininfo -root -tree | grep -i mint-catppuccin-widget
```

---

## 2. 左侧垂直悬浮双岛任务栏

### 面板位置与宽度

```bash
# 确认面板位于左侧并设置宽度为 40px
gsettings set org.cinnamon panels-enabled "['1:0:left']"
gsettings set org.cinnamon panels-height "['1:40']"
```

### CSS 托管块调试

悬浮双岛样式位于 `~/.themes/Colloid-Mocha-TopFloat/cinnamon/cinnamon.css` 末尾的托管块：

```css
/* >>> mint-catppuccin-float-panel >>> */
...
/* <<< mint-catppuccin-float-panel <<< */
```

（仓库源文件位于 [config/cinnamon/float-panel.css](../config/cinnamon/float-panel.css)。）

可调整的核心选择器：
- `.panel-left`：外层底栏（保持 `background-color: transparent;` 实现悬浮间隙）
- `.panel-left #panelLeft` / `.panel-left #panelRight`：上/下两个圆角胶囊岛的 `background-color`、`border-radius`、`border`、`padding`、`margin`
- `.panel-left .applet-box`：图标悬停与激活态高亮
- `.panel-left .applet-cornerbar`：底部胶囊化显示桌面按钮

修改后执行以下命令重载 Cinnamon 主题：

```bash
gsettings set org.cinnamon.theme name 'Mint-Y-Dark-Aqua' && sleep 1 && \
gsettings set org.cinnamon.theme name 'Colloid-Mocha-TopFloat'
```

> [!TIP]
> 若计划长期保留 CSS 修改，请同步更新仓库中的 `config/cinnamon/float-panel.css`，避免下次执行 `./install.sh --theme` 时被覆盖。

### `Cinnamenu@json` 与扩展微调

- **开始菜单**：右键左上角网格图标 → **配置**，可切换网格/列表布局、分类图标、搜索源及自定义图标。
- **Cinnamon 扩展**：打开「系统设置 → 扩展」，点击各扩展右侧齿轮：
  - `BlurCinnamon@klangman`：开启弹窗/总览/切换器毛玻璃，**建议保持面板模糊关闭**，避免透明双岛间隙泛雾。
  - `RoundedCorners@klangman`：推荐 `corner-radius=12`、淡紫细边框，并确保排除列表包含 `mint-catppuccin-widget` 与 `webncm-edge-handle`。
  - `cinnamon-maximus@fmete`：最大化隐藏原生标题栏，可按应用添加例外。
  - `compiz-windows-effect@hermes83.github.com`：调整拖动窗口时的物理阻尼/果冻动效强度。
  - `transparent-panels@germanfr`：与本方案悬浮双岛 CSS 冲突，**请保持停用**。

### 急救与排错

- 面板或扩展异常：**`Ctrl + Alt + Esc`** 重启 Cinnamon 外壳。
- 查看扩展/CSS 错误日志：`tail -n 50 ~/.xsession-errors`。

---

## 3. 底部 Plank 程序坞

### 图形界面调整

在 Plank 空白处按 **`Ctrl + 右键` → 首选项**，可调整主题、图标大小（推荐 `44`）、悬停缩放（推荐 `135%`）、隐藏模式（推荐 `intelligent`）与偏移量。

### `dconf` 命令行调试

```bash
# 导出当前 Plank 全部设置
dconf dump /net/launchpad/plank/

# 切换为默认全透明皮肤
dconf write /net/launchpad/plank/docks/dock1/theme "'Transparent'"

# 切换为仓库内置的毛玻璃 Catppuccin-Mocha 备选皮肤
dconf write /net/launchpad/plank/docks/dock1/theme "'Catppuccin-Mocha'"

# 调整水平偏移（像素，居中设为 0）
dconf write /net/launchpad/plank/docks/dock1/offset 0
```

备选皮肤文件位于 `~/.local/share/plank/themes/Catppuccin-Mocha/dock.theme`（仓库源：[config/plank/Catppuccin-Mocha.dock.theme](../config/plank/Catppuccin-Mocha.dock.theme)）。

### `.dockitem` 与 `StartupWMClass` 防重复图标

- 固定应用启动器位于 `~/.config/plank/dock1/launchers/*.dockitem`。
- 如果某个应用启动后在 Plank 上出现第二个重复图标，通常是 `.desktop` 中的 `StartupWMClass` 与实际窗口的 `WM_CLASS` 不一致。排查方法：

```bash
# 运行后点击该应用窗口
xprop WM_CLASS
```

将对应的 `.desktop` 文件（如 `~/.local/share/applications/web-ncm.desktop`）中的 `StartupWMClass=` 改成一致值即可（WebNCM 已固定为 `StartupWMClass=WebNCM-Sidebar`）。

### 重启 Plank

```bash
pkill plank; setsid plank </dev/null >/dev/null 2>&1 &
```

---

## 4. WebNCM 右边缘呼出胶囊与侧边栏（`webncm-sidebar`）

### 配置文件

路径：`~/.config/mint-catppuccin-desktop/webncm-sidebar.json`：

```json
{
  "opacity": 0.82,
  "pinned": false
}
```

- 在右边缘淡紫胶囊上**右键**可直接切换透明度（`72%` / `82%` / `90%` / `100%`）或「钉住侧边栏」，结果会自动回写到该文件。

### 尺寸、边距与行为常量

如需修改侧边栏宽度、边距或呼出延迟，编辑仓库 `widgets/webncm-sidebar.py` 顶部常量：

| 常量 | 作用 | 默认参考值 |
| :--- | :--- | :--- |
| `SIDEBAR_WIDTH` | 侧边栏展开宽度（px，建议保持 `<= 960` 以触发全屏纯歌词模式） | `620` |
| `TOP_MARGIN` | 距屏幕顶部边距（px） | `14` |
| `BOTTOM_MARGIN` | 距屏幕底部边距（px） | `14` |
| `RIGHT_MARGIN` | 距屏幕右边缘边距（px） | `12` |
| `HANDLE_WIDTH` | 右边缘淡紫呼出胶囊宽度（px） | `6` |
| `HANDLE_HEIGHT` | 右边缘淡紫呼出胶囊高度（px） | `88` |
| `HOVER_DELAY_MS` | 悬停多久后自动展开（ms） | `160` |
| `AUTO_HIDE_ON_BLUR` | 失焦时是否自动隐藏（未钉住状态下） | `True` |

修改后重新部署并重启守护进程：

```bash
cp -f widgets/webncm-sidebar.py ~/.local/bin/webncm-sidebar && chmod +x ~/.local/bin/webncm-sidebar
webncm-sidebar --quit && setsid ~/.local/bin/webncm-sidebar --daemon </dev/null >/dev/null 2>&1 &
```

### XID 持久化防多开机制与排错

隐藏侧边栏时，脚本通过 `libX11` 的 `XWithdrawWindow` 将窗口彻底移出窗口列表与 Plank（后台音乐不断），同时将窗口 XID 记录在 **`$XDG_RUNTIME_DIR/webncm-sidebar.xid`**。这样即使重启 `webncm-sidebar` 守护进程，也能重新认领并唤回同一个窗口，避免重复打开第二个浏览器窗口。

常用排查命令：

```bash
webncm-sidebar --show            # 展开侧边栏
webncm-sidebar --hide            # 隐藏侧边栏（不断音、不占 Plank）
webncm-sidebar --toggle          # 切换显隐
webncm-sidebar --realign         # 重新对齐窗口尺寸、无边框与透明度

# 确认当前仅存在 1 个 WebNCM 应用窗口
xwininfo -root -tree | grep -i webncm-sidebar

# 检查窗口透明度与无边框属性（将 <WID> 替换为上一条输出的 0x... 窗口 ID）
xprop -id <WID> _NET_WM_WINDOW_OPACITY _MOTIF_WM_HINTS
```

若出现异常残留 XID 导致无法唤起，可先确认无遗留窗口后再清理 `$XDG_RUNTIME_DIR/webncm-sidebar.xid` 并重启守护进程。

---

## 5. 已知问题根治：窗口上边栏透明 / 偏移 / 失焦黑条

### 现象与根因

- **现象**：部分窗口顶部标题栏出现完全透明透出壁纸（常见于 Depth-32 RGBA 应用如 Chrome/终端），或出现标题栏偏移、失焦变黑条（常见于 Depth-24 应用如 xed）。
- **根因**：
  1. 若 `~/.config/gtk-3.0/gtk.css` 中写入了破坏帧边距的 `decoration` CSS 覆盖，即使后续删除，**已运行的 Cinnamon/Muffin 进程仍会在内存中沿用旧 CSS** 绘制所有 SSD 系统标题栏；
  2. 主题默认的 `.titlebar` 过渡动画（如 `75ms`）在焦点切换瞬间可能截断帧；
  3. 经 A/B 隔离验证，`RoundedCorners@klangman` 等 4 个扩展本身并非元凶。

### 根治方案（`install.sh` 已自动执行）

1. **移除 `decoration` 覆盖并禁用标题栏过渡动画**：确保 `~/.config/gtk-3.0/gtk.css`（源模板 [config/cinnamon/gtk3-headerbar.css](../config/cinnamon/gtk3-headerbar.css)）**不含** `decoration` 覆盖，并包含：
   ```css
   headerbar,
   .titlebar:not(headerbar) {
     background-color: #181825;
     background-image: none;
     border-bottom: none;
     box-shadow: none;
     color: #cdd6f4;
     transition: none;
   }
   ```
2. **强制 Muffin 重载窗口边框 CSS**：每次修改 `gtk.css` 后切换一次 `wm.preferences theme`（或按 `Ctrl + Alt + Esc` 重启外壳）：
   ```bash
   gsettings set org.cinnamon.desktop.wm.preferences theme 'Mint-Y-Dark-Aqua' && sleep 1 && \
   gsettings set org.cinnamon.desktop.wm.preferences theme 'Colloid-Purple-Dark-Catppuccin'
   ```
3. **GNOME Terminal 开启标准 GTK3 CSD 头栏**：
   ```bash
   gsettings set org.gnome.Terminal.Legacy.Settings headerbar true
   ```

---

## 6. 壁纸、Hidamari 动态壁纸与终端/CLI 配色

### 静态壁纸与桌面图标

壁纸默认下载至 `$(xdg-user-dir PICTURES)/Wallpapers/catppuccin/`（中文系统通常为 `~/图片/Wallpapers/catppuccin/`，英文为 `~/Pictures/Wallpapers/catppuccin/`）。切换壁纸可使用「系统设置 → 背景」，或命令行：

```bash
gsettings set org.cinnamon.desktop.background picture-uri "file://$(xdg-user-dir PICTURES)/Wallpapers/catppuccin/Clearnight.jpg"
```

临时恢复/隐藏桌面图标（不会删除桌面文件夹中的文件）：

```bash
gsettings set org.nemo.desktop show-desktop-icons true   # 恢复显示
gsettings set org.nemo.desktop show-desktop-icons false  # 隐藏
```

### Hidamari 动态壁纸

- 默认已授权只读访问 `xdg-videos/Wallpapers`（`~/Videos/Wallpapers/` 或 `~/视频/Wallpapers/`），静音播放且窗口最大化/全屏时自动暂停。
- 如动态壁纸启动后遮挡左侧三卡片或艺术时钟，执行：
  ```bash
  desktop-widgets --raise-desktop
  ```
- 推荐暗色循环视频壁纸来源：[MotionBGs](https://motionbgs.com)、[MyLiveWallpapers](https://mylivewallpapers.com)、[Pexels 极光夜景视频](https://www.pexels.com/search/videos/aurora%20night/)。

### 终端与 CLI / 桌面工具配色

`install.sh --theme` 对以下工具均采用「检测到已安装才写入/更新，否则跳过不报错」策略：

| 工具 | 配置文件 / 托管块 | 自定义建议 |
| :--- | :--- | :--- |
| **Starship** | `~/.config/starship.toml` | 可改 `format`、`[cmd_duration]` 或运行 `starship preset <预设名> -o ~/.config/starship.toml` |
| **`bat`** | `~/.zshrc` / `~/.bashrc` 的 `# >>> mint-catppuccin-theme >>>` 托管块 `BAT_THEME` | 用 `batcat --list-themes` 或 `bat --list-themes` 查看可用主题 |
| **`btop`** | `~/.config/btop/btop.conf`（`color_theme = "catppuccin_mocha"`、`theme_background = False`） | 运行 `btop` 后按 `Esc → Options` 可实时切换 |
| **`fzf`** | 托管块中的 `FZF_DEFAULT_OPTS` | 按 `--color=键:色值` 微调（较旧的 `fzf 0.44.x` 勿使用新版专属的 `selected-bg`） |
| **`eza`** | 托管块中的 `EZA_COLORS` | `eza 0.18` 不支持 `theme.yml`，通过 `EZA_COLORS` 定制（`man eza_colors`） |
| **MangoHud** | `~/.config/MangoHud/MangoHud.conf` | 修改 `background_alpha` 与无 `#` 十六进制色值（`text_color` / `gpu_color` / `cpu_color` 等） |
| **Flameshot** | `~/.config/flameshot/flameshot.ini` | 修改 `[General]` 下 `uiColor`、`contrastUiColor`、`drawColor`，重启 Flameshot 生效 |
| **CopyQ** | `~/.config/copyq/copyq.conf` 仅 `[Theme]` 段 | 在 CopyQ **首选项 → 外观** 中可视调节（仓库模板不含 `[Options]` 与剪贴板数据） |

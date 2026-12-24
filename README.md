# Aether Niri（澄空）

> **浅色清透 Mandara Shell 桌面外壳 + 深色磨砂终端 / 浏览器 / 文件管理器** 的混合美学方案。
>
> **强制标准：全平台 `scale 1.0` 原生像素显示，任何机器与显示器均不修改逻辑缩放**；所有分辨率适配仅通过组件尺寸、字号、图标与间距自动完成。

![桌面预览 - 纯净浅色桌面](assets/screenshots/desktop-clean.png)
![桌面预览 - 深色磨砂终端 + 浅色外壳](assets/screenshots/desktop-dark-terminal.png)

## 特色亮点

- **混合明暗美学**：顶栏 / Dock / 桌面小部件保持清透浅色（`Mandara Corniche` + 动态壁纸取色），Kitty / Fish / Starship / Fastfetch / Yazi / btop / Cava / Firefox / Skwir / Thunar / Nautilus 独立采用**深色磨砂 + 随壁纸自动衍生的柔和粉彩（Pastel）色板**。
- **`scale 1.0` 原生像素铁律**：[`scripts/detect-and-adapt.py`](scripts/detect-and-adapt.py) 强制所有显示器保持 **`scale 1.0`**（绝不使用 1.25/1.5/2.0 分数或倍率缩放导致发虚），完全依靠像素级 UI/字体/间距配置实现多屏舒适度。
- **多电脑 & 性能自适应**：
  - 自动探测显示器原生分辨率（`768p` / `1080p` / `2K` / `4K` / 多屏横向拼接）
  - 自动识别 CPU/GPU 性能档位（低功耗核显自动切换 `blur passes 1` + `carousel` 卡片选择器，现代显卡启用 `passes 2` + `slices` 切片）
  - 自动扫描目标电脑已安装的 `.desktop` 应用，仅把**真实存在的应用**固定到 Dock（零空白图标）
  - `Mod+M` 右下角堆叠最小化脚本按显示器逻辑尺寸动态换算卡片大小与边距
- **二进制包优先 + 伴生程序自动匹配**：自动使用 `pacman` + `yay`/`paru` 安装预编译 `*-bin` 包，并按当前 `mandara --version` 与架构（`x86_64`/`aarch64`）自动拉取 `mandara-wallgen` / `mandara-agent` / `mandara-boot-look`。
- **开箱即用的实用工具**：
  - `Mod+M` / `Mod+Ctrl+M`：Shorin 风格右下角阶梯堆叠缩起 / 无变形还原窗口
  - `Mod+Shift+/`：Kitty + fzf 可搜索快捷键速查表（自动聚合自定义 + Mandara 注入 + 核心导航）
  - `Mod+P`：Kitty + fzf 窗口属性提取复制工具（零 `fuzzel`/`rofi` 依赖）
  - 暗色极简 Firefox 主页（仅保留居中圆角搜索框，自动同步壁纸强调色）
  - 自动备份与一键回滚（[`uninstall-rollback.sh`](uninstall-rollback.sh)）

## 多分辨率原生像素档位（全部强制 `scale 1.0`）

| 档位 | 原生高度 | 顶栏 | Dock 图标 | 字体缩放 | 窗口间隙 | Kitty 字号 | GTK 字号 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `compact-768p` | `<= 820` | `30px` | `34px` | `0.92` | `8px` | `9.25` | `10pt` |
| `fhd-1080p` | `821–1150` | `34px` | `44px` | `1.00` | `12px` | `11.0` | `10pt` |
| `qhd-1440p` | `1151–1650` | `40px` | `52px` | `1.18` | `14px` | `12.5` | `12pt` |
| `uhd-4k` | `> 1650` | `52px` | `68px` | `1.45` | `20px` | `15.0` | `14pt` |

## 一键安装

```bash
git clone https://github.com/<your-username>/aether-niri.git
cd aether-niri

# 先预演探测结果（不写入任何文件）
./install.sh --dry-run

# 正式安装（自动备份旧配置）
./install.sh
```

### 常用参数

| 参数 | 说明 |
| --- | --- |
| `--dry-run` | 仅预览探测到的分辨率、档位、Dock 应用列表 |
| `-y, --yes` | 跳过交互确认 |
| `--skip-packages` | 跳过装包，仅部署配置与自适应调整 |
| `--skip-recommended` | 仅装核心依赖与 Mandara |
| `--with-skwir-mime` | 将图片/视频/音乐/文本/文档默认打开方式统一设为 `skwir view` |
| `--clean-conflicts` | 停用冲突的旧通知/状态栏/OSD 守护进程（`mako`/`dunst`/`swaync`/`dms`/`swww` 等） |
| `--profile <name>` | 强制指定 `compact-768p` / `fhd-1080p` / `qhd-1440p` / `uhd-4k` |
| `--gpu-tier <tier>` | 强制指定 `low` / `high` |
| `--display-mode static` | 自动生成静态 `cfg/display.kdl`（保持 `scale 1.0`；默认为 `mandara`） |

## 常用快捷键速查

| 快捷键 | 功能 |
| --- | --- |
| `Mod+Shift+/` | 搜索全部快捷键速查表（`niri-binds`） |
| `Mod+Alt+/` | Mandara 原生快捷键面板 |
| `Mod+Z` / `Mod+Alt+Space` | 启动器 Launcher（`Mod+Space` 留给输入法切换） |
| `Mod+F2` / `Mod+Shift+W` | Mandara Studio 设置中心 |
| `Mod+Alt+W` / `Mod+Y` | 壁纸选择器（涟漪绽放动画） |
| `Mod+Shift+F10` | 随机切换壁纸 |
| `Mod+Alt+T` / `Mod+Shift+T` | 循环换配色 / 深浅模式翻转 |
| `Mod+M` / `Mod+Ctrl+M` | 右下角堆叠缩起窗口 / 恢复最近缩起窗口 |
| `Mod+P` | 提取当前窗口 App ID / 标题 / PID |
| `Mod+T` / `Mod+Return` / `Mod+Slash` | 共享终端 / 独立终端 / 临时浮动终端 |
| `Mod+E` / `Mod+B` | 深色文件管理器 / 深色极简 Firefox |
| `Mod+Alt+A` / `Mod+F3` | 区域截图 / 录屏开关 |
| `Mod+X` / `Mod+Alt+L` / `Mod+Alt+P` | 电源菜单 / 锁屏 / 安全挂起 |
| `Alt+F4` / `Alt+Shift+F4` | 强杀窗口 / 强杀进程树（已保护 `mandara`） |

## 回滚与维护

```bash
# 从最近一次备份无损回滚
./uninstall-rollback.sh

# 作者日常将本机最新调优同步回仓库（自动脱敏路径/位置/硬件名）
./scripts/sync-from-host.sh
```

## License

MIT

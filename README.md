# Aether Niri（澄空）

> **浅色清透 Mandara Shell 桌面外壳 + 深色磨砂终端 / 浏览器 / 文件管理器** 的混合美学方案。
>
> **强制标准：全平台 `scale 1.0` 原生像素显示，任何机器与显示器均不修改逻辑缩放**；所有分辨率适配仅通过组件尺寸、字号、图标与间距自动完成。

![桌面预览 - 纯净浅色桌面](assets/screenshots/desktop-clean.png)
![桌面预览 - 深色磨砂终端 + 浅色外壳](assets/screenshots/desktop-dark-terminal.png)

## 特色亮点

- **混合明暗美学与全链路动态强调色**：顶栏 / Dock / 桌面小部件保持清透浅色（`Mandara Corniche` + 壁纸取色 + `Papirus-Dark` 图标主题）；`mandara-theme-reload` 在切换壁纸或深浅模式时自动同步更新 **Kitty / Starship / Yazi / btop / Cava / Firefox / Fcitx5 候选框 / Fuzzel 菜单 / Fastfetch** 的配色。
- **极简 Fastfetch**：去除冗杂线框，采用细分割线 + `›` 分隔符 + 内存/磁盘/电池细进度条 + 圆点色板，支持 `f` / `fwatch` 随机二次元图展示。
- **开箱即用中文体验**：
  - **Fcitx5 + Rime 雾凇拼音 + 万象语法模型**（`Super+Space` 切输入法、左右 `Shift` 切中英、GTK2/3/4 全覆盖、Vim 退出插入模式自动切英文）
  - **Firefox 简体中文 + 深色极简主页 + 全局策略**（`RequestedLocales: zh-CN`、自动安装 `pywalfox` 与 `uBlock Origin`）
  - 顶栏字体统一使用 `Noto Sans CJK SC` 解决时间与中文日期基线不齐
  - `fontconfig` 对 `monospace` 启用 `binding="strong"`，避免中文环境抢占等宽英文字体
- **精简无重复快捷键与窗口管理**：
  - `Mod+Shift+/` 直接呼出 **Mandara 原生快捷键面板**，清理掉冗余别名后总数精简至 **128 个纯中文标题键位**
  - `Mod+M` / `Mod+Ctrl+M`：接入 **`niri-sidebar`** 统一尺寸侧边小屏堆叠（未安装时自动回退 `niri-corner-minimize`）
  - `Mod+Tab` / `Mod+Shift+Tab` & `Mod+\`` / `Mod+Shift+\``：Niri 原生带缩略图窗口切换（`supertab.kdl`）
  - `Mod+Ctrl+G` / `Mod+Shift+Q` / `Mod+Shift+W`：`nirius` 跨工作区窗口跟随与一键聚焦 QQ / 微信
  - `Mod+Alt+S`：`wl-longshot-menu` 滚动长截图（选区边框与 Fuzzel 菜单均动态同步系统强调色）；普通截图全权保留 Mandara 管理
- **壁纸自动化工具**：
  - 默认开启 Mandara **10 分钟随机轮播**（含子目录）
  - `Mod+Shift+F10` / `raw`：在线随机下载动漫壁纸并应用
  - `bwall`（`batch-download-wallpapers`）：多线程并发批量下载随机壁纸（SHA-256 自动去重、可选 `--png`）
  - `owall`（`organize-wallpapers`）：合并壁纸子目录、像素级 SHA-256 去重、统一转 PNG 并顺序重命名为 `wallpaper_NNN.png`（支持 `--dry-run`）
- **文件管理器与系统维护**：
  - **Skwir** 作为默认文件管理器与压缩包打开工具（含 12 种压缩格式 MIME 映射；自动隐藏重复的 `Nautilus`、`qq` 及杂项 `.desktop` 入口，保留 `mpv`/`nano` 不动）
  - 配备 `shorin-contrib`（`quicksave`/`quickload`/`sysup`/`clean`/`pac`/`pacr`）、`qt5-wayland`/`qt6-wayland`、Flatpak 主题字体穿透、`i2c-dev` 外接屏亮度支持、`mpv` 硬件解码与 `qq-flags.conf` Wayland 配置
  - 网络后端默认配合 `wpa_supplicant`；若宿主仍在使用 `iwd`，安装器会给出安全切换提示（不强行断开当前 Wi-Fi）
  - **自动备份与一键回滚**（[`uninstall-rollback.sh`](uninstall-rollback.sh)）

## 多分辨率原生像素档位（全部强制 `scale 1.0`）

| 档位 | 原生高度 | 顶栏 | Dock 图标 | 字体缩放 | 窗口间隙 | Kitty 字号 | 侧边小屏 | GTK 字号 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `compact-768p` | `<= 820` | `30px` | `34px` | `0.92` | `8px` | `9.25` | `300×200` | `10pt` |
| `fhd-1080p` | `821–1150` | `34px` | `44px` | `1.00` | `12px` | `11.0` | `360×250` | `10pt` |
| `qhd-1440p` | `1151–1650` | `40px` | `52px` | `1.18` | `14px` | `10.0` | `420×276` | `12pt` |
| `uhd-4k` | `> 1650` | `52px` | `68px` | `1.45` | `20px` | `15.0` | `540×380` | `14pt` |

## 一键安装

```bash
git clone https://github.com/tachy001/aether-niri.git
cd aether-niri

# 先预演探测结果（不写入任何文件）
./install.sh --dry-run

# 正式安装（自动备份旧配置）
./install.sh

# 完整安装（额外安装 shorin-optional.txt 中的增强工具）
./install.sh --with-shorin-extras --with-skwir-mime
```

### 常用参数

| 参数 | 说明 |
| --- | --- |
| `--dry-run` | 仅预览探测到的分辨率、档位、Dock 应用列表 |
| `-y, --yes` | 跳过交互确认 |
| `--skip-packages` | 跳过装包，仅部署配置与自适应调整 |
| `--skip-recommended` | 仅装核心依赖与 Mandara |
| `--with-skwir-mime` | 将图片/视频/音乐/文本/文档/压缩包默认打开方式统一设为 `skwir view` |
| `--with-shorin-extras` | 安装 `packages/shorin-optional.txt` 中的可选增强包（需配合 `[shorin-arch]` / `[archlinuxcn]` 源或 AUR；单包失败会自动跳过） |
| `--clean-conflicts` | 停用冲突的旧通知/状态栏/OSD 守护进程 |
| `--profile <name>` | 强制指定 `compact-768p` / `fhd-1080p` / `qhd-1440p` / `uhd-4k` |
| `--gpu-tier <tier>` | 强制指定 `low` / `high` |
| `--display-mode static` | 自动生成静态 `cfg/display.kdl`（保持 `scale 1.0`；默认为 `mandara`） |

## 常用快捷键速查

| 快捷键 | 功能 |
| --- | --- |
| `Mod+Shift+/` | Mandara 原生快捷键面板 |
| `Mod+Z` | 启动器 Launcher（`Mod+Space` 留给输入法切换） |
| `Mod+Tab` / `Mod+\`` | 带缩略图切换工作区窗口 / 同应用窗口 |
| `Mod+F2` | Mandara Studio 设置中心 |
| `Ctrl+Shift+W` | 壁纸选择器 |
| `Mod+Shift+F10` | 在线随机下载动漫壁纸 |
| `Mod+Alt+T` / `Mod+Shift+T` | 循环换配色 / 深浅模式翻转 |
| `Mod+M` / `Mod+Ctrl+M` | 侧边小屏切入/还原 / 隐藏/展开（`niri-sidebar`） |
| `Mod+Ctrl+G` | 切换窗口跟随工作区（`nirius`） |
| `Mod+Shift+Q` / `Mod+Shift+W` | 快速聚焦 QQ / 微信（`nirius`） |
| `Mod+Shift+S` / `Print` | Mandara 区域截图 / 全屏截图 |
| `Mod+Ctrl+Shift+S` | 鼠标点选任意窗口截图（`mandara msg screenshot pick-window`） |
| `Mod+Alt+V` | 剪贴板文件/图片/文本存为本地文件并转为 `file://` URI（终端可用 `pclip` / `pimg` 存到当前目录） |
| `Mod+Alt+S` | 滚动长截图（`wl-longshot-menu`） |
| `Mod+F3` / `Mod+Shift+F3` | 录屏开关 / 暂停继续 |
| `Mod+F5` / `Mod+F8` | Btrfs 快速存档 / 快速读档 |
| `Mod+P` | 提取当前窗口 App ID / 标题 / PID |
| `Mod+T` / `Mod+Return` / `Mod+Slash` | 共享终端 / 独立终端 / 临时浮动终端 |
| `Mod+E` / `Mod+Alt+E` / `Mod+B` | Skwir 文件管理器 / 新建窗口 / 深色极简 Firefox |
| `Mod+X` / `Mod+Alt+L` / `Mod+Alt+P` | 电源菜单 / 锁屏 / 安全挂起 |
| `Alt+F4` / `Alt+Shift+F4` | 强杀窗口 / 强杀进程树（已保护 `mandara`） |

## 硬件备注（Surface 设备）

本方案在 **Microsoft Surface Laptop 4** 上配合 `[linux-surface]` 源的 `linux-surface` + `iptsd` 实测通过（触摸屏自动通过 `50-iptsd.rules` 与 `iptsd@.service` 启用）。普通 PC 无需安装 `linux-surface`。如需自动检测并安装显卡等硬件驱动，可在 `[shorin-arch]` 启用后手动安装 `chwd-arch-git` 并运行 `sudo chwd -a`。

## 回滚与维护

```bash
# 从最近一次备份无损回滚
./uninstall-rollback.sh

# 作者日常将本机最新调优同步回仓库（自动脱敏路径/位置/硬件名）
./scripts/sync-from-host.sh
```

## License

MIT

#!/usr/bin/env bash
# install.sh — Aether Niri（澄空）一键安装脚本（强制 scale 1.0 原生标准）
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTS="$REPO_ROOT/dotfiles"
ASSETS="$REPO_ROOT/assets"

DRY_RUN=false
YES=false
SKIP_PACKAGES=false
SKIP_RECOMMENDED=false
WITH_SKWIR_MIME=false
CLEAN_CONFLICTS=false
PROFILE="auto"
GPU_TIER="auto"
DISPLAY_MODE="mandara"

usage() {
    cat <<'HELP'
用法: ./install.sh [选项]

选项:
  --dry-run                仅预览将执行的操作与分辨率自适应结果，不写入任何文件
  -y, --yes                跳过交互确认
  --skip-packages          跳过软件包安装（仅部署配置文件与自适应适配）
  --skip-recommended       仅安装核心依赖与 Mandara（跳过推荐应用）
  --with-skwir-mime        将图片/视频/音乐/文本/文档默认打开方式统一设为 skwir view
  --clean-conflicts        停用冲突的旧通知/状态栏/OSD 守护进程（mako/dunst/swaync/swayosd/dms/swww/wlsunset）
  --profile <name>         强制指定分辨率档位: auto | compact-768p | fhd-1080p | qhd-1440p | uhd-4k
  --gpu-tier <tier>        强制指定性能档位: auto | low | high
  --display-mode <mode>    显示器配置模式: mandara（默认，Studio 图形管理）| static（写入 display.kdl）
  -h, --help               显示此帮助信息
HELP
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=true ;;
        -y|--yes) YES=true ;;
        --skip-packages) SKIP_PACKAGES=true ;;
        --skip-recommended) SKIP_RECOMMENDED=true ;;
        --with-skwir-mime) WITH_SKWIR_MIME=true ;;
        --clean-conflicts) CLEAN_CONFLICTS=true ;;
        --profile) PROFILE="${2:-auto}"; shift ;;
        --gpu-tier) GPU_TIER="${2:-auto}"; shift ;;
        --display-mode) DISPLAY_MODE="${2:-mandara}"; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "未知选项: $1" >&2; usage; exit 1 ;;
    esac
    shift
done

echo "========================================================"
echo "  Aether Niri（澄空）· Mandara + Niri 混搭美化包安装器"
echo "  标准: 强制 scale 1.0 原生像素 · 浅色外壳 + 深色磨砂终端/浏览器/文件管理"
echo "========================================================"

if $DRY_RUN; then
    echo "[DRY-RUN] 预演分辨率与硬件自适应结果："
    python3 "$REPO_ROOT/scripts/detect-and-adapt.py" \
        --target-home "$HOME" \
        --profile "$PROFILE" \
        --gpu-tier "$GPU_TIER" \
        --display-mode "$DISPLAY_MODE" \
        --dry-run
    echo "[DRY-RUN] 不会修改任何系统文件或安装包。预演结束。"
    exit 0
fi

if ! $YES; then
    read -r -p "即将备份现有配置并安装到 $HOME，是否继续？[y/N] " ans
    [[ "${ans,,}" == "y" || "${ans,,}" == "yes" ]] || { echo "已取消。"; exit 0; }
fi

# 1. 全量时间戳备份
BACKUP_DIR="$HOME/backup-aether-niri-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR/config" "$BACKUP_DIR/local-bin"
for p in niri mandara kitty fastfetch yazi btop cava fontconfig gtk-3.0 gtk-4.0 skwir xdg-desktop-portal fish/conf.d/mandara-niri.fish starship.toml mimeapps.list; do
    if [ -e "$HOME/.config/$p" ]; then
        mkdir -p "$BACKUP_DIR/config/$(dirname "$p")"
        cp -a "$HOME/.config/$p" "$BACKUP_DIR/config/$p"
    fi
done
[ -e "$HOME/.local/bin/dark-fm" ] && cp -a "$HOME/.local/bin/dark-fm" "$BACKUP_DIR/local-bin/"
echo "$BACKUP_DIR" > "$HOME/.last-aether-niri-backup"
echo "[1/6] 已备份现有配置到: $BACKUP_DIR"

# 2. 安装依赖包（严格二进制优先）
if ! $SKIP_PACKAGES; then
    if command -v pacman >/dev/null 2>&1; then
        read_pkgs() { grep -vE '^\s*(#|$)' "$1" | xargs; }
        CORE_PKGS=$(read_pkgs "$REPO_ROOT/packages/pacman-core.txt")
        echo "[2/6] 安装 Arch 官方核心依赖..."
        # shellcheck disable=SC2086
        sudo pacman -S --needed --noconfirm $CORE_PKGS

        if ! $SKIP_RECOMMENDED; then
            REC_PKGS=$(read_pkgs "$REPO_ROOT/packages/pacman-recommended.txt")
            echo "[2/6] 安装 Arch 官方推荐增强包..."
            # shellcheck disable=SC2086
            sudo pacman -S --needed --noconfirm $REC_PKGS || true
        fi

        AUR_HELPER=""
        command -v yay >/dev/null 2>&1 && AUR_HELPER="yay"
        [ -z "$AUR_HELPER" ] && command -v paru >/dev/null 2>&1 && AUR_HELPER="paru"
        if [ -n "$AUR_HELPER" ]; then
            AUR_PKGS=$(read_pkgs "$REPO_ROOT/packages/aur-bin.txt")
            echo "[2/6] 使用 $AUR_HELPER 安装 AUR 预编译二进制包..."
            # shellcheck disable=SC2086
            $AUR_HELPER -S --needed --noconfirm $AUR_PKGS || true
        else
            echo "[WARN] 未检测到 yay 或 paru，请手动安装 packages/aur-bin.txt 中的预编译包。"
        fi

        # 自动匹配版本与架构下载 Mandara 3 大官方预编译伴生程序
        if command -v mandara >/dev/null 2>&1; then
            MVER=$(mandara --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)
            ARCH=$(uname -m)
            if [ -n "$MVER" ] && [[ "$ARCH" == "x86_64" || "$ARCH" == "aarch64" ]]; then
                TMPDIR=$(mktemp -d)
                for comp in mandara-wallgen mandara-agent mandara-boot-look; do
                    if ! command -v "$comp" >/dev/null 2>&1; then
                        url="https://github.com/theHamdiz/mandara/releases/download/v${MVER}/${comp}-${MVER}-${ARCH}-linux-gnu.tar.gz"
                        echo "  -> 下载伴生程序 ${comp} v${MVER} (${ARCH})..."
                        if curl -fsSL "$url" -o "$TMPDIR/${comp}.tar.gz"; then
                            mkdir -p "$TMPDIR/$comp"
                            tar -xzf "$TMPDIR/${comp}.tar.gz" -C "$TMPDIR/$comp"
                            bin=$(find "$TMPDIR/$comp" -type f -name "$comp" | head -n 1 || true)
                            if [ -n "$bin" ]; then
                                sudo install -Dm755 "$bin" "/usr/local/bin/$comp"
                                sudo ln -sf "/usr/local/bin/$comp" "/usr/bin/$comp"
                            fi
                        fi
                    fi
                done
                rm -rf "$TMPDIR"
            fi
        fi

        systemctl enable --now power-profiles-daemon.service 2>/dev/null || true
    else
        echo "[WARN] 未检测到 pacman，跳过自动装包（可加 --skip-packages）。"
    fi
else
    echo "[2/6] 已跳过软件包安装。"
fi

# 3. 可选停用冲突旧守护进程
if $CLEAN_CONFLICTS; then
    echo "[3/6] 停用冲突旧服务..."
    for svc in dms.service dux.service dsearch.service quickshell.service mako.service dunst.service swaync.service wlsunset.service gammastep.service swww.service cliphist.service; do
        systemctl --user disable --now "$svc" 2>/dev/null || true
    done
    for proc in dms dux-shell dsearch quickshell swayosd-server mako dunst swaync swww-daemon swaybg wlsunset gammastep cliphist waybar; do
        pkill -TERM -x "$proc" 2>/dev/null || true
    done
else
    echo "[3/6] 保留现有服务（如需停用冲突旧守护进程请加 --clean-conflicts）。"
fi

# 4. 部署配置文件与模板渲染
echo "[4/6] 部署配置文件到 $HOME ..."
mkdir -p "$HOME/.config" "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/Pictures/Wallpapers"

cp -rf "$DOTS/config/niri" "$HOME/.config/"
cp -rf "$DOTS/config/mandara" "$HOME/.config/"
cp -rf "$DOTS/config/kitty" "$HOME/.config/"
cp -rf "$DOTS/config/fastfetch" "$HOME/.config/"
cp -rf "$DOTS/config/yazi" "$HOME/.config/"
cp -rf "$DOTS/config/btop" "$HOME/.config/"
cp -rf "$DOTS/config/cava" "$HOME/.config/"
cp -rf "$DOTS/config/fontconfig" "$HOME/.config/"
cp -rf "$DOTS/config/gtk-3.0" "$HOME/.config/"
cp -rf "$DOTS/config/gtk-4.0" "$HOME/.config/"
cp -rf "$DOTS/config/skwir" "$HOME/.config/"
cp -rf "$DOTS/config/xdg-desktop-portal" "$HOME/.config/"
mkdir -p "$HOME/.config/fish/conf.d"
cp -f "$DOTS/config/fish/conf.d/mandara-niri.fish" "$HOME/.config/fish/conf.d/mandara-niri.fish"
cp -f "$DOTS/config/starship.toml" "$HOME/.config/starship.toml"

if $WITH_SKWIR_MIME && [ -f "$DOTS/config/mimeapps.list" ]; then
    cp -f "$DOTS/config/mimeapps.list" "$HOME/.config/mimeapps.list"
fi

cp -f "$DOTS/local-bin/dark-fm" "$HOME/.local/bin/dark-fm"
chmod +x "$HOME/.local/bin/dark-fm" "$HOME/.config/niri/scripts/"*

# 渲染 __HOME__ 模板
render_tmpl() {
    local src="$1" dst="$2"
    sed "s|__HOME__|$HOME|g" "$src" > "$dst"
    rm -f "$src"
}
render_tmpl "$HOME/.config/niri/config.kdl.tmpl" "$HOME/.config/niri/config.kdl"
render_tmpl "$HOME/.config/niri/cfg/keybinds.kdl.tmpl" "$HOME/.config/niri/cfg/keybinds.kdl"
render_tmpl "$HOME/.config/mandara/config.toml.tmpl" "$HOME/.config/mandara/config.toml"

# 默认壁纸
for wp in "$ASSETS"/wallpapers/default-wallpaper.*; do
    [ -f "$wp" ] && cp -f "$wp" "$HOME/Pictures/Wallpapers/$(basename "$wp")"
done

# 隔离式深色 GTK 环境（仅给文件管理器）
DARK_CFG="$HOME/.local/share/dark-gtk-config"
mkdir -p "$DARK_CFG/gtk-3.0" "$DARK_CFG/gtk-4.0"
cat > "$DARK_CFG/gtk-3.0/settings.ini" <<'INI'
[Settings]
gtk-theme-name=adw-gtk3-dark
gtk-application-prefer-dark-theme=1
gtk-font-name=Inter Medium 10
gtk-im-module=fcitx
INI
cp -f "$DARK_CFG/gtk-3.0/settings.ini" "$DARK_CFG/gtk-4.0/settings.ini"
: > "$DARK_CFG/gtk-3.0/gtk.css"
: > "$DARK_CFG/gtk-4.0/gtk.css"
for item in Thunar nautilus dconf xfce4 glib-2.0 mimeapps.list user-dirs.dirs; do
    [ -e "$HOME/.config/$item" ] && ln -sfn "$HOME/.config/$item" "$DARK_CFG/$item"
done
[ -e "$HOME/.config/gtk-3.0/bookmarks" ] && ln -sfn "$HOME/.config/gtk-3.0/bookmarks" "$DARK_CFG/gtk-3.0/bookmarks"

for dname in thunar.desktop org.gnome.Nautilus.desktop; do
    if [ -f "/usr/share/applications/$dname" ]; then
        sed -E "s|^Exec=|Exec=$HOME/.local/bin/dark-fm |" "/usr/share/applications/$dname" > "$HOME/.local/share/applications/$dname"
    fi
done
if [ -f "/usr/share/applications/firefox.desktop" ]; then
    sed -E 's|^Exec=|Exec=env GTK_THEME=adw-gtk3-dark |' "/usr/share/applications/firefox.desktop" > "$HOME/.local/share/applications/firefox.desktop"
fi
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

# Firefox 深色极简主页注入（自动适配 ~/.config/mozilla 与 ~/.mozilla）
for ff_root in "$HOME/.config/mozilla/firefox" "$HOME/.mozilla/firefox"; do
    if [ -f "$ff_root/profiles.ini" ]; then
        while IFS= read -r rel; do
            prof="$ff_root/$rel"
            if [ -d "$prof" ]; then
                mkdir -p "$prof/chrome"
                cp -f "$DOTS/firefox/user.js" "$prof/user.js"
                cp -f "$DOTS/firefox/chrome/userChrome.css" "$prof/chrome/userChrome.css"
                cp -f "$DOTS/firefox/chrome/userContent.css" "$prof/chrome/userContent.css"
                echo "  -> 已配置 Firefox 深色极简: $prof"
            fi
        done < <(awk -F= '/^Path=/{print $2}' "$ff_root/profiles.ini")
    fi
done

# 5. 运行多电脑 & 多分辨率自适应引擎
echo "[5/6] 执行硬件与分辨率自适应配置..."
python3 "$REPO_ROOT/scripts/detect-and-adapt.py" \
    --target-home "$HOME" \
    --profile "$PROFILE" \
    --gpu-tier "$GPU_TIER" \
    --display-mode "$DISPLAY_MODE"

# 6. 动态配色重载与配置校验
echo "[6/6] 生成深色动态终端配色并校验 Niri 配置..."
"$HOME/.config/niri/scripts/mandara-theme-reload" || true
if command -v niri >/dev/null 2>&1; then
    niri validate -c "$HOME/.config/niri/config.kdl"
fi
if command -v mandara >/dev/null 2>&1 && pgrep -x mandara >/dev/null 2>&1; then
    mandara msg compositor sync 2>/dev/null || true
    mandara setup --check 2>/dev/null || true
fi

echo ""
echo "[DONE] 安装完成！备份位置：$BACKUP_DIR"
echo "       如需回滚，随时运行: ./uninstall-rollback.sh"
echo "       建议注销并重新登录 Niri 会话使所有环境变量与深色主题完全生效。"

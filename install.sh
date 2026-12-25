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
WITH_SHORIN_EXTRAS=false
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
  --with-skwir-mime        将图片/视频/音乐/文本/文档/压缩包默认打开方式统一设为 skwir view
  --with-shorin-extras     额外安装 packages/shorin-optional.txt 中的增强工具（niri-sidebar/nirius/wl-longshot/shorin-contrib 等）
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
        --with-shorin-extras) WITH_SHORIN_EXTRAS=true ;;
        --clean-conflicts) CLEAN_CONFLICTS=true ;;
        --profile)
            if [[ $# -lt 2 || -z "${2:-}" || "${2:-}" == -* ]]; then
                echo "错误: --profile 需要参数值。" >&2; usage; exit 1
            fi
            PROFILE="$2"; shift ;;
        --gpu-tier)
            if [[ $# -lt 2 || -z "${2:-}" || "${2:-}" == -* ]]; then
                echo "错误: --gpu-tier 需要参数值。" >&2; usage; exit 1
            fi
            GPU_TIER="$2"; shift ;;
        --display-mode)
            if [[ $# -lt 2 || -z "${2:-}" || "${2:-}" == -* ]]; then
                echo "错误: --display-mode 需要参数值。" >&2; usage; exit 1
            fi
            DISPLAY_MODE="$2"; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "未知选项: $1" >&2; usage; exit 1 ;;
    esac
    shift
done

case "$PROFILE" in
    auto|compact-768p|fhd-1080p|qhd-1440p|uhd-4k) ;;
    *) echo "错误: 非法的 --profile 值: $PROFILE（可选: auto | compact-768p | fhd-1080p | qhd-1440p | uhd-4k）" >&2; exit 1 ;;
esac

case "$GPU_TIER" in
    auto|low|high) ;;
    *) echo "错误: 非法的 --gpu-tier 值: $GPU_TIER（可选: auto | low | high）" >&2; exit 1 ;;
esac

case "$DISPLAY_MODE" in
    mandara|static) ;;
    *) echo "错误: 非法的 --display-mode 值: $DISPLAY_MODE（可选: mandara | static）" >&2; exit 1 ;;
esac

require_python3() {
    if ! command -v python3 >/dev/null 2>&1; then
        echo "错误: 未检测到 python3。请先安装 Python（例如: sudo pacman -S python）后重试。" >&2
        exit 1
    fi
}

echo "========================================================"
echo "  Aether Niri（澄空）· Mandara + Niri 混搭美化包安装器"
echo "  标准: 强制 scale 1.0 原生像素 · 浅色外壳 + 深色磨砂终端/浏览器/文件管理"
echo "========================================================"

if $DRY_RUN; then
    require_python3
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

# 前置依赖预检（在确认与创建备份之前，避免失败时污染 ~/.last-aether-niri-backup）
if $SKIP_PACKAGES || ! command -v pacman >/dev/null 2>&1; then
    require_python3
else
    read_pkgs() { grep -vE '^\s*(#|$)' "$1" | xargs; }
    MISSING_AUR_PKGS=""
    while IFS= read -r pkg; do
        pkg="${pkg%$'\r'}"
        [[ -z "$pkg" || "$pkg" =~ ^[[:space:]]*# ]] && continue
        if ! pacman -Qq "$pkg" >/dev/null 2>&1; then
            MISSING_AUR_PKGS+=" $pkg"
        fi
    done < "$REPO_ROOT/packages/aur-bin.txt"
    if [[ -n "$MISSING_AUR_PKGS" ]] && ! command -v yay >/dev/null 2>&1 && ! command -v paru >/dev/null 2>&1; then
        echo "错误: 未检测到 yay 或 paru，且缺少 AUR 核心包:$MISSING_AUR_PKGS。请先安装 yay/paru 或使用 --skip-packages。" >&2
        exit 1
    fi
fi

if ! $YES; then
    read -r -p "即将备份现有配置并安装到 $HOME，是否继续？[y/N] " ans
    [[ "${ans,,}" == "y" || "${ans,,}" == "yes" ]] || { echo "已取消。"; exit 0; }
fi

# 1. 全量时间戳备份 + 安装清单
BACKUP_DIR="$HOME/backup-aether-niri-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR/files"
CREATED_MANIFEST="$BACKUP_DIR/created-paths.txt"
: > "$CREATED_MANIFEST"
BACKED_UP_MANIFEST="$BACKUP_DIR/backed-up-paths.txt"
: > "$BACKED_UP_MANIFEST"
DISABLED_SERVICES="$BACKUP_DIR/disabled-services.txt"
: > "$DISABLED_SERVICES"
INSTALLED_COMPANIONS="$BACKUP_DIR/installed-companions.txt"
: > "$INSTALLED_COMPANIONS"

BACKUP_COMMITTED=false
SAVED_CUSTOM_KDL=""
cleanup_uncommitted_backup() {
    if [ -n "${SAVED_CUSTOM_KDL:-}" ] && [ -f "$SAVED_CUSTOM_KDL" ]; then
        rm -f "$SAVED_CUSTOM_KDL"
    fi
    if ! $BACKUP_COMMITTED && [ -d "$BACKUP_DIR" ]; then
        rm -rf "$BACKUP_DIR"
    fi
}
trap cleanup_uncommitted_backup EXIT

record_target() {
    local rel="$1"
    local src="$HOME/$rel"
    if [ -e "$src" ] || [ -L "$src" ]; then
        mkdir -p "$BACKUP_DIR/files/$(dirname "$rel")"
        cp -a "$src" "$BACKUP_DIR/files/$rel"
        echo "$rel" >> "$BACKED_UP_MANIFEST"
    else
        echo "$rel" >> "$CREATED_MANIFEST"
    fi
}

for p in niri niri-sidebar mandara kitty fastfetch fuzzel yazi btop cava fontconfig gtk-3.0 gtk-4.0 mpv skwir xdg-desktop-portal fcitx5 qq-flags.conf xdg-terminals.list fish/conf.d/mandara-niri.fish fish/conf.d/shorin-extras.fish fish/functions/f.fish fish/functions/fwatch.fish fish/functions/apt.fish starship.toml; do
    record_target ".config/$p"
done
if $WITH_SKWIR_MIME; then
    record_target ".config/mimeapps.list"
fi
record_target ".vimrc"
record_target ".gtkrc-2.0"
HIDE_DESKTOP_CLUTTER=(
    btop.desktop
    nvtop.desktop
    vim.desktop
    org.neovim.nvim.desktop
    yazi.desktop
    lstopo.desktop
    qv4l2.desktop
    qvidcap.desktop
    kbd-layout-viewer5.desktop
    org.fcitx.Fcitx5.desktop
    org.fcitx.fcitx5-migrator.desktop
)

record_target ".local/bin/dark-fm"
record_target ".local/bin/random-anime-wallpaper-mandara"
record_target ".local/bin/batch-download-wallpapers"
record_target ".local/bin/organize-wallpapers"
record_target ".local/bin/paste-clipboard-image"
record_target ".local/bin/wl-longshot-accent"
record_target ".local/bin/xterm"
record_target ".local/share/dark-gtk-config"
record_target ".local/share/fcitx5/rime/default.custom.yaml"
record_target ".local/share/fcitx5/rime/rime_ice.custom.yaml"
record_target ".local/share/fcitx5/themes/Mandara"
record_target ".local/share/applications/wl-longshot.desktop"
record_target ".local/share/applications/qq.desktop"
record_target "Templates/new"
record_target "Templates/new.sh"
record_target ".cache/wal/colors.json"
for dname in thunar.desktop org.gnome.Nautilus.desktop firefox.desktop "${HIDE_DESKTOP_CLUTTER[@]}"; do
    if [ -f "/usr/share/applications/$dname" ]; then
        record_target ".local/share/applications/$dname"
    fi
done
for wp in "$ASSETS"/wallpapers/default-wallpaper.*; do
    [ -f "$wp" ] && record_target "Pictures/Wallpapers/$(basename "$wp")"
done

# 收集并备份所有将被注入的 Firefox profile 文件（同时支持 profiles.ini 与 *default-release* 目录）
# 严格重置 [section]，保留 Path= 中的 = 号，并拒绝任何 ../ 越界或 $HOME 外路径
collect_ff_profiles() {
    local ff_root prof raw_prof
    {
        for ff_root in "$HOME/.config/mozilla/firefox" "$HOME/.mozilla/firefox"; do
            if [ -f "$ff_root/profiles.ini" ]; then
                awk '
                    { sub(/\r$/, "") }
                    /^\[/ {
                        if (in_prof && path != "") print (is_rel == "0" ? path : root "/" path)
                        in_prof = ($0 ~ /^\[Profile/) ? 1 : 0
                        path = ""
                        is_rel = "1"
                        next
                    }
                    in_prof && /^Path=/ { path = substr($0, 6) }
                    in_prof && /^IsRelative=/ { is_rel = substr($0, 12) }
                    END {
                        if (in_prof && path != "") print (is_rel == "0" ? path : root "/" path)
                    }
                ' root="$ff_root" "$ff_root/profiles.ini"
            fi
            if [ -d "$ff_root" ]; then
                for prof in "$ff_root"/*default-release*; do
                    [ -d "$prof" ] && printf '%s\n' "$prof"
                done
            fi
        done
    } | sort -u
}

is_inside_home() {
    local cand="$1"
    python3 - "$HOME" "$cand" <<'PYIN'
import sys
from pathlib import Path
home = Path(sys.argv[1]).resolve()
cand = Path(sys.argv[2]).resolve()
try:
    cand.relative_to(home)
    sys.exit(0 if cand != home else 1)
except ValueError:
    sys.exit(1)
PYIN
}

while IFS= read -r prof; do
    if [ -d "$prof" ]; then
        if is_inside_home "$prof"; then
            rel_prof="${prof#"$HOME"/}"
            record_target "$rel_prof/user.js"
            record_target "$rel_prof/chrome/userChrome.css"
            record_target "$rel_prof/chrome/userContent.css"
        else
            echo "[WARN] 跳过位于 \$HOME 之外的 Firefox profile（不备份也不修改）: $prof" >&2
        fi
    fi
done < <(collect_ff_profiles)

echo "[1/6] 已备份现有配置到: $BACKUP_DIR"

# 2. 安装依赖包（严格二进制优先）
if ! $SKIP_PACKAGES; then
    if command -v pacman >/dev/null 2>&1; then
        read_pkgs() { { grep -vE '^\s*(#|$)' "$1" || true; } | tr -d '\r' | xargs; }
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
            if ! $AUR_HELPER -S --needed --noconfirm $AUR_PKGS; then
                echo "错误: AUR 软件包安装失败（packages/aur-bin.txt）。" >&2
                exit 1
            fi
        elif [[ -n "${MISSING_AUR_PKGS:-}" ]]; then
            echo "错误: 未检测到 yay 或 paru，无法安装 packages/aur-bin.txt 中的核心包:$MISSING_AUR_PKGS。请先安装 yay/paru 或使用 --skip-packages。" >&2
            exit 1
        fi

        # 自动匹配版本与架构下载 Mandara 3 大官方预编译伴生程序，并校验 SHA-256
        if command -v mandara >/dev/null 2>&1; then
            MVER=$(mandara --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)
            ARCH=$(uname -m)
            if [ -n "$MVER" ] && [[ "$ARCH" == "x86_64" || "$ARCH" == "aarch64" ]]; then
                TMPDIR=$(mktemp -d)
                trap 'rm -rf "$TMPDIR"; cleanup_uncommitted_backup' EXIT
                BASE_URL="https://github.com/theHamdiz/mandara/releases/download/v${MVER}"
                CHECKSUMS_FILE="$TMPDIR/SHA256SUMS"
                curl -fsSL "$BASE_URL/SHA256SUMS" -o "$CHECKSUMS_FILE" 2>/dev/null || true

                for comp in mandara-wallgen mandara-agent mandara-boot-look; do
                    if ! command -v "$comp" >/dev/null 2>&1; then
                        tarball="${comp}-${MVER}-${ARCH}-linux-gnu.tar.gz"
                        url="${BASE_URL}/${tarball}"
                        echo "  -> 下载伴生程序 ${comp} v${MVER} (${ARCH})..."
                        curl -fsSL "$url" -o "$TMPDIR/${tarball}"
                        expected_hash=""
                        if [ -s "$CHECKSUMS_FILE" ]; then
                            expected_hash=$(awk -v f="$tarball" '$2 == f || $2 == "*"f || $2 == "./"f {print $1; exit}' "$CHECKSUMS_FILE")
                        fi
                        if [ -z "$expected_hash" ] && curl -fsSL "${url}.sha256" -o "$TMPDIR/${tarball}.sha256" 2>/dev/null; then
                            expected_hash=$(awk '{print $1; exit}' "$TMPDIR/${tarball}.sha256")
                        fi
                        if [ -z "$expected_hash" ] || [[ ! "$expected_hash" =~ ^[0-9a-fA-F]{64}$ ]]; then
                            echo "错误: 无法获取 ${tarball} 的有效 SHA-256 校验值，已中止安装。" >&2
                            exit 1
                        fi
                        actual_hash=$(sha256sum "$TMPDIR/${tarball}" | awk '{print $1}')
                        if [ "${actual_hash,,}" != "${expected_hash,,}" ]; then
                            echo "错误: ${tarball} SHA-256 校验失败（期望: $expected_hash，实际: $actual_hash）。" >&2
                            exit 1
                        fi
                        mkdir -p "$TMPDIR/$comp"
                        tar -xzf "$TMPDIR/${tarball}" -C "$TMPDIR/$comp"
                        bin=$(find "$TMPDIR/$comp" -type f -name "$comp" | head -n 1 || true)
                        if [ -n "$bin" ]; then
                            sudo install -Dm755 "$bin" "/usr/local/bin/$comp"
                            sudo ln -sf "/usr/local/bin/$comp" "/usr/bin/$comp"
                            echo "$comp" >> "$INSTALLED_COMPANIONS"
                        fi
                    fi
                done
                rm -rf "$TMPDIR"
                trap cleanup_uncommitted_backup EXIT
            fi
        fi

        if $WITH_SHORIN_EXTRAS && [ -f "$REPO_ROOT/packages/shorin-optional.txt" ]; then
            if [ -n "$AUR_HELPER" ]; then
                OPT_PKGS=$(read_pkgs "$REPO_ROOT/packages/shorin-optional.txt")
                echo "[2/6] 使用 $AUR_HELPER 安装可选增强包 (shorin-optional.txt)..."
                # shellcheck disable=SC2086
                if ! $AUR_HELPER -S --needed --noconfirm $OPT_PKGS; then
                    echo "[WARN] 批量安装部分可选包失败，改为逐个尝试..." >&2
                    for opkg in $OPT_PKGS; do
                        $AUR_HELPER -S --needed --noconfirm "$opkg" || echo "[WARN] 跳过可选包: $opkg" >&2
                    done
                fi
            else
                echo "[WARN] 未检测到 yay 或 paru，跳过 packages/shorin-optional.txt。" >&2
            fi
        fi

        # 硬件/网络/Firefox 全局策略配置（仅在真实装包模式下执行）
        echo "i2c-dev" | sudo tee /etc/modules-load.d/i2c-dev.conf >/dev/null || true
        sudo modprobe i2c-dev 2>/dev/null || true
        sudo gpasswd -a "$USER" i2c >/dev/null 2>&1 || true

        if [ -f "$DOTS/firefox/policies.json" ]; then
            sudo mkdir -p /etc/firefox/policies
            sudo chmod 755 /etc/firefox/policies
            sudo install -m 644 "$DOTS/firefox/policies.json" /etc/firefox/policies/policies.json
        fi

        sudo systemctl enable --now power-profiles-daemon.service 2>/dev/null || true
        sudo systemctl enable wpa_supplicant.service NetworkManager.service 2>/dev/null || true
        if systemctl is-active --quiet iwd.service 2>/dev/null || grep -rqiE 'wifi\.backend[[:space:]]*=[[:space:]]*iwd' /etc/NetworkManager/conf.d/ 2>/dev/null; then
            echo "[WARN] 检测到正在使用 iwd 作为 Wi-Fi 后端。Mandara 切换 Wi-Fi 建议使用 wpa_supplicant。" >&2
            echo "       为避免中断当前连接，安装器未自动停用 iwd；请在有线或方便重连时手动切换：" >&2
            echo "       1) 移除 /etc/NetworkManager/conf.d/ 中包含 wifi.backend=iwd 的配置" >&2
            echo "       2) sudo systemctl disable --now iwd && sudo systemctl enable --now wpa_supplicant && sudo systemctl restart NetworkManager" >&2
        fi
    else
        echo "[WARN] 未检测到 pacman，跳过自动装包（可加 --skip-packages）。"
    fi
else
    echo "[2/6] 已跳过软件包安装。"
fi

require_python3

# 包安装与 Python 检查全部通过后再提交备份指针
BACKUP_COMMITTED=true
echo "$BACKUP_DIR" > "$HOME/.last-aether-niri-backup"

# 3. 可选停用冲突旧守护进程（记录原始 enabled / active 状态供精确回滚）
if $CLEAN_CONFLICTS; then
    echo "[3/6] 停用冲突旧服务..."
    for svc in dms.service dux.service dsearch.service quickshell.service mako.service dunst.service swaync.service wlsunset.service gammastep.service swww.service cliphist.service; do
        if command -v systemctl >/dev/null 2>&1; then
            was_enabled=0
            was_active=0
            systemctl --user is-enabled "$svc" >/dev/null 2>&1 && was_enabled=1
            systemctl --user is-active "$svc" >/dev/null 2>&1 && was_active=1
            if [[ "$was_enabled" -eq 1 || "$was_active" -eq 1 ]]; then
                echo "$svc $was_enabled $was_active" >> "$DISABLED_SERVICES"
            fi
            systemctl --user disable --now "$svc" 2>/dev/null || true
        fi
    done
    for proc in dms dux-shell dsearch quickshell swayosd-server mako dunst swaync swww-daemon swaybg wlsunset gammastep cliphist waybar; do
        pkill -TERM -x "$proc" 2>/dev/null || true
    done
else
    echo "[3/6] 保留现有服务（如需停用冲突旧守护进程请加 --clean-conflicts）。"
fi

# 4. 部署配置文件与模板渲染（不跟随目标符号链接，避免改写 stow 等外部真实文件）
echo "[4/6] 部署配置文件到 $HOME ..."
mkdir -p "$HOME/.config" "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/Pictures/Wallpapers"

prepare_deploy_target() {
    local target="$1"
    if [ -L "$target" ]; then
        rm -f "$target"
    fi
}

deploy_dir() {
    local src="$1" dst="$2"
    python3 - "$src" "$dst" <<'PYDEPLOY'
import shutil, sys
from pathlib import Path

src = Path(sys.argv[1])
dst = Path(sys.argv[2])

if dst.is_symlink() or dst.is_file():
    dst.unlink()
dst.mkdir(parents=True, exist_ok=True)

for item in src.rglob("*"):
    rel = item.relative_to(src)
    target = dst / rel
    if item.is_dir():
        if target.is_symlink() or target.is_file():
            target.unlink()
        target.mkdir(parents=True, exist_ok=True)
    else:
        if target.is_symlink():
            target.unlink()
        elif target.is_dir():
            shutil.rmtree(target)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(item, target)
PYDEPLOY
}

# 保护用户已有最高优先级私有配置 custom__custom__.kdl
if [ -f "$HOME/.config/niri/cfg/custom__custom__.kdl" ]; then
    SAVED_CUSTOM_KDL=$(mktemp)
    cp -a "$HOME/.config/niri/cfg/custom__custom__.kdl" "$SAVED_CUSTOM_KDL"
fi

# 避免运行中的 fcitx5 退出时覆盖新写入的 profile
if [[ -z "${AETHER_NO_SIGNAL:-}" ]]; then
    systemctl --user stop app-org.fcitx.Fcitx5@autostart.service 2>/dev/null || true
    pkill -x fcitx5 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x fcitx5 >/dev/null 2>&1 || break; sleep 0.2; done
    pkill -9 -x fcitx5 2>/dev/null || true
fi

for dir_item in niri niri-sidebar mandara kitty fastfetch fuzzel yazi btop cava fontconfig gtk-3.0 gtk-4.0 mpv skwir xdg-desktop-portal fcitx5; do
    deploy_dir "$DOTS/config/$dir_item" "$HOME/.config/$dir_item"
done
if [ -n "$SAVED_CUSTOM_KDL" ]; then
    rm -f "$HOME/.config/niri/cfg/custom__custom__.kdl"
    cp -a "$SAVED_CUSTOM_KDL" "$HOME/.config/niri/cfg/custom__custom__.kdl"
    rm -f "$SAVED_CUSTOM_KDL"
    SAVED_CUSTOM_KDL=""
fi

mkdir -p "$HOME/.config/fish/conf.d" "$HOME/.config/fish/functions" "$HOME/.local/share/fcitx5/rime" "$HOME/Templates"
prepare_deploy_target "$HOME/.config/fish/conf.d/mandara-niri.fish"
cp -f "$DOTS/config/fish/conf.d/mandara-niri.fish" "$HOME/.config/fish/conf.d/mandara-niri.fish"
prepare_deploy_target "$HOME/.config/fish/conf.d/shorin-extras.fish"
cp -f "$DOTS/config/fish/conf.d/shorin-extras.fish" "$HOME/.config/fish/conf.d/shorin-extras.fish"
for fn in f.fish fwatch.fish apt.fish; do
    prepare_deploy_target "$HOME/.config/fish/functions/$fn"
    cp -f "$DOTS/config/fish/functions/$fn" "$HOME/.config/fish/functions/$fn"
done
prepare_deploy_target "$HOME/.config/starship.toml"
cp -f "$DOTS/config/starship.toml" "$HOME/.config/starship.toml"
prepare_deploy_target "$HOME/.config/qq-flags.conf"
cp -f "$DOTS/config/qq-flags.conf" "$HOME/.config/qq-flags.conf"
prepare_deploy_target "$HOME/.config/xdg-terminals.list"
cp -f "$DOTS/config/xdg-terminals.list" "$HOME/.config/xdg-terminals.list"
prepare_deploy_target "$HOME/.vimrc"
cp -f "$DOTS/home/.vimrc" "$HOME/.vimrc"
prepare_deploy_target "$HOME/.gtkrc-2.0"
cp -f "$DOTS/home/.gtkrc-2.0" "$HOME/.gtkrc-2.0"
for rf in default.custom.yaml rime_ice.custom.yaml; do
    prepare_deploy_target "$HOME/.local/share/fcitx5/rime/$rf"
    cp -f "$DOTS/local-share/fcitx5/rime/$rf" "$HOME/.local/share/fcitx5/rime/$rf"
done
if [ ! -e "$HOME/Templates/new" ] && [ ! -L "$HOME/Templates/new" ]; then
    touch "$HOME/Templates/new"
fi
if [ ! -e "$HOME/Templates/new.sh" ] && [ ! -L "$HOME/Templates/new.sh" ]; then
    printf '#!/usr/bin/env bash\n' > "$HOME/Templates/new.sh" && chmod +x "$HOME/Templates/new.sh"
fi

if $WITH_SKWIR_MIME && [ -f "$DOTS/config/mimeapps.list" ]; then
    # 不提前删除符号链接，先读取原关联，再用 tmp_path.replace() 原子替换，绝不改写外部目标
    python3 - "$DOTS/config/mimeapps.list" "$HOME/.config/mimeapps.list" <<'PYMIME'
import configparser
import sys
from pathlib import Path

src_path = Path(sys.argv[1])
dst_path = Path(sys.argv[2])

src = configparser.ConfigParser(interpolation=None, strict=False)
src.optionxform = str
src.read(src_path, encoding="utf-8")

dst = configparser.ConfigParser(interpolation=None, strict=False)
dst.optionxform = str
if dst_path.is_file():
    dst.read(dst_path, encoding="utf-8")

if not dst.has_section("Default Applications"):
    dst.add_section("Default Applications")

if src.has_section("Default Applications"):
    for key, val in src.items("Default Applications"):
        dst.set("Default Applications", key, val)

dst_path.parent.mkdir(parents=True, exist_ok=True)
tmp_path = dst_path.with_suffix(".list.tmp")
with tmp_path.open("w", encoding="utf-8") as fh:
    dst.write(fh, space_around_delimiters=False)
tmp_path.replace(dst_path)
PYMIME
fi

for lb in dark-fm random-anime-wallpaper-mandara batch-download-wallpapers organize-wallpapers paste-clipboard-image wl-longshot-accent; do
    prepare_deploy_target "$HOME/.local/bin/$lb"
    cp -f "$DOTS/local-bin/$lb" "$HOME/.local/bin/$lb"
    chmod +x "$HOME/.local/bin/$lb"
done
chmod +x "$HOME/.config/niri/scripts/"*
if [ -x /usr/bin/kitty ]; then
    prepare_deploy_target "$HOME/.local/bin/xterm"
    ln -sfn /usr/bin/kitty "$HOME/.local/bin/xterm"
fi

# 渲染 __HOME__ 模板（使用字面量替换，避免 sed 分隔符与 & / \ 转义问题）
render_tmpl() {
    local src="$1" dst="$2"
    python3 - "$src" "$dst" "$HOME" <<'PYTMPL'
import sys
from pathlib import Path
src, dst, home = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
dst.write_text(src.read_text(encoding="utf-8").replace("__HOME__", home), encoding="utf-8")
PYTMPL
    rm -f "$src"
}
render_tmpl "$HOME/.config/niri/config.kdl.tmpl" "$HOME/.config/niri/config.kdl"
render_tmpl "$HOME/.config/niri/cfg/keybinds.kdl.tmpl" "$HOME/.config/niri/cfg/keybinds.kdl"
render_tmpl "$HOME/.config/mandara/config.toml.tmpl" "$HOME/.config/mandara/config.toml"
if [ -f "$DOTS/local-share/applications/wl-longshot.desktop.tmpl" ]; then
    prepare_deploy_target "$HOME/.local/share/applications/wl-longshot.desktop"
    cp -f "$DOTS/local-share/applications/wl-longshot.desktop.tmpl" "$HOME/.local/share/applications/wl-longshot.desktop.tmpl"
    render_tmpl "$HOME/.local/share/applications/wl-longshot.desktop.tmpl" "$HOME/.local/share/applications/wl-longshot.desktop"
fi

# 默认壁纸
for wp in "$ASSETS"/wallpapers/default-wallpaper.*; do
    if [ -f "$wp" ]; then
        prepare_deploy_target "$HOME/Pictures/Wallpapers/$(basename "$wp")"
        cp -f "$wp" "$HOME/Pictures/Wallpapers/$(basename "$wp")"
    fi
done

# 隔离式深色 GTK 环境（仅给文件管理器）
DARK_CFG="$HOME/.local/share/dark-gtk-config"
prepare_deploy_target "$DARK_CFG"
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

patch_desktop_exec() {
    local src="$1" dst="$2" prefix="$3"
    python3 - "$src" "$dst" "$prefix" <<'PYDESK'
import sys
from pathlib import Path
src, dst, prefix = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
out_lines = []
for line in src.read_text(encoding="utf-8").splitlines(keepends=True):
    if line.startswith("Exec="):
        out_lines.append("Exec=" + prefix + line[5:])
    else:
        out_lines.append(line)
dst.write_text("".join(out_lines), encoding="utf-8")
PYDESK
}

set_desktop_nodisplay() {
    local src="$1" dst="$2"
    python3 - "$src" "$dst" <<'PYND'
import sys
from pathlib import Path

src, dst = Path(sys.argv[1]), Path(sys.argv[2])
lines = src.read_text(encoding="utf-8", errors="ignore").splitlines(keepends=True)
out = []
in_entry = False
entry_seen = False
nd_set = False
for line in lines:
    stripped = line.strip()
    if stripped.startswith("[") and stripped.endswith("]"):
        if in_entry and not nd_set:
            out.append("NoDisplay=true\n")
            nd_set = True
        in_entry = (stripped == "[Desktop Entry]")
        if in_entry:
            entry_seen = True
        out.append(line)
        continue
    if in_entry and stripped.startswith("NoDisplay="):
        out.append("NoDisplay=true\n")
        nd_set = True
    else:
        out.append(line)
if entry_seen and not nd_set:
    if out and not out[-1].endswith("\n"):
        out[-1] += "\n"
    out.append("NoDisplay=true\n")
dst.parent.mkdir(parents=True, exist_ok=True)
dst.write_text("".join(out), encoding="utf-8")
PYND
}

DARK_FM_PREFIX="$HOME/.local/bin/dark-fm "
if [[ "$HOME" == *" "* ]]; then
    DARK_FM_PREFIX="\"$HOME/.local/bin/dark-fm\" "
fi
for dname in thunar.desktop org.gnome.Nautilus.desktop; do
    if [ -f "/usr/share/applications/$dname" ]; then
        prepare_deploy_target "$HOME/.local/share/applications/$dname"
        patch_desktop_exec "/usr/share/applications/$dname" "$HOME/.local/share/applications/$dname" "$DARK_FM_PREFIX"
    fi
done
if [ -f "$HOME/.local/share/applications/org.gnome.Nautilus.desktop" ] && { command -v skwir >/dev/null 2>&1 || [ -f /usr/share/applications/org.skwir.skwir.desktop ]; }; then
    set_desktop_nodisplay "$HOME/.local/share/applications/org.gnome.Nautilus.desktop" "$HOME/.local/share/applications/org.gnome.Nautilus.desktop"
fi
if [ -f "/usr/share/applications/firefox.desktop" ]; then
    prepare_deploy_target "$HOME/.local/share/applications/firefox.desktop"
    patch_desktop_exec "/usr/share/applications/firefox.desktop" "$HOME/.local/share/applications/firefox.desktop" "env GTK_THEME=adw-gtk3-dark "
fi
if [ -f "/usr/share/applications/qq.desktop" ] && [ -f "/usr/share/applications/linuxqq-wayland-fix.desktop" ]; then
    prepare_deploy_target "$HOME/.local/share/applications/qq.desktop"
    set_desktop_nodisplay "/usr/share/applications/qq.desktop" "$HOME/.local/share/applications/qq.desktop"
fi
for dname in "${HIDE_DESKTOP_CLUTTER[@]}"; do
    if [ -f "/usr/share/applications/$dname" ]; then
        prepare_deploy_target "$HOME/.local/share/applications/$dname"
        set_desktop_nodisplay "/usr/share/applications/$dname" "$HOME/.local/share/applications/$dname"
    fi
done
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

# Flatpak 深色主题与中文字体穿透（测试模式下跳过）
if [[ -z "${AETHER_NO_SIGNAL:-}" ]] && command -v flatpak >/dev/null 2>&1; then
    mkdir -p "$HOME/.local/share/themes"
    for tname in adw-gtk3 adw-gtk3-dark; do
        if [ -d "/usr/share/themes/$tname" ]; then
            mkdir -p "$HOME/.local/share/themes/$tname"
            cp -au "/usr/share/themes/$tname"/. "$HOME/.local/share/themes/$tname/" 2>/dev/null || true
        fi
    done
    flatpak override --user --filesystem=xdg-data/themes 2>/dev/null || true
    flatpak override --user --filesystem="$HOME/.themes" 2>/dev/null || true
    flatpak override --user --filesystem=xdg-config/gtk-4.0 2>/dev/null || true
    flatpak override --user --filesystem=xdg-config/gtk-3.0 2>/dev/null || true
    flatpak override --user --filesystem=xdg-config/fontconfig 2>/dev/null || true
fi

# Shorin 配套工具初始化（仅在真实环境下且工具已安装时运行）
if [[ -z "${AETHER_NO_SIGNAL:-}" ]]; then
    command -v shorin >/dev/null 2>&1 && shorin link >/dev/null 2>&1 || true
    command -v litemiyu >/dev/null 2>&1 && litemiyu shellhook install --shell fish --replace >/dev/null 2>&1 || true
    command -v rime-llm-config >/dev/null 2>&1 && rime-llm-config init </dev/null >/dev/null 2>&1 || true
fi

# Firefox 深色极简主页注入（自动适配 ~/.config/mozilla 与 ~/.mozilla，跳过 $HOME 外未备份 profile）
while IFS= read -r prof; do
    if [ -d "$prof" ] && is_inside_home "$prof"; then
        mkdir -p "$prof/chrome"
        prepare_deploy_target "$prof/user.js"
        prepare_deploy_target "$prof/chrome/userChrome.css"
        prepare_deploy_target "$prof/chrome/userContent.css"
        cp -f "$DOTS/firefox/user.js" "$prof/user.js"
        cp -f "$DOTS/firefox/chrome/userChrome.css" "$prof/chrome/userChrome.css"
        cp -f "$DOTS/firefox/chrome/userContent.css" "$prof/chrome/userContent.css"
        echo "  -> 已配置 Firefox 深色极简: $prof"
    fi
done < <(collect_ff_profiles)

# 5. 运行多电脑 & 多分辨率自适应引擎
echo "[5/6] 执行硬件与分辨率自适应配置..."
python3 "$REPO_ROOT/scripts/detect-and-adapt.py" \
    --target-home "$HOME" \
    --profile "$PROFILE" \
    --gpu-tier "$GPU_TIER" \
    --display-mode "$DISPLAY_MODE"

# 6. 动态配色重载与配置校验
echo "[6/6] 生成深色动态终端配色并校验 Niri 配置..."
"$HOME/.config/niri/scripts/mandara-theme-reload" --sync || true
if command -v niri >/dev/null 2>&1; then
    niri validate -c "$HOME/.config/niri/config.kdl"
fi
if [[ -z "${AETHER_NO_SIGNAL:-}" ]] && [ -n "${WAYLAND_DISPLAY:-}" ] && command -v fcitx5 >/dev/null 2>&1; then
    pgrep -x fcitx5 >/dev/null 2>&1 || systemctl --user start app-org.fcitx.Fcitx5@autostart.service 2>/dev/null || (nohup fcitx5 -d >/dev/null 2>&1 &)
fi
if command -v mandara >/dev/null 2>&1 && pgrep -x mandara >/dev/null 2>&1; then
    mandara msg compositor sync 2>/dev/null || true
    mandara setup --check 2>/dev/null || true
fi

echo ""
echo "[DONE] 安装完成！备份位置：$BACKUP_DIR"
echo "       如需回滚，随时运行: ./uninstall-rollback.sh"
echo "       建议注销并重新登录 Niri 会话使所有环境变量与深色主题完全生效。"

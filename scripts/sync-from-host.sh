#!/usr/bin/env bash
# sync-from-host.sh — 从当前本机同步最新美化配置到本仓库，并自动脱敏所有本机私有路径/硬件信息
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOTS="$REPO_ROOT/dotfiles"
ASSETS="$REPO_ROOT/assets"
HOST_HOME="$HOME"

echo ">>> 同步来源: $HOST_HOME"
echo ">>> 目标仓库: $REPO_ROOT"

mkdir -p \
    "$DOTS/config/niri/cfg" \
    "$DOTS/config/niri/scripts" \
    "$DOTS/config/mandara" \
    "$DOTS/config/kitty/themes" \
    "$DOTS/config/fastfetch" \
    "$DOTS/config/yazi" \
    "$DOTS/config/btop/themes" \
    "$DOTS/config/cava/themes" \
    "$DOTS/config/fontconfig" \
    "$DOTS/config/gtk-3.0" \
    "$DOTS/config/gtk-4.0" \
    "$DOTS/config/skwir" \
    "$DOTS/config/xdg-desktop-portal" \
    "$DOTS/config/fish/conf.d" \
    "$DOTS/local-bin" \
    "$DOTS/firefox/chrome" \
    "$ASSETS/wallpapers" \
    "$ASSETS/screenshots"

# 1. Niri config.kdl.tmpl & cfg/*.kdl
sed "s|$HOST_HOME|__HOME__|g" "$HOST_HOME/.config/niri/config.kdl" > "$DOTS/config/niri/config.kdl.tmpl"

for kdl in animation autostart blur custom__custom__ env input layout rules; do
    if [ -f "$HOST_HOME/.config/niri/cfg/${kdl}.kdl" ]; then
        sed "s|$HOST_HOME|__HOME__|g" "$HOST_HOME/.config/niri/cfg/${kdl}.kdl" > "$DOTS/config/niri/cfg/${kdl}.kdl"
    fi
done

# display.kdl 保持通用无硬件硬编码模板（强制 scale 1.0 原生像素标准）
cat > "$DOTS/config/niri/cfg/display.kdl" <<'KDL'
// 显示器输出配置 — 强制原生标准: scale 1.0（所有显示器保持 1.0，严禁修改逻辑缩放）
// 分辨率适配完全由 detect-and-adapt.py 通过 UI 组件尺寸、字号与间距自动完成。
KDL

# keybinds.kdl.tmpl（将绝对路径与 ~/ 统一转为 __HOME__/）
sed -e "s|$HOST_HOME|__HOME__|g" -e 's|"~/|"__HOME__/|g' \
    "$HOST_HOME/.config/niri/cfg/keybinds.kdl" > "$DOTS/config/niri/cfg/keybinds.kdl.tmpl"

# 2. Niri scripts
for s in mandara-theme-reload niri-binds niri-corner-minimize niri-force-kill-window niri-pick; do
    if [ -f "$HOST_HOME/.config/niri/scripts/$s" ]; then
        cp -f "$HOST_HOME/.config/niri/scripts/$s" "$DOTS/config/niri/scripts/$s"
        chmod +x "$DOTS/config/niri/scripts/$s"
    fi
done

# 3. Mandara config.toml.tmpl（脱敏路径、壁纸、地理位置与本机显示器列表）
ACTIVE_WP=""
if command -v mandara >/dev/null 2>&1; then
    ACTIVE_WP=$(mandara msg --json wallpaper current 2>/dev/null | jq -r '.data.path // .data.global // .global // empty' || true)
fi
if [ -z "$ACTIVE_WP" ] || [ ! -f "$ACTIVE_WP" ]; then
    ACTIVE_WP=$(python3 - "$HOST_HOME/.config/mandara/config.toml" <<'PYWP'
import re, sys
from pathlib import Path
text = Path(sys.argv[1]).read_text(encoding="utf-8")
m = re.search(r'^path\s*=\s*"([^"]+)"$', text, flags=re.MULTILINE)
print(m.group(1) if m else "")
PYWP
)
fi
DEFAULT_WP_NAME="default-wallpaper.png"
if [ -n "$ACTIVE_WP" ] && [ -f "$ACTIVE_WP" ]; then
    WP_EXT="${ACTIVE_WP##*.}"
    WP_EXT="$(echo "$WP_EXT" | tr '[:upper:]' '[:lower:]')"
    DEFAULT_WP_NAME="default-wallpaper.${WP_EXT}"
fi

python3 - "$HOST_HOME/.config/mandara/config.toml" "$DOTS/config/mandara/config.toml.tmpl" "$HOST_HOME" "$DEFAULT_WP_NAME" <<'PY'
import re, sys
from pathlib import Path

src = Path(sys.argv[1]).read_text(encoding="utf-8")
dst = Path(sys.argv[2])
host_home = sys.argv[3]
default_wp_name = sys.argv[4]

# Replace home path
text = src.replace(host_home, "__HOME__")

# Replace default wallpaper path
text = re.sub(
    r'^path\s*=\s*"__HOME__/Pictures/Wallpapers/.*"$',
    f'path = "__HOME__/Pictures/Wallpapers/{default_wp_name}"',
    text,
    flags=re.MULTILINE,
)

# Sanitize [location] block so no personal coordinates/city are committed
def sanitize_location(m):
    return (
        "[location]\n"
        'shared = false\n'
        'mode = "auto"\n'
        "latitude = 0.0\n"
        "longitude = 0.0\n"
        'name = ""\n'
        'timezone = ""\n'
    )

text = re.sub(r"\[location\]\n(?:[^\[]*\n?)*", sanitize_location, text, count=1)

# Clear monitor-specific outputs arrays if any
text = re.sub(r"^outputs\s*=\s*\[[^\]]*\]$", "outputs = []", text, flags=re.MULTILINE)
text = re.sub(r"^monitors\s*=\s*\[[^\]]*\]$", "monitors = []", text, flags=re.MULTILINE)

dst.write_text(text, encoding="utf-8")
PY

# 4. Terminal & companion app configs
cp -f "$HOST_HOME/.config/kitty/kitty.conf" "$DOTS/config/kitty/kitty.conf"
cp -f "$HOST_HOME/.config/kitty/themes/mandara-dark.conf" "$DOTS/config/kitty/themes/mandara-dark.conf"
cp -f "$HOST_HOME/.config/starship.toml" "$DOTS/config/starship.toml"
cp -f "$HOST_HOME/.config/fastfetch/config.jsonc" "$DOTS/config/fastfetch/config.jsonc"
cp -f "$HOST_HOME/.config/yazi/theme.toml" "$DOTS/config/yazi/theme.toml"
cp -f "$HOST_HOME/.config/btop/btop.conf" "$DOTS/config/btop/btop.conf"
cp -f "$HOST_HOME/.config/btop/themes/mandara-dark.theme" "$DOTS/config/btop/themes/mandara-dark.theme"
cp -f "$HOST_HOME/.config/cava/config" "$DOTS/config/cava/config"
cp -f "$HOST_HOME/.config/cava/themes/mandara-dark" "$DOTS/config/cava/themes/mandara-dark"
cp -f "$HOST_HOME/.config/fontconfig/fonts.conf" "$DOTS/config/fontconfig/fonts.conf"
cp -f "$HOST_HOME/.config/gtk-3.0/settings.ini" "$DOTS/config/gtk-3.0/settings.ini"
cp -f "$HOST_HOME/.config/gtk-4.0/settings.ini" "$DOTS/config/gtk-4.0/settings.ini"
cp -f "$HOST_HOME/.config/skwir/settings.toml" "$DOTS/config/skwir/settings.toml"
cp -f "$HOST_HOME/.config/xdg-desktop-portal/niri-portals.conf" "$DOTS/config/xdg-desktop-portal/niri-portals.conf"
cp -f "$HOST_HOME/.config/mimeapps.list" "$DOTS/config/mimeapps.list"

cp -f "$HOST_HOME/.local/bin/dark-fm" "$DOTS/local-bin/dark-fm"
chmod +x "$DOTS/local-bin/dark-fm"

# 5. Clean modular Fish snippet (no personal aliases or host-specific commands)
cat > "$DOTS/config/fish/conf.d/mandara-niri.fish" <<'FISH'
# Mandara + Niri 终端美化环境配置（深色动态粉彩 ANSI 配色 + 实用命令包装）
if status is-interactive
    set -g fish_greeting ""
    set -g fish_color_normal normal
    set -g fish_color_command brblue
    set -g fish_color_param brcyan
    set -g fish_color_quote brgreen
    set -g fish_color_redirection brmagenta
    set -g fish_color_error brred
    set -g fish_color_comment brblack
    set -g fish_color_autosuggestion brblack

    fish_add_path -g "$HOME/.local/bin"

    if command -q starship
        starship init fish | source
    end
    if command -q zoxide
        zoxide init fish --cmd cd | source
    end
    if command -q yazi
        function y
            set -l tmp (mktemp -t "yazi-cwd.XXXXXX")
            yazi $argv --cwd-file="$tmp"
            if read -z cwd < "$tmp"; and test -n "$cwd"; and test "$cwd" != "$PWD"
                builtin cd -- "$cwd"
            end
            rm -f -- "$tmp"
        end
    end
    if command -q bat
        function cat --wraps bat
            command bat --theme="base16" $argv
        end
    end
    if command -q eza
        function ls --wraps eza
            command eza --icons=auto $argv
        end
        function lt --wraps eza
            command eza --icons=auto --tree $argv
        end
        function la --wraps eza
            command eza -la --icons=auto $argv
        end
    end
end
FISH

# 6. Firefox dark minimalist files (from active profile in profiles.ini)
FF_INI="$HOST_HOME/.config/mozilla/firefox/profiles.ini"
if [ -f "$FF_INI" ]; then
    ACTIVE_REL=$(awk -F= '/^Path=/{print $2; exit}' "$FF_INI")
    ACTIVE_PROF="$HOST_HOME/.config/mozilla/firefox/$ACTIVE_REL"
    for f in user.js chrome/userChrome.css chrome/userContent.css; do
        if [ -f "$ACTIVE_PROF/$f" ]; then
            cp -f "$ACTIVE_PROF/$f" "$DOTS/firefox/$f"
        fi
    done
fi

# 7. Default wallpaper (动态同步当前正在使用的壁纸；preview screenshots 独立维护，不覆盖为旧图)
if [ -n "$ACTIVE_WP" ] && [ -f "$ACTIVE_WP" ]; then
    rm -f "$ASSETS"/wallpapers/default-*
    cp -f "$ACTIVE_WP" "$ASSETS/wallpapers/$DEFAULT_WP_NAME"
fi

echo "[OK] 同步与脱敏完成。"

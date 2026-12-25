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
    "$DOTS/config/niri-sidebar" \
    "$DOTS/config/mandara" \
    "$DOTS/config/kitty/themes" \
    "$DOTS/config/fastfetch" \
    "$DOTS/config/fuzzel" \
    "$DOTS/config/yazi" \
    "$DOTS/config/btop/themes" \
    "$DOTS/config/cava/themes" \
    "$DOTS/config/fontconfig" \
    "$DOTS/config/gtk-3.0" \
    "$DOTS/config/gtk-4.0" \
    "$DOTS/config/mpv" \
    "$DOTS/config/skwir" \
    "$DOTS/config/xdg-desktop-portal" \
    "$DOTS/config/fcitx5/conf" \
    "$DOTS/config/fish/conf.d" \
    "$DOTS/config/fish/functions" \
    "$DOTS/local-share/fcitx5/rime" \
    "$DOTS/local-share/applications" \
    "$DOTS/home" \
    "$DOTS/local-bin" \
    "$DOTS/firefox/chrome" \
    "$ASSETS/wallpapers" \
    "$ASSETS/screenshots"

safe_sed() {
    local dst="$1"
    local src="${@: -1}"
    local replace_tilde=false
    if [ "${2:-}" = "--tilde" ]; then
        replace_tilde=true
    fi
    if [ ! -f "$src" ]; then
        echo "[WARN] 跳过不存在的源文件: $src" >&2
        return 0
    fi
    python3 - "$src" "$dst" "$HOST_HOME" "$replace_tilde" <<'PYREP'
import sys
from pathlib import Path

src, dst, host_home, rep_tilde = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4] == "true"
text = src.read_text(encoding="utf-8").replace(host_home, "__HOME__")
if rep_tilde:
    text = text.replace('"~/', '"__HOME__/')
dst.parent.mkdir(parents=True, exist_ok=True)
tmp = dst.with_suffix(dst.suffix + ".tmp")
tmp.write_text(text, encoding="utf-8")
tmp.replace(dst)
PYREP
}

# 1. Niri config.kdl.tmpl & cfg/*.kdl
safe_sed "$DOTS/config/niri/config.kdl.tmpl" "$HOST_HOME/.config/niri/config.kdl"

for kdl in animation autostart blur custom__custom__ env input layout rules supertab; do
    if [ -f "$HOST_HOME/.config/niri/cfg/${kdl}.kdl" ]; then
        safe_sed "$DOTS/config/niri/cfg/${kdl}.kdl" "$HOST_HOME/.config/niri/cfg/${kdl}.kdl"
    fi
done

# display.kdl 保持通用无硬件硬编码模板（强制 scale 1.0 原生像素标准）
cat > "$DOTS/config/niri/cfg/display.kdl" <<'KDL'
// 显示器输出配置 — 强制原生标准: scale 1.0（所有显示器保持 1.0，严禁修改逻辑缩放）
// 分辨率适配完全由 detect-and-adapt.py 通过 UI 组件尺寸、字号与间距自动完成。
KDL

# keybinds.kdl.tmpl（将绝对路径与 ~/ 统一转为 __HOME__/）
safe_sed "$DOTS/config/niri/cfg/keybinds.kdl.tmpl" --tilde "$HOST_HOME/.config/niri/cfg/keybinds.kdl"

# 2. Niri scripts
for s in mandara-theme-reload niri-binds niri-corner-minimize niri-force-kill-window niri-pick; do
    if [ -f "$HOST_HOME/.config/niri/scripts/$s" ]; then
        cp -f "$HOST_HOME/.config/niri/scripts/$s" "$DOTS/config/niri/scripts/$s"
        chmod +x "$DOTS/config/niri/scripts/$s"
    fi
done

# 3. Mandara config.toml.tmpl（脱敏路径、壁纸、地理位置与本机显示器列表）
ACTIVE_WP=""
if [ -f "$HOST_HOME/.config/mandara/config.toml" ]; then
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
fi
DEFAULT_WP_NAME="default-wallpaper.png"
if [ -n "$ACTIVE_WP" ] && [ -f "$ACTIVE_WP" ]; then
    WP_EXT="${ACTIVE_WP##*.}"
    WP_EXT="$(echo "$WP_EXT" | tr '[:upper:]' '[:lower:]')"
    DEFAULT_WP_NAME="default-wallpaper.${WP_EXT}"
fi

if [ -f "$HOST_HOME/.config/mandara/config.toml" ]; then
python3 - "$HOST_HOME/.config/mandara/config.toml" "$DOTS/config/mandara/config.toml.tmpl" "$HOST_HOME" "$DEFAULT_WP_NAME" <<'PY'
import re, sys, tomllib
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

# Sanitize [location] block line-by-line so no personal coordinates/city are committed
loc_lines = [
    "[location]\n",
    "shared = false\n",
    'mode = "auto"\n',
    "latitude = 0.0\n",
    "longitude = 0.0\n",
    'name = ""\n',
    'timezone = ""\n',
    "\n",
]
lines = text.splitlines(keepends=True)
start_idx = next((i for i, ln in enumerate(lines) if re.match(r"^\s*\[location\]\s*(?:#.*)?$", ln)), None)
if start_idx is not None:
    end_idx = len(lines)
    for j in range(start_idx + 1, len(lines)):
        if re.match(r"^\s*\[", lines[j]):
            end_idx = j
            break
    lines = lines[:start_idx] + loc_lines + lines[end_idx:]
    text = "".join(lines)

# Clear monitor-specific outputs arrays if any
text = re.sub(r"^outputs\s*=\s*\[[^\]]*\]$", "outputs = []", text, flags=re.MULTILINE)
text = re.sub(r"^monitors\s*=\s*\[[^\]]*\]$", "monitors = []", text, flags=re.MULTILINE)

# Validate TOML before atomic replace
tomllib.loads(text.replace("__HOME__", "/home/test"))

dst.parent.mkdir(parents=True, exist_ok=True)
tmp_dst = dst.with_suffix(dst.suffix + ".tmp")
tmp_dst.write_text(text, encoding="utf-8")
tmp_dst.replace(dst)
PY
else
    echo "[WARN] 跳过不存在的源文件: $HOST_HOME/.config/mandara/config.toml" >&2
fi

# 4. Terminal & companion app configs
sync_optional_file() {
    local src="$1" dst="$2"
    if [ -f "$src" ]; then
        cp -f "$src" "$dst"
    else
        echo "[WARN] 跳过不存在的源文件: $src" >&2
    fi
}

sync_optional_file "$HOST_HOME/.config/kitty/kitty.conf" "$DOTS/config/kitty/kitty.conf"
sync_optional_file "$HOST_HOME/.config/kitty/themes/mandara-dark.conf" "$DOTS/config/kitty/themes/mandara-dark.conf"
sync_optional_file "$HOST_HOME/.config/starship.toml" "$DOTS/config/starship.toml"
sync_optional_file "$HOST_HOME/.config/fastfetch/config.jsonc" "$DOTS/config/fastfetch/config.jsonc"
sync_optional_file "$HOST_HOME/.config/fuzzel/fuzzel.ini" "$DOTS/config/fuzzel/fuzzel.ini"
sync_optional_file "$HOST_HOME/.config/niri-sidebar/config.toml" "$DOTS/config/niri-sidebar/config.toml"
sync_optional_file "$HOST_HOME/.config/mpv/config" "$DOTS/config/mpv/config"
sync_optional_file "$HOST_HOME/.config/qq-flags.conf" "$DOTS/config/qq-flags.conf"
sync_optional_file "$HOST_HOME/.config/xdg-terminals.list" "$DOTS/config/xdg-terminals.list"
sync_optional_file "$HOST_HOME/.config/fcitx5/profile" "$DOTS/config/fcitx5/profile"
sync_optional_file "$HOST_HOME/.config/fcitx5/config" "$DOTS/config/fcitx5/config"
sync_optional_file "$HOST_HOME/.config/fcitx5/conf/classicui.conf" "$DOTS/config/fcitx5/conf/classicui.conf"
sync_optional_file "$HOST_HOME/.config/fcitx5/conf/punctuation.conf" "$DOTS/config/fcitx5/conf/punctuation.conf"
sync_optional_file "$HOST_HOME/.config/fcitx5/conf/chttrans.conf" "$DOTS/config/fcitx5/conf/chttrans.conf"
sync_optional_file "$HOST_HOME/.local/share/fcitx5/rime/default.custom.yaml" "$DOTS/local-share/fcitx5/rime/default.custom.yaml"
sync_optional_file "$HOST_HOME/.config/fish/conf.d/shorin-extras.fish" "$DOTS/config/fish/conf.d/shorin-extras.fish"
sync_optional_file "$HOST_HOME/.config/fish/functions/f.fish" "$DOTS/config/fish/functions/f.fish"
sync_optional_file "$HOST_HOME/.config/fish/functions/fwatch.fish" "$DOTS/config/fish/functions/fwatch.fish"
sync_optional_file "$HOST_HOME/.config/fish/functions/apt.fish" "$DOTS/config/fish/functions/apt.fish"
sync_optional_file "$HOST_HOME/.vimrc" "$DOTS/home/.vimrc"
sync_optional_file "$HOST_HOME/.gtkrc-2.0" "$DOTS/home/.gtkrc-2.0"
sync_optional_file "$HOST_HOME/.config/yazi/theme.toml" "$DOTS/config/yazi/theme.toml"
sync_optional_file "$HOST_HOME/.config/btop/btop.conf" "$DOTS/config/btop/btop.conf"
sync_optional_file "$HOST_HOME/.config/btop/themes/mandara-dark.theme" "$DOTS/config/btop/themes/mandara-dark.theme"
sync_optional_file "$HOST_HOME/.config/cava/config" "$DOTS/config/cava/config"
sync_optional_file "$HOST_HOME/.config/cava/themes/mandara-dark" "$DOTS/config/cava/themes/mandara-dark"
sync_optional_file "$HOST_HOME/.config/fontconfig/fonts.conf" "$DOTS/config/fontconfig/fonts.conf"
sync_optional_file "$HOST_HOME/.config/gtk-3.0/settings.ini" "$DOTS/config/gtk-3.0/settings.ini"
sync_optional_file "$HOST_HOME/.config/gtk-4.0/settings.ini" "$DOTS/config/gtk-4.0/settings.ini"
sync_optional_file "$HOST_HOME/.config/skwir/settings.toml" "$DOTS/config/skwir/settings.toml"
sync_optional_file "$HOST_HOME/.config/xdg-desktop-portal/niri-portals.conf" "$DOTS/config/xdg-desktop-portal/niri-portals.conf"

# 仅同步 Skwir 相关 [Default Applications]，避免把个人浏览器/宿主专用 handler 带入仓库
if [ -f "$HOST_HOME/.config/mimeapps.list" ]; then
    python3 - "$HOST_HOME/.config/mimeapps.list" "$DOTS/config/mimeapps.list" <<'PYMIME'
import configparser, sys
from pathlib import Path

src_path, dst_path = Path(sys.argv[1]), Path(sys.argv[2])
src = configparser.ConfigParser(interpolation=None, strict=False)
src.optionxform = str
src.read(src_path, encoding="utf-8")

out = configparser.ConfigParser(interpolation=None)
out.optionxform = str
out.add_section("Default Applications")
if src.has_section("Default Applications"):
    for key, val in src.items("Default Applications"):
        if "skwir" in val.lower():
            out.set("Default Applications", key, val)

if out.options("Default Applications"):
    tmp = dst_path.with_suffix(".tmp")
    with tmp.open("w", encoding="utf-8") as fh:
        out.write(fh, space_around_delimiters=False)
    tmp.replace(dst_path)
PYMIME
fi

for lb in dark-fm random-anime-wallpaper-mandara batch-download-wallpapers organize-wallpapers paste-clipboard-image wl-longshot-accent; do
    if [ -f "$HOST_HOME/.local/bin/$lb" ]; then
        cp -f "$HOST_HOME/.local/bin/$lb" "$DOTS/local-bin/$lb"
        chmod +x "$DOTS/local-bin/$lb"
    fi
done
if [ -f "$HOST_HOME/.local/share/applications/wl-longshot.desktop" ]; then
    safe_sed "$DOTS/local-share/applications/wl-longshot.desktop.tmpl" "$HOST_HOME/.local/share/applications/wl-longshot.desktop"
fi
if [ -f /etc/firefox/policies/policies.json ]; then
    cp -f /etc/firefox/policies/policies.json "$DOTS/firefox/policies.json"
fi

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

# 6. Firefox dark minimalist files (from active profile in ~/.config/mozilla/firefox or ~/.mozilla/firefox)
for FF_ROOT in "$HOST_HOME/.config/mozilla/firefox" "$HOST_HOME/.mozilla/firefox"; do
    FF_INI="$FF_ROOT/profiles.ini"
    if [ -f "$FF_INI" ]; then
        ACTIVE_PROF=$(awk '
            { sub(/\r$/, "") }
            /^\[/ {
                if (in_prof && path != "") { print (is_rel == "0" ? path : root "/" path); exit }
                in_prof = ($0 ~ /^\[Profile/) ? 1 : 0
                path = ""
                is_rel = "1"
                next
            }
            in_prof && /^Path=/ { path = substr($0, 6) }
            in_prof && /^IsRelative=/ { is_rel = substr($0, 12) }
            END { if (in_prof && path != "") print (is_rel == "0" ? path : root "/" path) }
        ' root="$FF_ROOT" "$FF_INI")
        if [ -n "$ACTIVE_PROF" ] && [ -d "$ACTIVE_PROF" ]; then
            for f in user.js chrome/userChrome.css chrome/userContent.css; do
                if [ -f "$ACTIVE_PROF/$f" ]; then
                    cp -f "$ACTIVE_PROF/$f" "$DOTS/firefox/$f"
                fi
            done
            break
        fi
    fi
done

# 7. Default wallpaper (动态同步当前正在使用的壁纸；preview screenshots 独立维护，不覆盖为旧图)
if [ -n "$ACTIVE_WP" ] && [ -f "$ACTIVE_WP" ]; then
    rm -f "$ASSETS"/wallpapers/default-*
    cp -f "$ACTIVE_WP" "$ASSETS/wallpapers/$DEFAULT_WP_NAME"
fi

echo "[OK] 同步与脱敏完成。"

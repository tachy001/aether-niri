#!/usr/bin/env python3
"""detect-and-adapt.py — Auto-detect display resolution, multi-monitor layout,
GPU/CPU tier, and installed desktop apps to adapt Aether Niri (Mandara + Niri).

MANDATORY STANDARD: Wayland output scale is unconditionally locked to 1.0 on ALL
machines and ALL monitors. Resolution adaptation is performed strictly via UI
component dimensions, fonts, icons, and gaps.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
from pathlib import Path

PROFILES = {
    "compact-768p": {
        "bar_h": 30.0,
        "bar_text": 0.92,
        "bar_icon": 0.90,
        "bar_edge": 6.0,
        "bar_pad": 7.0,
        "bar_space": 3.0,
        "dock_icon": 34.0,
        "dock_magnify": 1.32,
        "dock_pad": 4.0,
        "dock_space": 4.0,
        "dock_margin": 4.0,
        "dock_radius": 14.0,
        "typo_scale": 0.92,
        "gaps": 8,
        "clock_scale": 0.82,
        "fetch_scale": 0.80,
        "beacon_w": 500.0,
        "sidebar_w": 330.0,
        "notif_w": 330.0,
        "notif_scale": 0.92,
        "osd_scale": 0.92,
        "panel_scale": 0.90,
        "kitty_font": 9.25,
        "gtk_font_pt": 10,
        "sidebar_w_px": 300,
        "sidebar_h_px": 200,
        "sidebar_gap": 8,
        "sidebar_top": 44,
        "sidebar_bottom": 56,
    },
    "fhd-1080p": {
        "bar_h": 34.0,
        "bar_text": 1.0,
        "bar_icon": 1.0,
        "bar_edge": 8.0,
        "bar_pad": 9.0,
        "bar_space": 4.0,
        "dock_icon": 44.0,
        "dock_magnify": 1.38,
        "dock_pad": 6.0,
        "dock_space": 6.0,
        "dock_margin": 6.0,
        "dock_radius": 18.0,
        "typo_scale": 1.0,
        "gaps": 12,
        "clock_scale": 1.0,
        "fetch_scale": 0.95,
        "beacon_w": 600.0,
        "sidebar_w": 380.0,
        "notif_w": 370.0,
        "notif_scale": 1.0,
        "osd_scale": 1.0,
        "panel_scale": 1.0,
        "kitty_font": 11.0,
        "gtk_font_pt": 10,
        "sidebar_w_px": 360,
        "sidebar_h_px": 250,
        "sidebar_gap": 10,
        "sidebar_top": 52,
        "sidebar_bottom": 68,
    },
    "qhd-1440p": {
        "bar_h": 40.0,
        "bar_text": 1.12,
        "bar_icon": 1.12,
        "bar_edge": 10.0,
        "bar_pad": 11.0,
        "bar_space": 5.0,
        "dock_icon": 52.0,
        "dock_magnify": 1.40,
        "dock_pad": 7.0,
        "dock_space": 7.0,
        "dock_margin": 8.0,
        "dock_radius": 20.0,
        "typo_scale": 1.18,
        "gaps": 14,
        "clock_scale": 1.16,
        "fetch_scale": 1.10,
        "beacon_w": 700.0,
        "sidebar_w": 430.0,
        "notif_w": 420.0,
        "notif_scale": 1.14,
        "osd_scale": 1.14,
        "panel_scale": 1.12,
        "kitty_font": 10.0,
        "gtk_font_pt": 12,
        "sidebar_w_px": 420,
        "sidebar_h_px": 276,
        "sidebar_gap": 12,
        "sidebar_top": 60,
        "sidebar_bottom": 80,
    },
    "uhd-4k": {
        "bar_h": 52.0,
        "bar_text": 1.38,
        "bar_icon": 1.35,
        "bar_edge": 14.0,
        "bar_pad": 14.0,
        "bar_space": 7.0,
        "dock_icon": 68.0,
        "dock_magnify": 1.42,
        "dock_pad": 9.0,
        "dock_space": 8.0,
        "dock_margin": 12.0,
        "dock_radius": 24.0,
        "typo_scale": 1.45,
        "gaps": 20,
        "clock_scale": 1.45,
        "fetch_scale": 1.35,
        "beacon_w": 880.0,
        "sidebar_w": 520.0,
        "notif_w": 500.0,
        "notif_scale": 1.38,
        "osd_scale": 1.38,
        "panel_scale": 1.32,
        "kitty_font": 15.0,
        "gtk_font_pt": 14,
        "sidebar_w_px": 540,
        "sidebar_h_px": 380,
        "sidebar_gap": 16,
        "sidebar_top": 76,
        "sidebar_bottom": 104,
    },
}

DOCK_CANDIDATES = [
    "org.skwir.skwir",
    "org.gnome.Nautilus",
    "thunar",
    "firefox",
    "chromium",
    "google-chrome",
    "zen-browser",
    "kitty",
    "com.mitchellh.ghostty",
    "Alacritty",
    "com.microsoft.VSCode",
    "code",
    "dev.zed.Zed",
    "linuxqq-wayland-fix",
    "qq",
    "wechat",
    "org.telegram.desktop",
    "vesktop",
    "discord",
    "steam",
    "heroic",
    "lx-music-desktop",
    "spotify",
    "io.github.Predidit.Kazumi",
    "mpv",
    "com.follow.clash",
    "localsend",
    "lceda-pro",
    "com.obsproject.Studio",
    "bazaar",
    "antigravity-app",
    "org.mandara.studio",
]


_TRANSFORM_MAP = {
    "normal": "normal",
    "90": "90",
    "_90": "90",
    "180": "180",
    "_180": "180",
    "270": "270",
    "_270": "270",
    "flipped": "flipped",
    "flipped90": "flipped-90",
    "flipped_90": "flipped-90",
    "flipped-90": "flipped-90",
    "flipped180": "flipped-180",
    "flipped_180": "flipped-180",
    "flipped-180": "flipped-180",
    "flipped270": "flipped-270",
    "flipped_270": "flipped-270",
    "flipped-270": "flipped-270",
}


def normalize_niri_transform(raw: str | None) -> str:
    if not raw:
        return "normal"
    return _TRANSFORM_MAP.get(str(raw).strip().lower(), "normal")


def detect_outputs():
    """Return list of dicts: {name, width, height, logical_width, logical_height, refresh_hz, scale, transform} (scale always 1.0)."""
    outputs = []
    if shutil.which("niri") and os.environ.get("WAYLAND_DISPLAY"):
        try:
            raw = subprocess.check_output(["niri", "msg", "--json", "outputs"], text=True, stderr=subprocess.DEVNULL)
            data = json.loads(raw)
            focused_name = None
            try:
                f_raw = subprocess.check_output(["niri", "msg", "--json", "focused-output"], text=True, stderr=subprocess.DEVNULL)
                f_data = json.loads(f_raw)
                if isinstance(f_data, dict):
                    focused_name = f_data.get("name")
            except Exception:
                pass
            for name in sorted(data):
                info = data[name]
                if not isinstance(info, dict):
                    continue
                current_mode_idx = info.get("current_mode")
                logical = info.get("logical")
                modes = info.get("modes") or []
                if current_mode_idx is None or logical is None or not modes:
                    continue
                if isinstance(current_mode_idx, int) and 0 <= current_mode_idx < len(modes):
                    active = modes[current_mode_idx]
                    w, h = int(active["width"]), int(active["height"])
                    rr = active["refresh_rate"]
                    hz = rr / 1000.0 if rr > 1000 else float(rr)
                else:
                    w = int(logical.get("width", 1920))
                    h = int(logical.get("height", 1080))
                    hz = 60.0
                transform = normalize_niri_transform(logical.get("transform"))
                is_rotated = transform in ("90", "270", "flipped-90", "flipped-270")
                logical_w = h if is_rotated else w
                logical_h = w if is_rotated else h
                outputs.append({
                    "name": name,
                    "width": w,
                    "height": h,
                    "logical_width": logical_w,
                    "logical_height": logical_h,
                    "refresh_hz": hz,
                    "scale": 1.0,
                    "transform": transform,
                })
            if focused_name and len(outputs) > 1:
                outputs.sort(key=lambda o: 0 if o["name"] == focused_name else 1)
        except Exception:
            pass

    if not outputs:
        drm = Path("/sys/class/drm")
        if drm.is_dir():
            enabled_conns = []
            connected_conns = []
            for conn in sorted(drm.glob("card*-*")):
                status_file = conn / "status"
                modes_file = conn / "modes"
                if not (status_file.is_file() and modes_file.is_file()):
                    continue
                try:
                    if status_file.read_text(encoding="utf-8").strip() != "connected":
                        continue
                    mode_lines = [ln.strip() for ln in modes_file.read_text(encoding="utf-8").splitlines() if ln.strip()]
                    if not mode_lines:
                        continue
                    m = re.match(r"^(\d+)x(\d+)", mode_lines[0])
                    if not m:
                        continue
                    name = re.sub(r"^card\d+-", "", conn.name)
                    w, h = int(m.group(1)), int(m.group(2))
                    entry = {
                        "name": name,
                        "width": w,
                        "height": h,
                        "logical_width": w,
                        "logical_height": h,
                        "refresh_hz": 60.0,
                        "scale": 1.0,
                        "transform": "normal",
                    }
                    connected_conns.append(entry)
                    enabled_file = conn / "enabled"
                    if enabled_file.is_file() and enabled_file.read_text(encoding="utf-8").strip() == "enabled":
                        enabled_conns.append(entry)
                except Exception:
                    continue
            outputs = enabled_conns if enabled_conns else connected_conns

    if not outputs:
        outputs.append({
            "name": "FALLBACK",
            "width": 1920,
            "height": 1080,
            "logical_width": 1920,
            "logical_height": 1080,
            "refresh_hz": 60.0,
            "scale": 1.0,
            "transform": "normal",
        })
    return outputs


def pick_profile(height: int) -> str:
    if height <= 820:
        return "compact-768p"
    if height <= 1150:
        return "fhd-1080p"
    if height <= 1650:
        return "qhd-1440p"
    return "uhd-4k"


def detect_gpu_tier() -> str:
    import sys
    cpus = os.cpu_count() or 2
    if cpus <= 2:
        return "low"
    legacy_re = re.compile(
        r"(2nd Generation|3rd Generation|4th Generation|HD Graphics 2000|HD Graphics 3000|HD Graphics 4000|Sandy Bridge|Ivy Bridge|i[357]-[234]\d{3})",
        re.I,
    )
    if shutil.which("lspci"):
        try:
            out = subprocess.check_output(["lspci"], text=True, stderr=subprocess.DEVNULL)
            if legacy_re.search(out):
                return "low"
            return "high"
        except Exception:
            pass
    cpuinfo = Path("/proc/cpuinfo")
    if cpuinfo.is_file():
        try:
            if legacy_re.search(cpuinfo.read_text(encoding="utf-8", errors="ignore")):
                return "low"
        except Exception:
            pass
    else:
        print("[WARN] detect-and-adapt: lspci unavailable; defaulting gpu_tier to 'high' (install pciutils or pass --gpu-tier low).", file=sys.stderr)
    return "high"


DOCK_EXCLUSIVE_GROUPS = (
    frozenset({"org.skwir.skwir", "org.gnome.Nautilus", "thunar"}),
    frozenset({"linuxqq-wayland-fix", "qq"}),
)


def _is_desktop_hidden(desktop_path: Path) -> bool:
    """Return True if NoDisplay=true or Hidden=true inside [Desktop Entry] only."""
    in_entry = False
    try:
        lines = desktop_path.read_text(encoding="utf-8", errors="ignore").splitlines()
    except OSError:
        return False
    for raw in lines:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            if in_entry:
                break
            in_entry = line == "[Desktop Entry]"
            continue
        if in_entry and "=" in line:
            key, val = line.split("=", 1)
            if key.strip() in ("NoDisplay", "Hidden") and val.strip().lower() == "true":
                return True
    return False


def detect_dock_apps(target_home: Path):
    visible: dict[str, bool] = {}
    search_dirs = [
        Path("/usr/share/applications"),
        Path("/usr/local/share/applications"),
        target_home / ".local/share/applications",
    ]
    for d in search_dirs:
        if not d.is_dir():
            continue
        for f in d.glob("*.desktop"):
            visible[f.stem] = not _is_desktop_hidden(f)
    pins = ["@launcher"]
    used_groups: set[int] = set()
    for app_id in DOCK_CANDIDATES:
        if not visible.get(app_id, False) or app_id in pins:
            continue
        group_idx = next((i for i, grp in enumerate(DOCK_EXCLUSIVE_GROUPS) if app_id in grp), None)
        if group_idx is not None:
            if group_idx in used_groups:
                continue
            used_groups.add(group_idx)
        pins.append(app_id)
        if len(pins) >= 15:
            break
    return pins


def _scan_line_state(line: str, bracket_depth: int, multiline_quote: str | None) -> tuple[int, str | None]:
    """Update bracket depth and triple-quoted string state across a single TOML line."""
    i = 0
    n = len(line)
    in_str = None
    while i < n:
        ch = line[i]
        if multiline_quote is not None:
            if multiline_quote == '"""' and ch == "\\":
                i += 2
                continue
            if line[i:i + 3] == multiline_quote:
                multiline_quote = None
                i += 3
                continue
            i += 1
            continue
        if in_str is not None:
            if ch == "\\" and in_str == '"':
                i += 2
                continue
            if ch == in_str:
                in_str = None
            i += 1
            continue
        if ch == "#":
            break
        if line[i:i + 3] in ('"""', "'''"):
            multiline_quote = line[i:i + 3]
            i += 3
            continue
        if ch in ('"', "'"):
            in_str = ch
        elif ch == "[":
            bracket_depth += 1
        elif ch == "]":
            bracket_depth -= 1
        i += 1
    return max(0, bracket_depth), multiline_quote


def _bracket_delta(line: str) -> int:
    """Return net square-bracket depth change outside strings and comments."""
    depth, _ = _scan_line_state(line, 0, None)
    return depth


def _strip_toml_comment(line: str) -> str:
    in_str = None
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if in_str is not None:
            if ch == "\\" and in_str == '"':
                i += 2
                continue
            if ch == in_str:
                in_str = None
        else:
            if ch == "#":
                return line[:i]
            if ch in ('"', "'"):
                in_str = ch
        i += 1
    return line


def _parse_table_header(line: str) -> tuple[str, str] | None:
    """Parse a TOML `[table]` or `[[array.of.tables]]` header, supporting quoted keys."""
    stripped = _strip_toml_comment(line).strip()
    if stripped.startswith("[[") and stripped.endswith("]]"):
        name = stripped[2:-2].strip()
        if name:
            return "[[", name
    elif stripped.startswith("[") and stripped.endswith("]"):
        name = stripped[1:-1].strip()
        if name:
            return "[", name
    return None


def _find_section_bounds(lines: list[str], section: str) -> tuple[int, int] | None:
    """Return (header_index, end_index_exclusive) for exact `[section]`."""
    start = None
    depth = 0
    ml_quote: str | None = None
    for idx, line in enumerate(lines):
        if depth == 0 and ml_quote is None:
            hdr = _parse_table_header(line)
            if hdr is not None:
                kind, name = hdr
                if start is None:
                    if kind == "[" and name == section:
                        start = idx
                        continue
                else:
                    return start, idx
        depth, ml_quote = _scan_line_state(line, depth, ml_quote)
    if start is not None:
        return start, len(lines)
    return None


def _replace_key_in_lines(lines: list[str], start: int, end: int, key: str, value_str: str) -> list[str]:
    """Replace single- or multi-line `key = ...` inside lines[start:end], or insert if missing."""
    key_re = re.compile(rf"^(\s*{re.escape(key)}\s*=\s*)(.*)$")
    depth = 0
    ml_quote: str | None = None
    for idx in range(start + 1, end):
        line = lines[idx]
        if depth == 0 and ml_quote is None:
            m = key_re.match(line)
            if m:
                prefix = m.group(1)
                rhs = m.group(2)
                val_end = idx + 1
                vdepth, vml = _scan_line_state(rhs, 0, None)
                while (vdepth > 0 or vml is not None) and val_end < end:
                    vdepth, vml = _scan_line_state(lines[val_end], vdepth, vml)
                    val_end += 1
                newline = "\n" if lines[val_end - 1].endswith("\n") else ""
                replacement = [f"{prefix}{value_str}{newline}"]
                return lines[:idx] + replacement + lines[val_end:]
        depth, ml_quote = _scan_line_state(line, depth, ml_quote)

    insert_at = end
    while insert_at > start + 1 and lines[insert_at - 1].strip() == "":
        insert_at -= 1
    return lines[:insert_at] + [f"{key} = {value_str}\n"] + lines[insert_at:]


def replace_toml_section_key(text: str, section: str, key: str, value_str: str) -> str:
    """Replace `key = ...` inside exact `[section]` header using linear line scanning."""
    lines = text.splitlines(keepends=True)
    bounds = _find_section_bounds(lines, section)
    if bounds is None:
        return text
    new_lines = _replace_key_in_lines(lines, bounds[0], bounds[1], key, value_str)
    return "".join(new_lines)


def replace_widget_scale(text: str, widget_id: str, new_scale: float) -> str:
    """Update `scale` inside `[desktop.widgets.items.place]` for the matching widget id."""
    lines = text.splitlines(keepends=True)
    n = len(lines)
    i = 0
    depth = 0
    ml_quote: str | None = None
    id_re = re.compile(rf'^\s*id\s*=\s*"{re.escape(widget_id)}"\s*(?:#.*)?$')
    while i < n:
        if depth == 0 and ml_quote is None:
            hdr = _parse_table_header(lines[i])
            if hdr == ("[[", "desktop.widgets.items"):
                item_end = n
                j_depth = 0
                j_ml: str | None = None
                for j in range(i + 1, n):
                    if j_depth == 0 and j_ml is None:
                        hdr_j = _parse_table_header(lines[j])
                        if hdr_j == ("[[", "desktop.widgets.items"):
                            item_end = j
                            break
                    j_depth, j_ml = _scan_line_state(lines[j], j_depth, j_ml)
                # Only match `id = "..."` in the top body of [[desktop.widgets.items]] before any sub-table
                top_end = item_end
                t_depth = 0
                t_ml: str | None = None
                for k in range(i + 1, item_end):
                    if t_depth == 0 and t_ml is None and _parse_table_header(lines[k]) is not None:
                        top_end = k
                        break
                    t_depth, t_ml = _scan_line_state(lines[k], t_depth, t_ml)
                matched_id = any(id_re.match(lines[k]) for k in range(i + 1, top_end))
                if matched_id:
                    place_start = None
                    place_end = item_end
                    k_depth = 0
                    k_ml: str | None = None
                    for k in range(i + 1, item_end):
                        if k_depth == 0 and k_ml is None:
                            hdr_k = _parse_table_header(lines[k])
                            if hdr_k is not None:
                                if place_start is None and hdr_k == ("[", "desktop.widgets.items.place"):
                                    place_start = k
                                elif place_start is not None:
                                    place_end = k
                                    break
                        k_depth, k_ml = _scan_line_state(lines[k], k_depth, k_ml)
                    if place_start is not None:
                        new_lines = _replace_key_in_lines(lines, place_start, place_end, "scale", str(new_scale))
                        return "".join(new_lines)
                i = item_end
                depth = 0
                ml_quote = None
                continue
        depth, ml_quote = _scan_line_state(lines[i], depth, ml_quote)
        i += 1
    return text


def update_gtk_font(ini_path: Path, pt: int):
    if not ini_path.is_file():
        return
    txt = ini_path.read_text(encoding="utf-8")
    if re.search(r"^gtk-font-name=", txt, re.MULTILINE):
        txt = re.sub(r"^gtk-font-name=.*$", f"gtk-font-name=Inter Medium {pt}", txt, flags=re.MULTILINE)
    else:
        txt = txt.rstrip() + f"\ngtk-font-name=Inter Medium {pt}\n"
    ini_path.write_text(txt, encoding="utf-8")


def main():
    ap = argparse.ArgumentParser(description="Auto-adapt Aether Niri dotfiles (mandatory scale 1.0)")
    ap.add_argument("--target-home", default=str(Path.home()))
    ap.add_argument("--profile", default="auto", choices=["auto", *PROFILES.keys()])
    ap.add_argument("--gpu-tier", default="auto", choices=["auto", "low", "high"])
    ap.add_argument("--display-mode", default="mandara", choices=["mandara", "static"])
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    target_home = Path(args.target_home).expanduser()
    outputs = detect_outputs()
    primary = outputs[0]
    logical_w = primary.get("logical_width", primary["width"])
    logical_h = primary.get("logical_height", primary["height"])
    panel_short_edge = min(primary["width"], primary["height"])
    profile_name = pick_profile(panel_short_edge) if args.profile == "auto" else args.profile
    gpu_tier = detect_gpu_tier() if args.gpu_tier == "auto" else args.gpu_tier
    p = PROFILES[profile_name]
    dock_pins = detect_dock_apps(target_home)

    print(f"[detect-and-adapt] Primary output: {primary['name']} {primary['width']}x{primary['height']}@{primary['refresh_hz']:.1f}Hz | MANDATORY scale 1.0 (logical {logical_w}x{logical_h})")
    print(f"[detect-and-adapt] Profile: {profile_name} | GPU tier: {gpu_tier} | Display mode: {args.display_mode}")
    print(f"[detect-and-adapt] Dock pinned ({len(dock_pins)}): {', '.join(dock_pins)}")
    print(f"[detect-and-adapt] Metrics: bar_h={p['bar_h']}, dock_icon={p['dock_icon']}, typo={p['typo_scale']}, gaps={p['gaps']}, kitty_font={p['kitty_font']}, gtk_font_pt={p['gtk_font_pt']}, blur_passes={'1' if gpu_tier == 'low' else '2'}")

    if args.dry_run:
        print("[detect-and-adapt] Dry run — no files written.")
        return

    # 1. Update mandara/config.toml
    mcfg = target_home / ".config/mandara/config.toml"
    if mcfg.is_file():
        t = mcfg.read_text(encoding="utf-8")
        t = replace_toml_section_key(t, "bars.main", "height", str(p["bar_h"]))
        t = replace_toml_section_key(t, "bars.main", "text_scale", str(p["bar_text"]))
        t = replace_toml_section_key(t, "bars.main", "icon_scale", str(p["bar_icon"]))
        t = replace_toml_section_key(t, "bars.main", "edge_gap", str(p["bar_edge"]))
        t = replace_toml_section_key(t, "bars.main", "chip_padding", str(p["bar_pad"]))
        t = replace_toml_section_key(t, "bars.main", "chip_spacing", str(p["bar_space"]))

        t = replace_toml_section_key(t, "dock", "icon_size", str(p["dock_icon"]))
        t = replace_toml_section_key(t, "dock", "magnify", str(p["dock_magnify"]))
        t = replace_toml_section_key(t, "dock", "padding", str(p["dock_pad"]))
        t = replace_toml_section_key(t, "dock", "spacing", str(p["dock_space"]))
        t = replace_toml_section_key(t, "dock", "margin", str(p["dock_margin"]))
        t = replace_toml_section_key(t, "dock", "radius", str(p["dock_radius"]))
        pins_toml = "[\n" + "".join(f'    "{x}",\n' for x in dock_pins) + "]"
        t = replace_toml_section_key(t, "dock", "pinned", pins_toml)

        t = replace_toml_section_key(t, "typography", "scale", str(p["typo_scale"]))
        t = replace_toml_section_key(t, "launcher.look", "beacon_width", str(p["beacon_w"]))
        t = replace_toml_section_key(t, "sidebar", "width", str(p["sidebar_w"]))
        t = replace_toml_section_key(t, "notifications", "width", str(p["notif_w"]))
        t = replace_toml_section_key(t, "notifications", "scale", str(p["notif_scale"]))
        t = replace_toml_section_key(t, "osd", "scale", str(p["osd_scale"]))
        t = replace_toml_section_key(t, "panels", "width_scale", str(p["panel_scale"]))

        if gpu_tier == "low":
            t = replace_toml_section_key(t, "wallpaper", "picker_style", '"carousel"')
            t = replace_toml_section_key(t, "wallpaper", "crossfade_ms", "300")
            t = replace_toml_section_key(t, "wallpaper", "depth_effect", "false")
        else:
            t = replace_toml_section_key(t, "wallpaper", "picker_style", '"slices"')
            t = replace_toml_section_key(t, "wallpaper", "crossfade_ms", "420")

        t = replace_toml_section_key(t, "wallpaper", "clock_scale", str(p["clock_scale"]))
        t = replace_widget_scale(t, "clock-1", p["clock_scale"])
        t = replace_widget_scale(t, "sys-fetch", p["fetch_scale"])
        mcfg.write_text(t, encoding="utf-8")

    # 2. Update niri/cfg/layout.kdl
    layout_kdl = target_home / ".config/niri/cfg/layout.kdl"
    if layout_kdl.is_file():
        lt = layout_kdl.read_text(encoding="utf-8")
        lt = re.sub(r"^(\s*gaps\s+)\d+", rf"\g<1>{p['gaps']}", lt, flags=re.MULTILINE)
        layout_kdl.write_text(lt, encoding="utf-8")

    # 3. Update niri/cfg/blur.kdl based on GPU tier
    blur_kdl = target_home / ".config/niri/cfg/blur.kdl"
    if blur_kdl.is_file():
        bt = blur_kdl.read_text(encoding="utf-8")
        passes = "1" if gpu_tier == "low" else "2"
        offset = "2.2" if gpu_tier == "low" else "2.0"
        noise = "0.0" if gpu_tier == "low" else "0.01"
        bt = re.sub(r"^(\s*passes\s+)\d+", rf"\g<1>{passes}", bt, flags=re.MULTILINE)
        bt = re.sub(r"^(\s*offset\s+)[0-9.]+", rf"\g<1>{offset}", bt, flags=re.MULTILINE)
        bt = re.sub(r"^(\s*noise\s+)[0-9.]+", rf"\g<1>{noise}", bt, flags=re.MULTILINE)
        blur_kdl.write_text(bt, encoding="utf-8")

    # 4. Update niri/cfg/display.kdl (MANDATORY scale 1.0 on ALL monitors)
    display_kdl = target_home / ".config/niri/cfg/display.kdl"
    if args.display_mode == "static" and primary["name"] != "FALLBACK":
        lines = ["// 由 detect-and-adapt.py 生成 — 强制原生标准: scale 1.0（任何机器严禁修改）", ""]
        next_x = 0
        for o in outputs:
            lines += [
                f'output "{o["name"]}" {{',
                f'    mode "{o["width"]}x{o["height"]}@{o["refresh_hz"]:.3f}"',
                '    scale 1.0',
                f'    position x={next_x} y=0',
            ]
            transform = normalize_niri_transform(o.get("transform"))
            if transform != "normal":
                lines.append(f'    transform "{transform}"')
            lines += [
                "}",
                "",
            ]
            next_x += o.get("logical_width", o["width"])
        display_kdl.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")
    elif display_kdl.parent.is_dir() and args.display_mode == "mandara":
        display_kdl.write_text(
            "// 显示器输出配置 — 强制原生标准: scale 1.0（所有显示器保持 1.0，严禁修改逻辑缩放）\n",
            encoding="utf-8",
        )

    # 5. Update kitty/kitty.conf font_size
    kitty_conf = target_home / ".config/kitty/kitty.conf"
    if kitty_conf.is_file():
        kt = kitty_conf.read_text(encoding="utf-8")
        kt = re.sub(r"^font_size\s+[0-9.]+", f"font_size {p['kitty_font']}", kt, flags=re.MULTILINE)
        kitty_conf.write_text(kt, encoding="utf-8")

    # 6. Update niri-sidebar/config.toml (uniform side-stacking geometry)
    sidebar_cfg = target_home / ".config/niri-sidebar/config.toml"
    if sidebar_cfg.is_file():
        st = sidebar_cfg.read_text(encoding="utf-8")
        st = replace_toml_section_key(st, "geometry", "width", str(p["sidebar_w_px"]))
        st = replace_toml_section_key(st, "geometry", "height", str(p["sidebar_h_px"]))
        st = replace_toml_section_key(st, "geometry", "gap", str(p["sidebar_gap"]))
        st = replace_toml_section_key(st, "margins", "top", str(p["sidebar_top"]))
        st = replace_toml_section_key(st, "margins", "bottom", str(p["sidebar_bottom"]))
        sidebar_cfg.write_text(st, encoding="utf-8")

    # 7. Update GTK 3/4 font size (including isolated dark-gtk-config)
    for ini in (
        target_home / ".config/gtk-3.0/settings.ini",
        target_home / ".config/gtk-4.0/settings.ini",
        target_home / ".local/share/dark-gtk-config/gtk-3.0/settings.ini",
        target_home / ".local/share/dark-gtk-config/gtk-4.0/settings.ini",
    ):
        update_gtk_font(ini, p["gtk_font_pt"])

    print("[detect-and-adapt] Done.")


if __name__ == "__main__":
    main()

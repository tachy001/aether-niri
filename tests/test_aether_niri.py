import ast
import configparser
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import time
import tomllib
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
GIT_BASH = Path(r"C:\Program Files\Git\bin\bash.exe")
BASH_BIN = str(GIT_BASH) if GIT_BASH.is_file() else shutil.which("bash")


def load_detect_and_adapt():
    spec = importlib.util.spec_from_file_location(
        "detect_and_adapt", REPO_ROOT / "scripts" / "detect-and-adapt.py"
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def to_bash_path(p: Path) -> str:
    s = str(p.resolve()).replace("\\", "/")
    if len(s) >= 2 and s[1] == ":":
        return f"/{s[0].lower()}{s[2:]}"
    return s


def make_isolated_env(home: Path, fake_bin: Path, runtime_dir: Path | None = None) -> dict[str, str]:
    env = os.environ.copy()
    env["HOME"] = to_bash_path(home)
    env["USERPROFILE"] = str(home)
    env["XDG_CONFIG_HOME"] = str(home / ".config")
    env["XDG_DATA_HOME"] = str(home / ".local" / "share")
    env["XDG_CACHE_HOME"] = str(home / ".cache")
    if runtime_dir is not None:
        env["XDG_RUNTIME_DIR"] = to_bash_path(runtime_dir)
    env["PYTHONUTF8"] = "1"
    env["PYTHONIOENCODING"] = "utf-8"
    env["AETHER_NO_SIGNAL"] = "1"
    env["PATH"] = f"{to_bash_path(fake_bin)}:{env.get('PATH', '')}"
    env["MSYS"] = "winsymlinks:lnk"
    return env


def run_bash(args: list[str], env: dict[str, str] | None = None):
    return subprocess.run(
        args,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        env=env,
    )


class TestDetectAndAdapt(unittest.TestCase):
    def setUp(self):
        self.mod = load_detect_and_adapt()

    def test_all_profiles_and_gpu_tiers_produce_valid_toml(self):
        tmpl = (REPO_ROOT / "dotfiles/config/mandara/config.toml.tmpl").read_text(encoding="utf-8")
        rendered_base = tmpl.replace("__HOME__", "/home/tester")

        start_all = time.monotonic()
        for profile_name, prof in self.mod.PROFILES.items():
            for gpu_tier in ("low", "high"):
                with tempfile.TemporaryDirectory() as td:
                    home = Path(td)
                    mcfg = home / ".config/mandara/config.toml"
                    mcfg.parent.mkdir(parents=True)
                    mcfg.write_text(rendered_base, encoding="utf-8")

                    layout_kdl = home / ".config/niri/cfg/layout.kdl"
                    layout_kdl.parent.mkdir(parents=True)
                    layout_kdl.write_text("layout {\n    gaps 12\n}\n", encoding="utf-8")

                    blur_kdl = home / ".config/niri/cfg/blur.kdl"
                    blur_kdl.write_text("blur {\n    passes 2\n    offset 2.0\n    noise 0.01\n}\n", encoding="utf-8")

                    kitty_conf = home / ".config/kitty/kitty.conf"
                    kitty_conf.parent.mkdir(parents=True)
                    kitty_conf.write_text("font_size 10.0\n", encoding="utf-8")

                    sidebar_cfg = home / ".config/niri-sidebar/config.toml"
                    sidebar_cfg.parent.mkdir(parents=True)
                    sidebar_cfg.write_text("[geometry]\nwidth = 400\nheight = 300\ngap = 10\n[margins]\ntop = 50\nbottom = 50\n", encoding="utf-8")

                    gtk3 = home / ".config/gtk-3.0/settings.ini"
                    gtk3.parent.mkdir(parents=True)
                    gtk3.write_text("[Settings]\ngtk-font-name=Inter Medium 10\n", encoding="utf-8")

                    apps_dir = home / ".local/share/applications"
                    apps_dir.mkdir(parents=True)
                    (apps_dir / "firefox.desktop").write_text("[Desktop Entry]\nName=Firefox\n", encoding="utf-8")
                    (apps_dir / "kitty.desktop").write_text("[Desktop Entry]\nName=Kitty\n", encoding="utf-8")

                    with mock.patch("sys.argv", [
                        "detect-and-adapt.py",
                        "--target-home", str(home),
                        "--profile", profile_name,
                        "--gpu-tier", gpu_tier,
                        "--display-mode", "mandara",
                    ]):
                        self.mod.main()

                    parsed = tomllib.loads(mcfg.read_text(encoding="utf-8"))
                    self.assertEqual(parsed["bars"]["main"]["height"], prof["bar_h"])
                    self.assertEqual(parsed["bars"]["main"]["text_scale"], prof["bar_text"])
                    self.assertEqual(parsed["dock"]["icon_size"], prof["dock_icon"])
                    self.assertEqual(parsed["dock"]["magnify"], prof["dock_magnify"])
                    self.assertIn("@launcher", parsed["dock"]["pinned"])
                    self.assertIn("firefox", parsed["dock"]["pinned"])
                    self.assertIn("kitty", parsed["dock"]["pinned"])
                    self.assertEqual(parsed["typography"]["scale"], prof["typo_scale"])
                    self.assertEqual(parsed["wallpaper"]["clock_scale"], prof["clock_scale"])

                    items = parsed["desktop"]["widgets"]["items"]
                    clock_item = next(x for x in items if x["id"] == "clock-1")
                    fetch_item = next(x for x in items if x["id"] == "sys-fetch")
                    self.assertEqual(clock_item["place"]["scale"], prof["clock_scale"])
                    self.assertEqual(fetch_item["place"]["scale"], prof["fetch_scale"])

                    if gpu_tier == "low":
                        self.assertEqual(parsed["wallpaper"]["picker_style"], "carousel")
                        self.assertEqual(parsed["wallpaper"]["crossfade_ms"], 300)
                        self.assertFalse(parsed["wallpaper"]["depth_effect"])
                        self.assertIn("passes 1", blur_kdl.read_text(encoding="utf-8"))
                    else:
                        self.assertEqual(parsed["wallpaper"]["picker_style"], "slices")
                        self.assertEqual(parsed["wallpaper"]["crossfade_ms"], 420)
                        self.assertIn("passes 2", blur_kdl.read_text(encoding="utf-8"))

                    self.assertIn(f"gaps {prof['gaps']}", layout_kdl.read_text(encoding="utf-8"))
                    self.assertIn(f"font_size {prof['kitty_font']}", kitty_conf.read_text(encoding="utf-8"))
                    sb_parsed = tomllib.loads(sidebar_cfg.read_text(encoding="utf-8"))
                    self.assertEqual(sb_parsed["geometry"]["width"], prof["sidebar_w_px"])
                    self.assertEqual(sb_parsed["geometry"]["height"], prof["sidebar_h_px"])
                    self.assertEqual(sb_parsed["margins"]["bottom"], prof["sidebar_bottom"])
                    self.assertIn(f"gtk-font-name=Inter Medium {prof['gtk_font_pt']}", gtk3.read_text(encoding="utf-8"))

        elapsed = time.monotonic() - start_all
        self.assertLess(elapsed, 5.0, f"detect-and-adapt took too long: {elapsed:.2f}s")

    def test_toml_scanner_handles_multiline_strings_and_quoted_headers(self):
        sample = (
            '[demo]\n'
            'note = """\n'
            '[not.a.section]\n'
            'height = 999\n'
            '"""\n'
            'height = 10 # [comment]\n'
            '\n'
            '[integrations."community:fcitx5"]\n'
            'enabled = true\n'
        )
        updated = self.mod.replace_toml_section_key(sample, "demo", "height", "42")
        updated = self.mod.replace_toml_section_key(updated, 'integrations."community:fcitx5"', "enabled", "false")
        parsed = tomllib.loads(updated)
        self.assertEqual(parsed["demo"]["height"], 42)
        self.assertIn("[not.a.section]", parsed["demo"]["note"])
        self.assertFalse(parsed["integrations"]["community:fcitx5"]["enabled"])

    def test_detect_outputs_filters_disabled_and_normalizes_rotated_transforms(self):
        fake_outputs = {
            "DP-1": {
                "modes": [{"width": 3840, "height": 2160, "refresh_rate": 144000}],
                "current_mode": None,
                "logical": None,
            },
            "HDMI-A-1": {
                "modes": [
                    {"width": 1920, "height": 1080, "refresh_rate": 60000},
                    {"width": 2560, "height": 1440, "refresh_rate": 120000},
                ],
                "current_mode": 0,
                "logical": {"width": 1920, "height": 1080, "transform": "Normal"},
            },
            "eDP-1": {
                "modes": [{"width": 2560, "height": 1440, "refresh_rate": 60000}],
                "current_mode": 0,
                "logical": {"width": 1440, "height": 2560, "transform": "_90"},
            },
            "DP-2": {
                "modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000}],
                "current_mode": 0,
                "logical": {"width": 1080, "height": 1920, "transform": "Flipped90"},
            },
        }
        fake_focused = {"name": "eDP-1"}

        def fake_check_output(cmd, text=True, stderr=None):
            if "outputs" in cmd:
                return json.dumps(fake_outputs)
            if "focused-output" in cmd:
                return json.dumps(fake_focused)
            raise AssertionError(f"Unexpected cmd: {cmd}")

        with tempfile.TemporaryDirectory() as td:
            home = Path(td)
            display_kdl = home / ".config/niri/cfg/display.kdl"
            display_kdl.parent.mkdir(parents=True)
            with mock.patch.dict(os.environ, {"WAYLAND_DISPLAY": "wayland-1"}), \
                 mock.patch("shutil.which", return_value="/usr/bin/niri"), \
                 mock.patch("subprocess.check_output", side_effect=fake_check_output), \
                 mock.patch("sys.argv", [
                     "detect-and-adapt.py",
                     "--target-home", str(home),
                     "--display-mode", "static",
                 ]):
                outputs = self.mod.detect_outputs()
                self.mod.main()

            self.assertEqual([o["name"] for o in outputs], ["eDP-1", "DP-2", "HDMI-A-1"])
            self.assertEqual(outputs[0]["transform"], "90")
            self.assertEqual((outputs[0]["logical_width"], outputs[0]["logical_height"]), (1440, 2560))
            self.assertEqual(outputs[1]["transform"], "flipped-90")
            self.assertEqual(outputs[2]["transform"], "normal")
            # Rotated 2560x1440 must pick qhd-1440p (based on physical short edge 1440), NOT uhd-4k
            self.assertEqual(self.mod.pick_profile(min(outputs[0]["width"], outputs[0]["height"])), "qhd-1440p")

            kdl = display_kdl.read_text(encoding="utf-8")
            self.assertIn('transform "90"', kdl)
            self.assertIn('transform "flipped-90"', kdl)
            self.assertNotIn('transform "Normal"', kdl)
            self.assertIn("position x=1440 y=0", kdl)
            self.assertIn("position x=2520 y=0", kdl)

    def test_detect_dock_apps_respects_nodisplay_and_exclusive_groups(self):
        with tempfile.TemporaryDirectory() as td:
            sys_apps = Path(td) / "sys_apps"
            local_apps = Path(td) / "home/.local/share/applications"
            sys_apps.mkdir(parents=True)
            local_apps.mkdir(parents=True)

            # Desktop Action with NoDisplay=true must NOT hide the app
            (sys_apps / "org.skwir.skwir.desktop").write_text(
                "[Desktop Entry]\nName=Skwir\n\n[Desktop Action extra]\nNoDisplay=true\n",
                encoding="utf-8",
            )
            (sys_apps / "org.gnome.Nautilus.desktop").write_text(
                "[Desktop Entry]\nName=Nautilus\n", encoding="utf-8"
            )
            (sys_apps / "thunar.desktop").write_text(
                "[Desktop Entry]\nName=Thunar\n", encoding="utf-8"
            )
            (sys_apps / "linuxqq-wayland-fix.desktop").write_text(
                "[Desktop Entry]\nName=QQ\n", encoding="utf-8"
            )
            (sys_apps / "qq.desktop").write_text(
                "[Desktop Entry]\nName=QQ\n", encoding="utf-8"
            )
            (sys_apps / "kitty.desktop").write_text(
                "[Desktop Entry]\nName=Kitty\n", encoding="utf-8"
            )
            # User override hides kitty
            (local_apps / "kitty.desktop").write_text(
                "[Desktop Entry]\nName=Kitty\nNoDisplay=true\n", encoding="utf-8"
            )

            self.assertFalse(self.mod._is_desktop_hidden(sys_apps / "org.skwir.skwir.desktop"))
            self.assertTrue(self.mod._is_desktop_hidden(local_apps / "kitty.desktop"))

            orig_path = Path
            def patched_path(arg):
                if arg == "/usr/share/applications":
                    return sys_apps
                if arg == "/usr/local/share/applications":
                    return Path(td) / "missing_local_usr"
                return orig_path(arg)

            with mock.patch.object(self.mod, "Path", side_effect=patched_path):
                pins = self.mod.detect_dock_apps(Path(td) / "home")

            self.assertIn("org.skwir.skwir", pins)
            self.assertNotIn("org.gnome.Nautilus", pins)
            self.assertNotIn("thunar", pins)
            self.assertIn("linuxqq-wayland-fix", pins)
            self.assertNotIn("qq", pins)
            self.assertNotIn("kitty", pins)


class TestBashScripts(unittest.TestCase):
    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_bash_syntax_all_scripts(self):
        scripts = [
            REPO_ROOT / "install.sh",
            REPO_ROOT / "uninstall-rollback.sh",
            REPO_ROOT / "scripts/sync-from-host.sh",
            *sorted((REPO_ROOT / "dotfiles/config/niri/scripts").iterdir()),
            *sorted((REPO_ROOT / "dotfiles/local-bin").iterdir()),
        ]
        for s in scripts:
            if not s.is_file():
                continue
            first_line = s.read_text(encoding="utf-8", errors="ignore").splitlines()[0]
            if "python" in first_line:
                ast.parse(s.read_text(encoding="utf-8"), filename=str(s))
            else:
                res = run_bash([BASH_BIN, "-n", to_bash_path(s)])
                self.assertEqual(res.returncode, 0, f"bash -n failed for {s}: {res.stderr}")

    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_force_kill_process_tree_never_promotes_protected_parent(self):
        script = to_bash_path(REPO_ROOT / "dotfiles/config/niri/scripts/niri-force-kill-window")
        with tempfile.TemporaryDirectory() as td:
            proc = Path(td)
            # niri (100) -> app-main (200) -> app-child (300)
            #             -> sibling-app (400)
            for pid, comm, ppid in (
                (100, "niri", 1),
                (200, "myapp", 100),
                (300, "myapp-worker", 200),
                (400, "sibling-app", 100),
            ):
                pdir = proc / str(pid)
                pdir.mkdir()
                (pdir / "comm").write_text(f"{comm}\n", encoding="utf-8")
                (pdir / "stat").write_text(f"{pid} ({comm}) S {ppid} 1 1 0 0 0\n", encoding="utf-8")

            cmd = (
                f'PROC_ROOT="{to_bash_path(proc)}"; source "{script}"; '
                'root=$(resolve_app_root 300); '
                'echo "ROOT=$root"; '
                'echo "SELF_PROT=$(resolve_app_root 100 && echo BAD || echo OK)"; '
                'echo "XWAYLAND_CAP=$(is_protected_comm Xwayland && echo OK || echo BAD)"; '
                'echo "DBUS_PROT=$(is_protected_comm dbus-daemon && echo OK || echo BAD)"; '
                'mapfile -t raw < <(get_descendants "$root"); '
                'echo "SAFE=$(filter_protected_pids "${raw[@]}" | tr "\\n" " ")"'
            )
            res = run_bash([BASH_BIN, "-c", cmd])
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("ROOT=200", res.stdout)
            self.assertIn("SELF_PROT=OK", res.stdout)
            self.assertIn("XWAYLAND_CAP=OK", res.stdout)
            self.assertIn("DBUS_PROT=OK", res.stdout)
            self.assertIn("SAFE=200 300", res.stdout)
            self.assertNotIn("100", res.stdout.split("SAFE=")[1])
            self.assertNotIn("400", res.stdout.split("SAFE=")[1])

    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_force_kill_xwayland_matches_unfocused_window_and_fallback(self):
        script = to_bash_path(REPO_ROOT / "dotfiles/config/niri/scripts/niri-force-kill-window")
        with tempfile.TemporaryDirectory() as td:
            fake_bin = Path(td) / "bin"
            fake_bin.mkdir()
            xprop = fake_bin / "xprop"
            xprop.write_text("""#!/usr/bin/env bash
case "$*" in
  *"_NET_CLIENT_LIST"*) echo "_NET_CLIENT_LIST(WINDOW): window id # 0x100, 0x200, 0x300, 0x400" ;;
  *"_NET_ACTIVE_WINDOW"*) echo "_NET_ACTIVE_WINDOW(WINDOW): window id # 0x100" ;;
  *"0x100"*"_NET_WM_NAME"*) echo '_NET_WM_NAME = "Other Focused"' ;;
  *"0x100"*"WM_CLASS"*) echo 'WM_CLASS = "other", "Other"' ;;
  *"0x100"*"_NET_WM_PID"*) echo "_NET_WM_PID = 1111" ;;
  *"0x200"*"_NET_WM_NAME"*) echo '_NET_WM_NAME = "Target App"' ;;
  *"0x200"*"WM_CLASS"*) echo 'WM_CLASS = "target", "Target"' ;;
  *"0x200"*"_NET_WM_PID"*) echo "_NET_WM_PID = 2222" ;;
  *"0x300"*"_NET_WM_NAME"*) echo '_NET_WM_NAME = "xterm"' ;;
  *"0x300"*"WM_CLASS"*) echo 'WM_CLASS = "xterm", "XTerm"' ;;
  *"0x300"*"_NET_WM_PID"*) echo "_NET_WM_PID = 3333" ;;
  *"0x400"*"_NET_WM_NAME"*) echo '_NET_WM_NAME = "xterm"' ;;
  *"0x400"*"WM_CLASS"*) echo 'WM_CLASS = "xterm", "XTerm"' ;;
  *"0x400"*"_NET_WM_PID"*) echo "_NET_WM_PID = 4444" ;;
esac
""", encoding="utf-8")
            xprop.chmod(0o755)
            cmd = f'PATH="{to_bash_path(fake_bin)}:$PATH"; source "{script}"; resolve_xwayland_pid "Target App" "target"'
            res = run_bash([BASH_BIN, "-c", cmd])
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertEqual(res.stdout.strip(), "2222")

            # Duplicate title + WM_CLASS with different PIDs must refuse to guess
            cmd_dup = f'PATH="{to_bash_path(fake_bin)}:$PATH"; source "{script}"; resolve_xwayland_pid "xterm" "xterm"'
            res_dup = run_bash([BASH_BIN, "-c", cmd_dup])
            self.assertNotEqual(res_dup.returncode, 0)

            # Unique WM_CLASS fallback when title differs
            cmd_fb = f'PATH="{to_bash_path(fake_bin)}:$PATH"; source "{script}"; resolve_xwayland_pid "Changed Title" "target"'
            res_fb = run_bash([BASH_BIN, "-c", cmd_fb])
            self.assertEqual(res_fb.returncode, 0, res_fb.stderr)
            self.assertEqual(res_fb.stdout.strip(), "2222")

            # Active window title matches but WM_CLASS disagrees -> must NOT match
            cmd_mismatch = f'PATH="{to_bash_path(fake_bin)}:$PATH"; source "{script}"; resolve_xwayland_pid "Other Focused" "wrongclass"'
            res_mismatch = run_bash([BASH_BIN, "-c", cmd_mismatch])
            self.assertNotEqual(res_mismatch.returncode, 0)

            # Unmatched window must NOT fall back to active window 1111
            cmd_miss = f'PATH="{to_bash_path(fake_bin)}:$PATH"; source "{script}"; resolve_xwayland_pid "Nonexistent" "none"'
            res_miss = run_bash([BASH_BIN, "-c", cmd_miss])
            self.assertNotEqual(res_miss.returncode, 0)

    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_install_rejects_invalid_args_and_missing_python(self):
        inst = to_bash_path(REPO_ROOT / "install.sh")
        for args in (
            ["--profile", "invalid"],
            ["--gpu-tier", "ultra"],
            ["--display-mode", "x11"],
            ["--profile"],
        ):
            res = run_bash([BASH_BIN, inst, *args])
            self.assertNotEqual(res.returncode, 0, f"Expected failure for {args}")

        # --dry-run without python3 in PATH must fail cleanly before writing anything
        with tempfile.TemporaryDirectory() as td:
            empty_bin = Path(td) / "bin"
            empty_bin.mkdir()
            dirname_bin = shutil.which("dirname")
            if dirname_bin:
                (empty_bin / "dirname").symlink_to(dirname_bin)
            fake_home = Path(td) / "home"
            fake_home.mkdir()
            res = run_bash(
                [BASH_BIN, "-c", f'PATH="{to_bash_path(empty_bin)}" HOME="{to_bash_path(fake_home)}" USERPROFILE="{fake_home}" "{BASH_BIN}" "{inst}" --dry-run']
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("python3", res.stderr)
            self.assertEqual(list(fake_home.iterdir()), [])

    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_install_reinstall_and_rollback_end_to_end(self):
        inst = to_bash_path(REPO_ROOT / "install.sh")
        rollback = to_bash_path(REPO_ROOT / "uninstall-rollback.sh")
        with tempfile.TemporaryDirectory() as td:
            home = Path(td) / "home"
            home.mkdir()
            fake_bin = Path(td) / "bin"
            fake_bin.mkdir()

            # Pre-existing kitty dir (should be restored cleanly without leftover theme files)
            orig_kitty = home / ".config/kitty/kitty.conf"
            orig_kitty.parent.mkdir(parents=True)
            orig_kitty.write_text("font_size 14.0\n", encoding="utf-8")

            # Pre-existing mimeapps.list with custom HTTP handler and duplicate key
            orig_mime = home / ".config/mimeapps.list"
            orig_mime.write_text(
                "[Default Applications]\n"
                "x-scheme-handler/http=firefox.desktop\n"
                "x-scheme-handler/http=chromium.desktop\n"
                "x-scheme-handler/https=chromium.desktop\n",
                encoding="utf-8",
            )

            # Pre-existing Firefox profiles under both roots (with CRLF profiles.ini) + external profile outside $HOME
            ext_ff = Path(td) / "external-ff-profile"
            ext_ff.mkdir(parents=True)
            ff1 = home / ".config/mozilla/firefox/abc.default-release"
            ff1.mkdir(parents=True)
            (home / ".config/mozilla/firefox/profiles.ini").write_bytes(
                (
                    "[Profile0]\r\nName=default-release\r\nIsRelative=1\r\nPath=abc.default-release\r\n"
                    f"[Profile1]\r\nName=external\r\nIsRelative=0\r\nPath={to_bash_path(ext_ff)}\r\n"
                ).encode("utf-8")
            )
            ff2 = home / ".mozilla/firefox/xyz.default-release"
            ff2.mkdir(parents=True)
            (home / ".mozilla/firefox/profiles.ini").write_bytes(
                b"[Profile0]\r\nName=default-release\r\nIsRelative=1\r\nPath=xyz.default-release\r\n"
            )

            # Provide python3/flock shims if Git Bash doesn't have them
            py_exe = shutil.which("python") or shutil.which("python3")
            if py_exe:
                (fake_bin / "python3").write_text(f'#!/usr/bin/env bash\nexec "{to_bash_path(Path(py_exe))}" "$@"\n', encoding="utf-8")
                (fake_bin / "python3").chmod(0o755)
            if not shutil.which("flock"):
                (fake_bin / "flock").write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
                (fake_bin / "flock").chmod(0o755)

            env = make_isolated_env(home, fake_bin, Path(td))

            # First install
            res1 = run_bash(
                [BASH_BIN, inst, "--skip-packages", "--with-skwir-mime", "--profile", "fhd-1080p", "--gpu-tier", "high", "-y"],
                env=env,
            )
            self.assertEqual(res1.returncode, 0, f"stdout:\n{res1.stdout}\nstderr:\n{res1.stderr}")
            first_backup = (home / ".last-aether-niri-backup").read_text(encoding="utf-8").strip()

            # Verify rendered Mandara TOML is valid
            rendered_toml = tomllib.loads((home / ".config/mandara/config.toml").read_text(encoding="utf-8"))
            self.assertEqual(rendered_toml["bars"]["main"]["height"], 34.0)

            # Verify mimeapps preserves HTTP handler while adding Skwir
            mime_after = orig_mime.read_text(encoding="utf-8")
            self.assertIn("x-scheme-handler/http=chromium.desktop", mime_after)
            self.assertIn("image/png=org.skwir.skwir.view.desktop", mime_after)

            # Verify both Firefox profiles inside $HOME received user.js; external profile untouched
            self.assertTrue((ff1 / "user.js").is_file())
            self.assertTrue((ff2 / "user.js").is_file())
            self.assertFalse((ext_ff / "user.js").exists())

            # Write user private custom__custom__.kdl and reinstall
            custom_kdl = home / ".config/niri/cfg/custom__custom__.kdl"
            custom_sentinel = "// USER PRIVATE CONFIG SENTINEL\n"
            custom_kdl.write_text(custom_sentinel, encoding="utf-8")

            res2 = run_bash(
                [BASH_BIN, inst, "--skip-packages", "--profile", "qhd-1440p", "--gpu-tier", "low", "-y"],
                env=env,
            )
            self.assertEqual(res2.returncode, 0, f"stdout:\n{res2.stdout}\nstderr:\n{res2.stderr}")
            self.assertEqual(custom_kdl.read_text(encoding="utf-8"), custom_sentinel)

            # Verify new deployed files exist and are rolled back cleanly
            self.assertTrue((home / ".vimrc").is_file())
            self.assertTrue((home / ".gtkrc-2.0").is_file())
            self.assertTrue((home / ".config/niri/cfg/supertab.kdl").is_file())
            self.assertTrue((home / ".config/niri-sidebar/config.toml").is_file())
            self.assertTrue((home / ".config/fcitx5/profile").is_file())
            self.assertTrue((home / ".local/share/applications/wl-longshot.desktop").is_file())
            self.assertTrue((home / ".local/bin/batch-download-wallpapers").is_file())
            self.assertTrue((home / ".local/bin/organize-wallpapers").is_file())
            self.assertTrue((home / ".local/bin/random-anime-wallpaper-mandara").is_file())

            # Rollback to first backup
            res_rb = run_bash([BASH_BIN, rollback, first_backup], env=env)
            self.assertEqual(res_rb.returncode, 0, f"stdout:\n{res_rb.stdout}\nstderr:\n{res_rb.stderr}")

            # Verify original files restored and newly created files removed
            self.assertEqual(orig_kitty.read_text(encoding="utf-8"), "font_size 14.0\n")
            self.assertFalse((home / ".config/kitty/themes/mandara-dark.conf").exists())
            self.assertFalse((home / ".config/niri").exists())
            self.assertFalse((home / ".config/niri-sidebar").exists())
            self.assertFalse((home / ".config/fcitx5").exists())
            self.assertFalse((home / ".vimrc").exists())
            self.assertFalse((home / ".gtkrc-2.0").exists())
            self.assertFalse((home / ".config/mandara").exists())
            self.assertFalse((home / ".local/bin/dark-fm").exists())
            self.assertFalse((home / ".local/bin/batch-download-wallpapers").exists())
            self.assertFalse((home / ".local/bin/organize-wallpapers").exists())
            self.assertFalse((home / ".local/bin/random-anime-wallpaper-mandara").exists())
            self.assertFalse((home / ".local/share/applications/wl-longshot.desktop").exists())
            self.assertFalse((ff1 / "user.js").exists())
            self.assertFalse((ff2 / "user.js").exists())
            self.assertIn("x-scheme-handler/http=chromium.desktop", orig_mime.read_text(encoding="utf-8"))
            self.assertNotIn("org.skwir.skwir.view.desktop", orig_mime.read_text(encoding="utf-8"))

    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_mandara_theme_reload_sync_updates_both_firefox_and_starship(self):
        script = to_bash_path(REPO_ROOT / "dotfiles/config/niri/scripts/mandara-theme-reload")
        with tempfile.TemporaryDirectory() as td:
            home = Path(td) / "home"
            home.mkdir()
            fake_bin = Path(td) / "bin"
            fake_bin.mkdir()
            py_exe = shutil.which("python") or shutil.which("python3")
            if py_exe:
                (fake_bin / "python3").write_text(f'#!/usr/bin/env bash\nexec "{to_bash_path(Path(py_exe))}" "$@"\n', encoding="utf-8")
                (fake_bin / "python3").chmod(0o755)
            if not shutil.which("flock"):
                (fake_bin / "flock").write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
                (fake_bin / "flock").chmod(0o755)

            starship = home / ".config/starship.toml"
            starship.parent.mkdir(parents=True)
            starship.write_text(
                "palette = 'old'\n\n"
                "[palettes.colors]\n"
                "# comment with [brackets]\n"
                "mustard = '#000000'\n\n"
                "[os]\n"
                "disabled = false\n",
                encoding="utf-8",
            )
            ff1 = home / ".config/mozilla/firefox/p1.default-release"
            ff1.mkdir(parents=True)
            ff2 = home / ".mozilla/firefox/p2.default-release"
            ff2.mkdir(parents=True)

            env = make_isolated_env(home, fake_bin, Path(td))

            res = run_bash([BASH_BIN, script, "--sync"], env=env)
            self.assertEqual(res.returncode, 0, res.stderr)

            parsed = tomllib.loads(starship.read_text(encoding="utf-8"))
            self.assertEqual(parsed["palette"], "colors")
            self.assertIn("os", parsed)
            self.assertTrue((ff1 / "chrome/userChrome.css").is_file())
            self.assertTrue((ff2 / "chrome/userChrome.css").is_file())
            self.assertIn(
                "toolkit.legacyUserProfileCustomizations.stylesheets",
                (ff1 / "user.js").read_text(encoding="utf-8"),
            )
            self.assertIn(
                "toolkit.legacyUserProfileCustomizations.stylesheets",
                (ff2 / "user.js").read_text(encoding="utf-8"),
            )
            self.assertTrue((home / ".local/share/fcitx5/themes/Mandara/theme.conf").is_file())
            self.assertTrue((home / ".config/fuzzel/fuzzel.ini").is_file())
            ff_cfg = json.loads((home / ".config/fastfetch/config.jsonc").read_text(encoding="utf-8"))
            self.assertEqual(ff_cfg["display"]["separator"], " › ")

    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_rollback_restores_exact_service_states(self):
        rollback = to_bash_path(REPO_ROOT / "uninstall-rollback.sh")
        with tempfile.TemporaryDirectory() as td:
            home = Path(td) / "home"
            home.mkdir()
            backup = Path(td) / "backup"
            backup.mkdir()
            fake_bin = Path(td) / "bin"
            fake_bin.mkdir()
            log_file = Path(td) / "systemctl.log"
            systemctl = fake_bin / "systemctl"
            systemctl.write_text(
                f'#!/usr/bin/env bash\necho "$*" >> "{to_bash_path(log_file)}"\n',
                encoding="utf-8",
            )
            systemctl.chmod(0o755)
            (backup / "disabled-services.txt").write_text(
                "mako.service 1 1\n"
                "dunst.service 1 0\n"
                "swaync.service 0 1\n",
                encoding="utf-8",
            )
            env = make_isolated_env(home, fake_bin, Path(td))
            res = run_bash([BASH_BIN, rollback, to_bash_path(backup)], env=env)
            self.assertEqual(res.returncode, 0, res.stderr)
            lines = log_file.read_text(encoding="utf-8").splitlines()
            self.assertIn("--user enable --now mako.service", lines)
            self.assertIn("--user enable dunst.service", lines)
            self.assertIn("--user start swaync.service", lines)

    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_mandara_theme_reload_skips_external_and_traversal_firefox_profiles(self):
        script = to_bash_path(REPO_ROOT / "dotfiles/config/niri/scripts/mandara-theme-reload")
        with tempfile.TemporaryDirectory() as td:
            home = Path(td) / "home"
            home.mkdir()
            ext_prof = Path(td) / "ext-ff-profile"
            ext_prof.mkdir()
            trav_prof = Path(td) / "trav-ff-profile"
            trav_prof.mkdir()
            ff_root = home / ".config/mozilla/firefox"
            ff_root.mkdir(parents=True)
            (ff_root / "profiles.ini").write_text(
                f"[Profile0]\nName=ext\nIsRelative=0\nPath={ext_prof}\n"
                "[Profile1]\nName=trav\nIsRelative=1\nPath=../../../../trav-ff-profile\n",
                encoding="utf-8",
            )
            fake_bin = Path(td) / "bin"
            fake_bin.mkdir()
            py_exe = shutil.which("python") or shutil.which("python3")
            if py_exe:
                (fake_bin / "python3").write_text(f'#!/usr/bin/env bash\nexec "{to_bash_path(Path(py_exe))}" "$@"\n', encoding="utf-8")
                (fake_bin / "python3").chmod(0o755)
            if not shutil.which("flock"):
                (fake_bin / "flock").write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
                (fake_bin / "flock").chmod(0o755)

            env = make_isolated_env(home, fake_bin, Path(td))
            res = run_bash([BASH_BIN, script, "--sync"], env=env)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertFalse((ext_prof / "user.js").exists())
            self.assertFalse((trav_prof / "user.js").exists())

    @unittest.skipUnless(BASH_BIN, "bash not available")
    def test_install_aur_precheck_fails_without_clobbering_last_backup(self):
        inst = to_bash_path(REPO_ROOT / "install.sh")
        with tempfile.TemporaryDirectory() as td:
            home = Path(td) / "home"
            home.mkdir()
            last_bp = home / ".last-aether-niri-backup"
            last_bp.write_text("/previous/backup\n", encoding="utf-8")
            fake_bin = Path(td) / "bin"
            fake_bin.mkdir()
            # Fake pacman that reports every AUR package missing
            pacman = fake_bin / "pacman"
            pacman.write_text("#!/usr/bin/env bash\nexit 1\n", encoding="utf-8")
            pacman.chmod(0o755)
            env = make_isolated_env(home, fake_bin, Path(td))
            # Provide minimal non-yay/paru PATH so real host yay/paru cannot bypass precheck
            for tool in ("grep", "xargs", "bash", "dirname", "mkdir", "cp", "rm", "date"):
                found = shutil.which(tool)
                if found and not (fake_bin / tool).exists():
                    (fake_bin / tool).symlink_to(found)
            env["PATH"] = to_bash_path(fake_bin)
            res = run_bash([BASH_BIN, inst, "-y"], env=env)
            self.assertNotEqual(res.returncode, 0)
            self.assertEqual(last_bp.read_text(encoding="utf-8"), "/previous/backup\n")


class TestStaticAndConfigFixes(unittest.TestCase):
    def test_no_crlf_in_text_files(self):
        crlf_files = []
        for p in sorted(REPO_ROOT.rglob("*")):
            if not p.is_file() or ".git" in p.parts or "__pycache__" in p.parts:
                continue
            if p.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp", ".gif", ".ico", ".oga"):
                continue
            if b"\r\n" in p.read_bytes():
                crlf_files.append(str(p.relative_to(REPO_ROOT)))
        self.assertEqual(crlf_files, [], f"CRLF found in: {crlf_files}")

    def test_all_config_files_parse_cleanly(self):
        for p in (
            REPO_ROOT / "dotfiles/config/starship.toml",
            REPO_ROOT / "dotfiles/config/yazi/theme.toml",
            REPO_ROOT / "dotfiles/config/skwir/settings.toml",
            REPO_ROOT / "dotfiles/config/niri-sidebar/config.toml",
            REPO_ROOT / "dotfiles/config/mandara/config.toml.tmpl",
        ):
            tomllib.loads(p.read_text(encoding="utf-8").replace("__HOME__", "/home/test"))
        json.loads((REPO_ROOT / "dotfiles/config/fastfetch/config.jsonc").read_text(encoding="utf-8"))
        json.loads((REPO_ROOT / "dotfiles/firefox/policies.json").read_text(encoding="utf-8"))
        ET.fromstring((REPO_ROOT / "dotfiles/config/fontconfig/fonts.conf").read_text(encoding="utf-8"))
        for p in (
            REPO_ROOT / "dotfiles/config/gtk-3.0/settings.ini",
            REPO_ROOT / "dotfiles/config/gtk-4.0/settings.ini",
            REPO_ROOT / "dotfiles/config/fuzzel/fuzzel.ini",
            REPO_ROOT / "dotfiles/config/xdg-desktop-portal/niri-portals.conf",
            REPO_ROOT / "dotfiles/config/mimeapps.list",
            REPO_ROOT / "dotfiles/config/cava/themes/mandara-dark",
            REPO_ROOT / "dotfiles/config/fcitx5/profile",
            REPO_ROOT / "dotfiles/config/fcitx5/config",
        ):
            cp = configparser.ConfigParser(interpolation=None)
            cp.read_string(p.read_text(encoding="utf-8"))
        for p in (
            REPO_ROOT / "dotfiles/config/fcitx5/conf/classicui.conf",
            REPO_ROOT / "dotfiles/config/fcitx5/conf/punctuation.conf",
            REPO_ROOT / "dotfiles/config/fcitx5/conf/chttrans.conf",
        ):
            cp = configparser.ConfigParser(interpolation=None)
            cp.read_string("[DEFAULT]\n" + p.read_text(encoding="utf-8"))

    def test_config_kdl_include_order_and_no_duplicate_keybinds(self):
        cfg = (REPO_ROOT / "dotfiles/config/niri/config.kdl.tmpl").read_text(encoding="utf-8")
        idx_gen = cfg.index("mandara/generated/niri.kdl")
        idx_kb = cfg.index("cfg/keybinds.kdl")
        idx_custom = cfg.index("cfg/custom__custom__.kdl")
        self.assertLess(idx_gen, idx_kb)
        self.assertLess(idx_kb, idx_custom)

        kb = (REPO_ROOT / "dotfiles/config/niri/cfg/keybinds.kdl.tmpl").read_text(encoding="utf-8")
        seen = set()
        for raw in kb.splitlines():
            line = raw.strip()
            if not line or line.startswith("//") or line in ("binds {", "}"):
                continue
            chord = line.split()[0].lower()
            self.assertNotIn(chord, seen, f"Duplicate keybind: {chord}")
            seen.add(chord)

    def test_keybinds_fixed_fcitx5_and_removed_missing_commands(self):
        kb = (REPO_ROOT / "dotfiles/config/niri/cfg/keybinds.kdl.tmpl").read_text(encoding="utf-8")
        self.assertIn("command -v quicksave", kb)
        self.assertIn("command -v quickload", kb)
        self.assertIn("command -v niri-sidebar", kb)
        self.assertIn("command -v nirius", kb)
        self.assertIn("wl-longshot-menu", kb)
        self.assertNotIn("pkill fcitx5 || fcitx5", kb)
        self.assertIn("for _ in 1 2 3 4 5", kb)
        self.assertIn("exec skwir", kb)

    def test_no_host_secrets_or_hardcoded_paths(self):
        forbidden = ("/home/tachy", "192.168.0.", "Ciallo", "114514", "Passphrase=")
        hits = []
        for p in sorted(REPO_ROOT.rglob("*")):
            if not p.is_file() or ".git" in p.parts or "__pycache__" in p.parts:
                continue
            if p.name == "test_aether_niri.py":
                continue
            if p.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp", ".gif", ".ico", ".oga"):
                continue
            text = p.read_text(encoding="utf-8", errors="ignore")
            for tok in forbidden:
                if tok in text:
                    hits.append(f"{p.relative_to(REPO_ROOT)}: {tok}")
        self.assertEqual(hits, [], f"Forbidden host tokens found: {hits}")

    def test_pacman_core_declares_xhost_xprop_and_pciutils(self):
        pkgs = (REPO_ROOT / "packages/pacman-core.txt").read_text(encoding="utf-8").splitlines()
        self.assertIn("xorg-xhost", pkgs)
        self.assertIn("xorg-xprop", pkgs)
        self.assertIn("pciutils", pkgs)

    def test_pacman_lists_only_official_packages(self):
        rec = [
            ln.strip()
            for ln in (REPO_ROOT / "packages/pacman-recommended.txt").read_text(encoding="utf-8").splitlines()
            if ln.strip() and not ln.strip().startswith("#")
        ]
        aur = [
            ln.strip()
            for ln in (REPO_ROOT / "packages/aur-bin.txt").read_text(encoding="utf-8").splitlines()
            if ln.strip() and not ln.strip().startswith("#")
        ]
        self.assertNotIn("python-pywalfox", rec)
        self.assertIn("python-pywalfox", aur)

    def test_organize_wallpapers_dedup_convert_and_rename(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("Pillow not installed")
        script = REPO_ROOT / "dotfiles/local-bin/organize-wallpapers"
        with tempfile.TemporaryDirectory() as td:
            wp_dir = Path(td)
            sub = wp_dir / "nested"
            sub.mkdir()
            img_a = Image.new("RGB", (32, 32), (10, 20, 30))
            img_b = Image.new("RGB", (32, 32), (200, 100, 50))
            img_a.save(wp_dir / "first.png", format="PNG")
            img_a.save(sub / "dup_of_first.png", format="PNG")
            img_b.save(sub / "second.jpg", format="JPEG")

            res_dry = subprocess.run(
                ["python3", str(script), "-d", str(wp_dir), "--dry-run"],
                capture_output=True, text=True,
            )
            self.assertEqual(res_dry.returncode, 0, res_dry.stderr)
            self.assertTrue((sub / "dup_of_first.png").exists())

            res = subprocess.run(
                ["python3", str(script), "-d", str(wp_dir)],
                capture_output=True, text=True,
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            files = sorted(p.name for p in wp_dir.iterdir())
            self.assertEqual(files, ["wallpaper_001.png", "wallpaper_002.png"])
            for name in files:
                self.assertTrue((wp_dir / name).read_bytes().startswith(b"\x89PNG\r\n\x1a\n"))

    def test_rendered_niri_config_validates(self):
        niri_bin = shutil.which("niri")
        if not niri_bin:
            self.skipTest("niri not installed")
        with tempfile.TemporaryDirectory() as td:
            home = Path(td)
            niri_dir = home / ".config/niri"
            shutil.copytree(REPO_ROOT / "dotfiles/config/niri", niri_dir)
            for tmpl_name, out_name in (
                ("config.kdl.tmpl", "config.kdl"),
                ("cfg/keybinds.kdl.tmpl", "cfg/keybinds.kdl"),
            ):
                src = niri_dir / tmpl_name
                (niri_dir / out_name).write_text(
                    src.read_text(encoding="utf-8").replace("__HOME__", str(home)),
                    encoding="utf-8",
                )
                src.unlink()
            gen = home / ".config/mandara/generated"
            gen.mkdir(parents=True)
            (gen / "niri.kdl").write_text("// stub\n", encoding="utf-8")
            res = subprocess.run(
                [niri_bin, "validate", "-c", str(niri_dir / "config.kdl")],
                capture_output=True, text=True,
            )
            self.assertEqual(res.returncode, 0, f"niri validate failed:\n{res.stdout}\n{res.stderr}")

    def test_paste_clipboard_handles_files_images_and_text(self):
        script = REPO_ROOT / "dotfiles/local-bin/paste-clipboard-image"
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            src_dir = root / "src"
            dst_dir = root / "dst"
            fake_bin = root / "bin"
            src_dir.mkdir()
            fake_bin.mkdir()
            sample = src_dir / "sample.txt"
            sample.write_text("hello world\n", encoding="utf-8")

            copied_file = root / "wl_copy_out.txt"
            wl_copy = fake_bin / "wl-copy"
            wl_copy.write_text(
                f"#!/usr/bin/env python3\nimport sys\nfrom pathlib import Path\n"
                f"Path({str(copied_file)!r}).write_bytes(sys.stdin.buffer.read())\n",
                encoding="utf-8",
            )
            wl_copy.chmod(0o755)

            env_base = os.environ.copy()
            env_base["PATH"] = f"{fake_bin}:{env_base.get('PATH', '')}"

            def set_fake_wl_paste(mime_map: dict[str, bytes]):
                wl_paste = fake_bin / "wl-paste"
                code = (
                    "#!/usr/bin/env python3\nimport sys\n"
                    f"data = {mime_map!r}\n"
                    "if '--list-types' in sys.argv:\n"
                    "    print('\\n'.join(data.keys()))\n"
                    "else:\n"
                    "    t = sys.argv[sys.argv.index('--type') + 1]\n"
                    "    sys.stdout.buffer.write(data[t])\n"
                )
                wl_paste.write_text(code, encoding="utf-8")
                wl_paste.chmod(0o755)

            # 1. File URI via x-special/gnome-copied-files
            set_fake_wl_paste({
                "x-special/gnome-copied-files": f"copy\nfile://{sample}".encode("utf-8")
            })
            r1 = subprocess.run(["python3", str(script), str(dst_dir / "t1")], env=env_base, capture_output=True, text=True)
            self.assertEqual(r1.returncode, 0, r1.stderr)
            self.assertTrue((dst_dir / "t1" / "sample.txt").is_file())
            for _ in range(40):
                if copied_file.exists():
                    break
                time.sleep(0.05)
            self.assertIn("file://", copied_file.read_text(encoding="utf-8"))

            # 2. Image via image/png
            png_bytes = b"\x89PNG\r\n\x1a\nfake"
            set_fake_wl_paste({"image/png": png_bytes})
            r2 = subprocess.run(["python3", str(script), str(dst_dir / "t2")], env=env_base, capture_output=True, text=True)
            self.assertEqual(r2.returncode, 0, r2.stderr)
            saved_pngs = list((dst_dir / "t2").glob("*.png"))
            self.assertEqual(len(saved_pngs), 1)
            self.assertEqual(saved_pngs[0].read_bytes(), png_bytes)

            # 3. Plain text containing an existing file path
            set_fake_wl_paste({"text/plain": str(sample).encode("utf-8")})
            r3 = subprocess.run(["python3", str(script), str(dst_dir / "t3")], env=env_base, capture_output=True, text=True)
            self.assertEqual(r3.returncode, 0, r3.stderr)
            self.assertTrue((dst_dir / "t3" / "sample.txt").is_file())

    def test_mimeapps_scoped_to_skwir_only(self):
        mime = (REPO_ROOT / "dotfiles/config/mimeapps.list").read_text(encoding="utf-8")
        self.assertNotIn("[Added Associations]", mime)
        self.assertNotIn("x-scheme-handler/http", mime)
        self.assertNotIn("x-scheme-handler/https", mime)
        self.assertNotIn("text/html=", mime)
        self.assertNotIn("shorin-proton-wrapper", mime)
        self.assertIn("image/png=org.skwir.skwir.view.desktop", mime)

    def test_theme_reload_scans_both_firefox_roots(self):
        txt = (REPO_ROOT / "dotfiles/config/niri/scripts/mandara-theme-reload").read_text(encoding="utf-8")
        self.assertIn(".config/mozilla/firefox", txt)
        self.assertIn(".mozilla/firefox", txt)
        self.assertIn("profiles.ini", txt)

    def test_sync_script_uses_safe_sed_atomic_writes(self):
        txt = (REPO_ROOT / "scripts/sync-from-host.sh").read_text(encoding="utf-8")
        self.assertIn("safe_sed()", txt)
        self.assertIn("tmp.replace(dst)", txt)
        self.assertIn("tomllib.loads", txt)


if __name__ == "__main__":
    unittest.main()

"""The screen-share picker: what the portal lists, and what it gets back."""
import importlib.machinery
import importlib.util
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "share/portal/hyprland-share-picker"
loader = importlib.machinery.SourceFileLoader("share_picker", str(SCRIPT))
spec = importlib.util.spec_from_loader("share_picker", loader)
picker = importlib.util.module_from_spec(spec)
loader.exec_module(picker)


class Lists(unittest.TestCase):
    def test_windows(self):
        got = picker.windows("7[HC>]kitty[HT>]a: b; c[HE>]255[HA>]8[HC>]x[HT>][HE>]16[HA>]")
        self.assertEqual([(w["id"], w["cls"], w["title"], w["address"]) for w in got], [(7, "kitty", "a: b; c", "ff"), (8, "x", "", "10")])

    def test_workspaces_with_odd_names(self):
        name = "a:[HE>]é"
        text = f"5[HN>]{len(name.encode())}:{name}[HM>]1:5:eDP-1[HE>]18446744073709551615[HN>]12:special:term[HM>]0:[HE>]"
        got = picker.workspaces(text)
        self.assertEqual(got, [{"id": "5", "name": name, "screens": ["eDP-1"]}, {"id": "18446744073709551615", "name": "special:term", "screens": []}])

    def test_screens(self):
        self.assertEqual(picker.screens("5:eDP-1:0:0:1920:1080;4:DP-1:-1920:0:1920:1080;")[1], {"name": "DP-1", "x": -1920, "y": 0, "width": 1920, "height": 1080})

    def test_rubbish_is_empty(self):
        for bad in ("", "x", "9:ab", "-1:ab:0:0:1:1;"):
            self.assertEqual(picker.screens(bad), [])
            self.assertEqual(picker.workspaces(bad), [])
            self.assertEqual(picker.windows(bad), [])


class Answers(unittest.TestCase):
    def ask(self, answer, *args):
        """Runs it with a stand-in shell that gives `answer`, and a stand-in standard picker."""
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            (tmp / "share/portal").mkdir(parents=True); (tmp / "bin").mkdir(); (tmp / "std").mkdir(); (tmp / "run").mkdir()
            mine = tmp / "share/portal/hyprland-share-picker"
            mine.write_text(SCRIPT.read_text()); mine.chmod(0o755)
            ipc = tmp / "bin/lumen-shell-ipc"
            ipc.write_text("#!/bin/sh\n" + ("exit 1\n" if answer is None else f'[ "$2" = ask ] || {{ echo true; exit; }}\n(printf "%s\\n" "{answer}" > "$3.reply") >/dev/null 2>&1 &\necho ok\n'))
            ipc.chmod(0o755)
            std = tmp / "std/hyprland-share-picker"
            std.write_text("#!/bin/sh\necho standard $*\n"); std.chmod(0o755)
            env = {"PATH": f"{mine.parent}:{tmp / 'std'}:/usr/bin:/bin", "XDG_RUNTIME_DIR": str(tmp / "run"), "XDPH_OUTPUT_SHARING_LIST": "5:eDP-1:0:0:1920:1080;"}
            r = subprocess.run([str(mine), *args], env=env, capture_output=True, text=True, timeout=20)
            self.assertEqual(os.listdir(tmp / "run"), [])
            return r.stdout.strip()

    def test_choices(self):
        self.assertEqual(self.ask("once screen:eDP-1"), "[SELECTION]/screen:eDP-1")
        self.assertEqual(self.ask("keep workspace-id:12"), "[SELECTION]r/workspace-id:12")

    def test_no(self):
        self.assertEqual(self.ask("none"), "")

    def test_without_the_shell_the_standard_one(self):
        self.assertEqual(self.ask(None, "--allow-token"), "standard --allow-token")


if __name__ == "__main__":
    unittest.main()

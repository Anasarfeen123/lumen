"""The file picker's look, Dolphin's Lumen menu, and "play <song>"."""
import configparser
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "theme"))
import build  # noqa: E402


def fake(folder: Path, name: str, body: str) -> None:
    f = folder / name
    f.write_text("#!/bin/sh\n" + body + "\n")
    f.chmod(0o755)


class Picker(unittest.TestCase):
    def test_keeps_how_you_arranged_it(self):
        t = build.resolve(None, None, None)
        first = build.emit_picker(t, "")
        self.assertIn("View Style=Simple", first)
        mine = first.replace("View Style=Simple", "View Style=DetailTree")
        again = build.emit_picker(t, mine)
        self.assertIn("View Style=DetailTree", again)
        self.assertEqual(again, build.emit_picker(t, again), "a rebuild with the same colours changes nothing")
        self.assertEqual(first.count("[KDE]"), 1)

    def test_on_and_off_leave_nothing(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            (d / "bin").mkdir(); (d / "lumen/generated/picker").mkdir(parents=True)
            (d / "lumen/generated/picker/kdeglobals").write_text("")
            fake(d / "bin", "systemctl", f'echo "$@" >> {d}/calls'); fake(d / "bin", "hyprctl", "echo []")
            env = {**os.environ, "PATH": f"{d}/bin:/usr/bin:/bin", "XDG_RUNTIME_DIR": str(d / "run"), "LUMEN_ROOT": str(d / "lumen")}
            run = lambda a: subprocess.run([ROOT / "scripts/picker-look.sh", a], env=env, check=True, timeout=10)
            drop = d / "run/systemd/user/plasma-xdg-desktop-portal-kde.service.d/lumen.conf"
            run("refresh"); self.assertFalse((d / "calls").exists(), "not on: nothing to refresh")
            run("on"); self.assertIn(f'XDG_CONFIG_HOME={(d / "lumen").resolve()}/generated/picker', drop.read_text())
            run("off"); self.assertFalse(drop.parent.exists())
            fake(d / "bin", "hyprctl", """echo '[{"class":"org.freedesktop.impl.portal.desktop.kde"}]'""")
            run("on"); (d / "calls").write_text(""); run("refresh")
            self.assertNotIn("stop", (d / "calls").read_text(), "an open picker is left alone")


class DolphinMenu(unittest.TestCase):
    def test_every_entry_is_something_the_script_does(self):
        script = (ROOT / "scripts/files-menu.sh").read_text()
        for name, text in build.emit_service_menu().items():
            c = configparser.RawConfigParser(); c.optionxform = str; c.read_string(text)
            for key in c["Desktop Entry"]["Actions"].strip(";").split(";"):
                self.assertIn(f" {key} ", c[f"Desktop Action {key}"]["Exec"], name)
                self.assertRegex(script, rf"(?m)^    {key}\)")

    def test_names_with_spaces_arrive_whole(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d); (d / "bin").mkdir()
            fake(d / "bin", "lumen-shell-ipc", f'printf "%s\\n" "$@" > {d}/got')
            a, b = d / "my photo.jpg", d / "it's $HOME.jpg"
            a.touch(); b.touch()
            subprocess.run([ROOT / "scripts/files-menu.sh", "whatsapp", a, b], env={**os.environ, "LUMEN_ROOT": str(d)}, check=True, timeout=10)
            self.assertEqual((d / "got").read_text().splitlines(), ["inbox", "shareFile", str(a.resolve()), str(b.resolve())])


class PlaySong(unittest.TestCase):
    def play(self, d: Path, hit: str):
        (d / "bin").mkdir(exist_ok=True)
        fake(d / "bin", "yt-dlp", f'printf "%s\\n" "$@" > {d}/asked; printf "{hit}\\n"')
        fake(d / "bin", "ytm-rs", f'printf "%s" "$1" > {d}/link')
        env = {**os.environ, "HOME": str(d), "XDG_STATE_HOME": str(d), "PATH": f"{d}/bin:/usr/bin:/bin"}
        return subprocess.run([ROOT / "scripts/music.sh", "play", "clair", "de lune & more"], env=env, capture_output=True, text=True, timeout=20)

    def test_the_link_reaches_the_app(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            r = self.play(d, "X-Xxqt6Xdio\\tClair de Lune")
            self.assertEqual((r.returncode, r.stdout.strip()), (0, "Clair de Lune"))
            self.assertIn("search?q=clair%20de%20lune%20%26%20more#songs", (d / "asked").read_text())
            subprocess.run(["sh", "-c", f'for i in 1 2 3 4 5 6 7 8 9; do [ -s {d}/link ] && exit; sleep 0.2; done'], timeout=5)
            self.assertEqual((d / "link").read_text(), "https://music.youtube.com/watch?v=X-Xxqt6Xdio")

    def test_nothing_found(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.play(Path(d), "").returncode, 1)


if __name__ == "__main__":
    unittest.main()

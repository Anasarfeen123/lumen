"""scripts/wallpaper-make.py: Lumen's own pictures come out at the size asked for, the same every time."""
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MAKE = ROOT / "scripts/wallpaper-make.py"


@unittest.skipUnless(importlib.util.find_spec("numpy") and importlib.util.find_spec("PIL"), "needs numpy and Pillow")
class WallpaperMake(unittest.TestCase):
    def test_each_kind_draws_at_the_size_asked_and_the_same_twice(self):
        from PIL import Image
        with tempfile.TemporaryDirectory() as t:
            for name in ("Ion silk", "Dusk ridges", "Rose glow", "Night sky", "Slate contours"):
                files = [Path(t, f"{name}{i}.jpg") for i in (1, 2)]
                for f in files:
                    subprocess.run([sys.executable, str(MAKE), "one", name, str(f), "--size", "480x320"], check=True, capture_output=True)
                self.assertEqual(Image.open(files[0]).size, (480, 320))
                self.assertEqual(files[0].read_bytes(), files[1].read_bytes(), name)

    def test_the_shell_knows_how_many_there_are(self):
        names = subprocess.run([sys.executable, str(MAKE), "names"], capture_output=True, text=True, check=True).stdout.splitlines()
        self.assertIn(f"ownTotal: {len(names)}\n", (ROOT / "shell/services/Wallpapers.qml").read_text())


class Moving(unittest.TestCase):
    def test_every_picture_that_moves_has_its_shader(self):
        import re
        live = {p.stem for p in (ROOT / "shell/modules/background/live").glob("*.qsb")} - {"night"}
        names = set(re.findall(r'"((?:\w+ )(?:silk|glow))"', MAKE.read_text()))
        self.assertTrue(live)
        self.assertLessEqual(live, names)
        self.assertTrue((ROOT / "shell/modules/background/live/night.qsb").is_file())


if __name__ == "__main__":
    unittest.main()

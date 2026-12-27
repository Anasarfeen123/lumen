"""monitors.py eco: only the laptop's own fast screen slows down."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("monitors", Path(__file__).resolve().parents[1] / "scripts/monitors.py")
mon = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mon)


def screen(name, refresh, modes, **more):
    return dict(dict(name=name, width=1920, height=1080, refresh=refresh, x=0, y=0, scale=1, disabled=False, modes=modes), **more)


class Eco(unittest.TestCase):
    def test_which_screens(self):
        fast = ["1920x1080@144", "1920x1080@59.94", "1920x1080@60", "1280x720@60"]
        self.assertEqual([(a["mode"], b["mode"]) for a, b in mon.calmer([screen("eDP-1", 144, fast)])], [("1920x1080@144", "1920x1080@60")])
        self.assertEqual(mon.calmer([screen("HDMI-A-1", 144, fast), screen("eDP-1", 60, fast), screen("eDP-1", 144, ["1920x1080@144"]),
                                     screen("eDP-1", 144, fast, disabled=True)]), [])


if __name__ == "__main__":
    unittest.main()

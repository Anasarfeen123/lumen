"""world-time.py and screen-light.py."""
import importlib.util, unittest
from pathlib import Path


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), Path(__file__).parent.parent / "scripts" / (name + ".py"))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    return m


class WorldTime(unittest.TestCase):
    find = staticmethod(load("world-time").find)

    def test_cities_and_countries(self):
        self.assertEqual(self.find("tokyo"), [("Tokyo", "Asia/Tokyo")])
        self.assertEqual(self.find(" New  York ")[0][1], "America/New_York")
        self.assertEqual(self.find("us"), [("US", "America/New_York")])      # not Ushuaia
        self.assertEqual(self.find("nepal")[0][1], "Asia/Kathmandu")

    def test_nonsense_finds_nothing(self):
        self.assertEqual(self.find("screen"), [])
        self.assertEqual(self.find("x"), [])


class ScreenLight(unittest.TestCase):
    def test_mean(self):
        mean = load("screen-light").mean
        self.assertAlmostEqual(mean(b"P6\n2 1\n255\n" + b"\xff" * 6), 1)
        self.assertAlmostEqual(mean(b"P6\n2 1\n255\n" + b"\xff" * 3 + b"\x00" * 3), 0.5)
        self.assertAlmostEqual(mean(b"P6\n1 1\n255\n" + b"\x0a\x20\x0a"), (0.2126 * 10 + 0.7152 * 32 + 0.0722 * 10) / 255)     # pixels that look like spaces
        with self.assertRaises(ValueError):
            mean(b"")


if __name__ == "__main__":
    unittest.main()

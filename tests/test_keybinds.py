import re
import unittest
from pathlib import Path

HYPR = Path(__file__).resolve().parent.parent / "hypr"


class Resize(unittest.TestCase):
    def test_every_resize_says_if_it_is_a_change_or_a_size(self):
        """Without `relative`, Hyprland takes {40, 0} as a size and shows "Invalid size"."""
        calls = [c for f in HYPR.glob("*.lua") for c in re.findall(r"window\.resize\((\{.*?\})\)", f.read_text())]
        self.assertGreaterEqual(len(calls), 5)
        for c in calls:
            self.assertRegex(c, r"relative = (true|false)")


if __name__ == "__main__":
    unittest.main()

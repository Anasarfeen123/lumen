"""A popup placed with mapToItem has to look again at each opening, or it opens at the far left."""
from pathlib import Path
import re
import unittest

SHELL = Path(__file__).resolve().parents[1] / "shell"


class PopupPlace(unittest.TestCase):
    def test_every_anchor_from_mapToItem_follows_openings(self):
        found = [(f.name, line.strip()) for f in SHELL.rglob("*.qml") for line in f.read_text().splitlines()
                 if re.match(r"\s*anchor\.rect\.[xy]:.*mapToItem", line)]
        self.assertTrue(found)
        self.assertEqual([f for f in found if "openings;" not in f[1]], [])


if __name__ == "__main__":
    unittest.main()

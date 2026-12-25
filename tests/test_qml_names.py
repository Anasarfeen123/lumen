"""A property called onFoo beside one called foo is read as a signal handler:
its value never loads (Theme.onAccent was black for months). Never again."""
import re, unittest
from pathlib import Path


class QmlNames(unittest.TestCase):
    def test_no_property_shadows_a_handler(self):
        bad = []
        for f in (Path(__file__).parent.parent / "shell").rglob("*.qml"):
            names = set(re.findall(r"property\s+(?:[\w<>.]+)\s+(\w+)", f.read_text()))
            bad += [f"{f.name}: {n}" for n in names if re.match(r"on[A-Z]", n) and n[2].lower() + n[3:] in names]
        self.assertEqual(bad, [])


if __name__ == "__main__":
    unittest.main()

import re
import unittest
from pathlib import Path

SHELL = Path(__file__).resolve().parent.parent / "shell"
CODE = lambda p: re.sub(r"//.*", "", p.read_text())
MODULE = re.compile(r"^import qs\.(\S+)", re.M)


def folders():
    """The folders Quickshell reads at start: what shell.qml imports, and what those import."""
    seen, todo = set(), [SHELL / "shell.qml"]
    while todo:
        text = CODE(todo.pop())
        for name in MODULE.findall(text):
            if name not in seen:
                seen.add(name)
                todo += (SHELL / name.replace(".", "/")).glob("*.qml")
    return seen


class OnDemand(unittest.TestCase):
    def test_windows_named_by_file_can_find_their_parts(self):
        read = folders()
        files = re.findall(r'OnDemand \{.*?file: "([^"]+)"', CODE(SHELL / "shell.qml"))
        self.assertGreater(len(files), 20)
        for name in files:
            f = SHELL / name
            self.assertTrue(f.is_file(), name)
            text = CODE(f)
            self.assertIn("required property var modelData", text, name)
            for m in MODULE.findall(text):
                self.assertIn(m, read, f"{name} imports qs.{m}, which shell.qml has to import too")
            parts = [s.stem for s in f.parent.glob("*.qml") if s != f and re.search(rf"\b{s.stem}(\.qml\"| *\{{)", text)]
            if parts:
                self.assertIn(".".join(f.parent.relative_to(SHELL).parts), read, f"{name} uses {parts}: import its folder in shell.qml")


if __name__ == "__main__":
    unittest.main()

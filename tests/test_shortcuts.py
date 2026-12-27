"""Changing a shortcut: what is allowed, what is taken, and what goes into the file."""
import importlib.util
import os
import re
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("shortcuts", ROOT / "scripts/shortcuts.py")
sc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sc)

LIVE = """main\tApps: Terminal\tSUPER + Return\tSUPER + Return\t0
also\tApps: Terminal\tSUPER + T\tSUPER + T\t0
main\tWindows: Close\tSUPER + Q\tSUPER + Q\t0
main\tTools: Draw\tCTRL + SUPER + D\tCTRL + SUPER + D\t0
main\tArrange: Focus ← → ↑ ↓\tSUPER + left\tSUPER + left\t1
"""


class Shortcuts(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        sc.STATE, sc.LIVE, sc.apply = self.dir / "lumen/shortcuts.tsv", self.dir / "live.tsv", lambda: None
        sc.LIVE.write_text(LIVE)

    def test_free_keys_are_saved_and_reset(self):
        self.assertEqual(sc.main(["set", "Apps: Terminal", "SUPER + F5"]), {"ok": True})
        self.assertEqual(sc.STATE.read_text(), "Apps: Terminal\tSUPER + F5\n")
        self.assertEqual(sc.main(["reset", "Apps: Terminal"]), {"ok": True})
        self.assertEqual(sc.STATE.read_text(), "")

    def test_taken_keys_need_a_yes(self):
        self.assertEqual(sc.main(["set", "Windows: Close", "SHIFT + SUPER + X"]), {"ok": True})
        self.assertEqual(sc.main(["set", "Apps: Terminal", "super + ctrl + d"]), {"holder": "Draw"})
        self.assertNotIn("Terminal", sc.STATE.read_text())
        self.assertEqual(sc.main(["set", "Apps: Terminal", "super + ctrl + d", "--take"]), {"ok": True})

    def test_its_own_second_keys_are_free_for_it(self):
        self.assertEqual(sc.main(["set", "Apps: Terminal", "SUPER + T"]), {"ok": True})

    def test_fixed_and_unfit_keys_are_refused(self):
        self.assertIn("always keeps", sc.main(["set", "Apps: Terminal", "SUPER + left", "--take"])["error"])
        for keys in ("a", "CTRL + C", "SHIFT + a", "SUPER", "SUPER + a\tb", 'SUPER + "x"'):
            self.assertIn("error", sc.main(["set", "Apps: Terminal", keys]), keys)
        self.assertIn("error", sc.main(["set", "Arrange: Focus ← → ↑ ↓", "SUPER + F5"]))
        self.assertFalse(sc.STATE.exists())

    def test_every_action_has_its_own_name(self):
        """The choice is saved under it, so two alike would change together."""
        text, section, seen = (ROOT / "hypr/keybinds.lua").read_text(), "General", set()
        for line in text.splitlines():
            if m := re.match(r'group\("(.+)"\)', line):
                section = m[1]
            elif m := re.match(r'key\("[^"]+", .*?, "([^"]+)"(?:, .*)?\)$', line):
                name = f"{section}: {m[1]}"
                self.assertNotIn(name, seen)
                seen.add(name)
        self.assertGreater(len(seen), 80)
        for of in re.findall(r' of = "([^"]+)"', text):
            self.assertIn(of, seen)

    def test_binds_are_let_go_by_name(self):
        """bind:unbind() drops all binds on those keys; calling the next one's crashes Hyprland 0.56."""
        code = [l.split("--")[0] for l in (ROOT / "hypr/keys.lua").read_text().splitlines()]
        self.assertFalse([l for l in code if ":unbind(" in l or ":remove(" in l])


if __name__ == "__main__":
    unittest.main()

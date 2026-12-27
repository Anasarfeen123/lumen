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


class Lead(unittest.TestCase):
    """Every shortcut leads somewhere: a shell action, a command the shell answers, a script."""
    keys = (HYPR / "keybinds.lua").read_text()
    qml = {f: f.read_text() for f in (HYPR.parent / "shell").rglob("*.qml")}

    def test_shell_actions_exist(self):
        have = {n for t in self.qml.values() for g in re.findall(r"GlobalShortcut\s*\{.*", t) for n in re.findall(r'name: "(\w+)"', g)}
        for t in self.qml.values():
            have |= set(re.findall(r'GlobalShortcut\s*\{[^}]*?name: "(\w+)"', t, re.S))
        self.assertEqual(set(re.findall(r'global\("lumen:(\w+)"\)', self.keys)) - have, set())

    def test_commands_exist(self):
        have = {}
        for t in self.qml.values():
            for block in t.split("IpcHandler {")[1:]:
                target = re.search(r'target: "(\w+)"', block)
                if target:
                    for name, args in re.findall(r"function (\w+)\(([^)]*)\)", block):
                        have.setdefault((target[1], name), len([a for a in args.split(",") if a.strip()]))
        used = []
        for m in re.finditer(r"""\bipc \.\. (?:"([^"]*)"|'([^']*)')""", self.keys):
            target, _, rest = (m[1] or m[2]).split("||")[0].strip().partition(" ")
            if rest:
                name, _, rest = rest.partition(" ")
                used.append((target, name, rest))
        used += [("keys", n, "") for n in re.findall(r'\bhw \.\. "(\w+)"', self.keys)]
        self.assertGreater(len(used), 30)
        for target, name, rest in used:
            self.assertIn((target, name), have)
            args = len(re.findall(r"'[^']*'|\"[^\"]*\"|[^\s'\"]+", rest))
            self.assertEqual(args, have[(target, name)], f"{target} {name}")

    def test_programs_exist_in_the_repo(self):
        for folder, name in re.findall(r'\b(bin|scripts) \.\. "/([\w.-]+)', self.keys):
            f = HYPR.parent / folder / name
            self.assertTrue(f.exists() and f.stat().st_mode & 0o111, str(f))

    def test_no_shortcut_twice(self):
        seen = {}
        for combo, line in re.findall(r'^key\("([^"]+)"(.*)$', self.keys, re.M):
            k = ("+".join(sorted(p.strip().lower() for p in combo.split("+"))), "release = true" in line)
            self.assertNotIn(k, seen)
            seen[k] = line


if __name__ == "__main__":
    unittest.main()

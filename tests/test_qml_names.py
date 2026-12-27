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

    def test_theme_icons_load_on_the_main_thread(self):
        """KDE's icon loader isn't thread-safe: an icon loaded in the background while another
        loads in front crashed the shell (KIconLoaderPrivate::drawOverlays)."""
        shell, bad = Path(__file__).parent.parent / "shell", []
        for f in shell.rglob("*.qml"):
            for m in re.finditer(r"\b(?:Icon)?Image \{(?:[^{}]|\{[^{}]*\})*\}", f.read_text()):
                b = m.group(0)
                if re.search(r"asynchronous: true", b) and (b.startswith("Icon") or re.search(r"source:.*[iI]con", b)):
                    bad.append(f"{f.relative_to(shell)}: {b[:60]}")
        self.assertEqual(bad, [])

    def test_every_called_function_exists(self):
        """Halo.say called react() after it was removed: happy and worried cards were never spoken."""
        shell = Path(__file__).parent.parent / "shell"
        src = {f: f.read_text() for f in shell.rglob("*.qml")}
        named = lambda s: set(re.findall(r"function\s+(\w+)\s*\(|signal\s+(\w+)|(?:const|let|var)\s+(\w+)\s*=|property\s+[\w<>.]+\s+(\w+)|[,{]\s*(\w+)\s*=\s*\(", s))
        flat = lambda s: {n for t in named(s) for n in t if n}
        types = {f.stem: flat(s) for f, s in src.items()}
        # the language's own, and what Qt's and Quickshell's types bring
        known = set("""if for while switch catch function return typeof parseInt parseFloat isNaN isFinite encodeURI encodeURIComponent decodeURIComponent
            escape unescape eval qsTr reload text setText writeAdapter restart start stop write search destroy respond abort clicked mapToItem mapFromItem
            requestPaint getContext itemAt positionViewAtIndex positionViewAtEnd forceActiveFocus""".split())
        bad = []
        for f, s in src.items():
            c = re.sub(r"/\*.*?\*/", "", s, flags=re.S)
            c = re.sub(r"(?<=[=(,?&|!:\[ ])/(?![/*\s])(?:\[(?:\\.|[^\]\\\n])*\]|\\.|[^/\\\n\[])+/[gimsuy]*", "0", c)
            c = re.sub(r"(?m)(^|\s)//.*$", "", c)
            c = re.sub(r'"(?:[^"\\\n]|\\.)*"|\'(?:[^\'\\\n]|\\.)*\'|`(?:[^`\\]|\\.)*`', '""', c)
            have = flat(s) | known
            for t in re.findall(r"\b([A-Z]\w+)\s*\{", c):
                have |= types.get(t, set())
            args = " ".join(re.findall(r"\(([^()]*)\)\s*(?:=>|\{|:)", c) + re.findall(r"(\w+)\s*=>", c))
            have |= set(re.findall(r"\w+", args))
            bad += [f"{f.relative_to(shell)}: {n}()" for n in re.findall(r"(?<![\w.$?])([a-z]\w*)\(", c) if n not in have]
        self.assertEqual(sorted(set(bad)), [])


if __name__ == "__main__":
    unittest.main()

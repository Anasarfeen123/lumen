"""Window layouts, games and sound presets: the parts that can be checked without a desktop."""
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace('-', '_'), ROOT / 'scripts' / (name + '.py'))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class LayoutTest(unittest.TestCase):
    def setUp(self):
        self.restore = load('snapshot-restore')

    def test_claims_the_window_already_in_place_first(self):
        want = [{'class': 'kitty', 'workspace': 2}, {'class': 'kitty', 'workspace': 1}, {'class': 'gimp', 'workspace': 1}]
        have = [{'class': 'kitty', 'address': 'a', 'workspace': {'id': 1}}, {'class': 'kitty', 'address': 'b', 'workspace': {'id': 5}}]
        got = self.restore.claim(want, have)
        self.assertEqual({i: c['address'] for i, c in got.items()}, {1: 'a', 0: 'b'})

    def test_swaps_reach_the_saved_order(self):
        order, want = list('cabd'), list('abcd')
        for a, b in self.restore.swaps(order, want):
            i, j = order.index(a), order.index(b)
            order[i], order[j] = b, a
        self.assertEqual(order, want)

    def test_folder_names_are_quoted(self):
        self.assertEqual(self.restore.command({'class': 'kitty', 'cwd': "/a b/$(x)"}), "kitty --directory '/a b/$(x)'")


class GamesTest(unittest.TestCase):
    def test_finds_installed_steam_games_and_skips_tools(self):
        with tempfile.TemporaryDirectory() as home:
            apps = Path(home) / '.local/share/Steam/steamapps'
            apps.mkdir(parents=True)
            (apps / 'libraryfolders.vdf').write_text(f'"libraryfolders"\n{{\n\t"0"\n\t{{\n\t\t"path"\t\t"{apps.parent}"\n\t}}\n}}\n')
            for gid, name, flags in (('10', 'Real Game', 4), ('20', 'Proton 9.0', 4), ('30', 'Half Downloaded', 1026)):
                (apps / f'appmanifest_{gid}.acf').write_text(f'"AppState"\n{{\n\t"appid"\t\t"{gid}"\n\t"name"\t\t"{name}"\n\t"StateFlags"\t\t"{flags}"\n}}\n')
            out = subprocess.run([sys.executable, str(ROOT / 'scripts/games.py'), 'list'], capture_output=True, text=True,
                                 env={**os.environ, 'LUMEN_GAMES_HOME': home, 'HOME': home}).stdout
        self.assertEqual([g['name'] for g in json.loads(out)], ['Real Game'])


class SoundPresetTest(unittest.TestCase):
    def test_the_menu_and_the_script_agree(self):
        script = json.loads(subprocess.run([sys.executable, str(ROOT / 'scripts/sound-preset.py'), 'list'], capture_output=True, text=True).stdout)
        ids = script if isinstance(script, dict) else [p['id'] if isinstance(p, dict) else p for p in script]
        qml = (ROOT / 'shell/services/SoundPresets.qml').read_text()
        menu = re.findall(r'id: "(\w+)", label', qml)
        self.assertEqual(sorted(set(menu) - {'off'}), sorted(ids))


class BarTest(unittest.TestCase):
    """The bar once shipped with a made-up battery level, left over from taking pictures."""

    def test_status_shows_live_values(self):
        source = (ROOT / 'shell/modules/bar/StatusPill.qml').read_text()
        for live in ('Math.round(Battery.percentage * 100)', 'Battery.forecastText', 'Network.ssid'):
            self.assertIn(live, source)
        self.assertNotRegex(source, r'More \{\s*text: "[^"]')
        self.assertNotRegex(source, r'&& false|\|\| true')


class LegibilityTest(unittest.TestCase):
    """Panels are read over whatever is behind them, a white page included."""

    def test_panels_have_a_floor(self):
        source = (ROOT / 'theme/build.py').read_text()
        floor = float(re.search(r'"panel_alpha": ([\d.]+) if dark', source).group(1))
        self.assertGreaterEqual(floor, 0.8)


if __name__ == '__main__':
    unittest.main()

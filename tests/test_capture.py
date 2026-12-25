"""Screenshots and recordings: scripts/capture.py and scripts/screen-record.sh."""
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('capture', ROOT / 'scripts/capture.py')
capture = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(capture)

try:
    from PIL import Image
except ImportError:
    Image = None


class CaptureTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.env = patch.dict(os.environ, XDG_RUNTIME_DIR=str(self.dir))
        self.env.start()
        self.addCleanup(self.tmp.cleanup)
        self.addCleanup(self.env.stop)

    def test_never_overwrites(self):
        (self.dir / 'a.png').touch()
        (self.dir / 'a-2.png').touch()
        self.assertEqual(capture.free_name(self.dir / 'a.png').name, 'a-3.png')
        self.assertEqual(capture.free_name(self.dir / 'b.png').name, 'b.png')

    def test_only_its_own_stills(self):
        for path in (self.dir / 'elsewhere', capture.runtime(), capture.runtime() / '../elsewhere'):
            with self.assertRaises(ValueError):
                capture.private(path)
        with self.assertRaises(ValueError):
            capture.clean(str(self.dir))

    @unittest.skipUnless(Image, 'Pillow is not installed')
    def test_crop_is_exact_and_stays_inside(self):
        folder = capture.runtime() / 'one'
        folder.mkdir()
        still = Image.new('RGB', (200, 100), 'red')
        still.paste('blue', (50, 20, 80, 40))
        still.save(folder / '0.ppm')
        out = capture.crop(str(folder / '0.ppm'), '50', '20', '30', '20', 'temp')
        self.assertEqual((out['width'], out['height']), (30, 20))
        with Image.open(out['path']) as piece:
            self.assertEqual(piece.getcolors(), [(600, (0, 0, 255))])
        out = capture.crop(str(folder / '0.ppm'), '-10', '-10', '500', '500', 'temp')
        self.assertEqual((out['width'], out['height']), (200, 100))
        with self.assertRaises(ValueError):
            capture.crop(str(folder / '0.ppm'), '300', '20', '30', '20', 'temp')

    def test_trim_limits(self):
        with patch.object(capture, 'probe', return_value=dict(seconds=90)):
            self.assertEqual(capture.span('x', '-3', '400'), (0.0, 90))
            with self.assertRaises(ValueError):
                capture.span('x', '5', '5.1')
            with self.assertRaises(ValueError):
                capture.gif('x.mp4')


class RecorderTest(unittest.TestCase):
    script = (ROOT / 'scripts/screen-record.sh').read_text()

    def fitted(self, size, scale=1):
        """The size a recording is scaled to, for a monitor at `scale`."""
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp) / 'hyprctl'
            fake.write_text("#!/bin/sh\necho '" + json.dumps([dict(name='A', x=0, y=0, width=3840, height=2160, scale=scale)]) + "'\n")
            fake.chmod(0o755)
            function = re.search(r'^fitted\(\) \{.*?^\}', self.script, re.S | re.M)[0]
            out = subprocess.run(['sh', '-c', f'{function}\nTARGET_FLAG=-g; TARGET="10,10 {size}"; fitted'], capture_output=True, text=True,
                                 env=dict(os.environ, PATH=f'{tmp}:{os.environ["PATH"]}')).stdout
        w, h = re.search(r'w=(\d+):h=(\d+)', out).groups()
        return int(w), int(h)

    def test_whole_blocks_and_same_shape(self):
        """AMD's AV1 encoder pads anything else with black bars."""
        for w, h in ((800, 460), (760, 420), (333, 777), (1920, 1080), (1366, 768), (101, 57)):
            W, H = self.fitted(f'{w}x{h}')
            self.assertEqual((W % 64, H % 16), (0, 0))
            self.assertAlmostEqual((W / H) / (w / h), 1, delta=0.02 if w > 200 else 0.12)
            self.assertGreaterEqual(W, w)
        self.assertGreaterEqual(self.fitted('800x460', 1.5)[0], 1200)       # real pixels on a scaled monitor

    def test_computer_sound_is_not_the_microphone(self):
        self.assertRegex(self.script, r'computer\)\s*from=\$\(pactl get-default-sink[^\n]*\.monitor')
        self.assertNotRegex(self.script, r'--audio "\$@"')


if __name__ == '__main__':
    unittest.main()

"""What the phone may press here: written the way KDE Connect reads it (QSettings), keeping your own commands."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
try:
    from PyQt6.QtCore import QByteArray, QSettings
except ImportError:
    QSettings = None


@unittest.skipUnless(QSettings and shutil.which("kdeconnect-cli"), "needs PyQt6 and KDE Connect")
class Commands(unittest.TestCase):
    def test_on_off_keeps_yours(self):
        tmp = tempfile.mkdtemp(prefix="lumen-link-")
        self.addCleanup(shutil.rmtree, tmp)
        path = Path(tmp) / "kdeconnect/testphone/kdeconnect_runcommand/config"
        path.parent.mkdir(parents=True)
        mine = {"_a_": {"name": "Größe \"x\"", "command": "echo \"a\\b\"; ls, 'c'"}}
        q = QSettings(str(path), QSettings.Format.IniFormat)
        q.setValue("commands", QByteArray(json.dumps(mine, ensure_ascii=False).encode()))
        q.setValue("other", 3)
        q.sync()
        env = {**os.environ, "XDG_CONFIG_HOME": tmp, "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent"}

        def link(what):
            r = subprocess.run([ROOT / "scripts/link.sh", "commands", "testphone", what], env=env, capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            return r.stdout.strip()

        def read():
            s = QSettings(str(path), QSettings.Format.IniFormat)
            self.assertEqual(int(s.value("other")), 3)
            return json.loads(bytes(s.value("commands")).decode())
        self.assertEqual(link("status"), "off")
        link("on")
        link("on")
        self.assertEqual(link("status"), "on")
        got = read()
        self.assertEqual(got["_a_"]["command"], mine["_a_"]["command"])
        self.assertEqual(len(got), 6)
        self.assertTrue(got["lumen-lock"]["command"].endswith("remote lock testphone"))
        link("off")
        self.assertEqual(list(read()), ["_a_"])


if __name__ == "__main__":
    unittest.main()

"""scripts/updates.sh check: never wait forever behind another package manager.

A dnf install left open at its y/N prompt holds dnf's lock, and the check used
to wait behind it with no limit, leaving Settings on "Checking…". Stand-ins for
pgrep, dnf and flatpak keep this off the real package manager.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("jq"), "updates.sh needs jq")
class UpdateCheckTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.bin = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def tool(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/sh\n" + body + "\n")
        path.chmod(0o755)

    def check(self):
        env = dict(os.environ, PATH=f"{self.bin}:{os.environ['PATH']}", XDG_RUNTIME_DIR=self.temp.name)
        result = subprocess.run([str(ROOT / "scripts/updates.sh"), "check"], env=env, capture_output=True, text=True, timeout=30)
        return json.loads(result.stdout)

    def test_another_package_manager_running_is_reported_at_once(self):
        self.tool("pgrep", '[ "$2" = dnf ] && exit 0; exit 1')
        self.tool("dnf", "sleep 600")           # would hang if it were ever called
        self.assertIn("Another package install", self.check()["error"])

    def test_updates_are_listed(self):
        self.tool("pgrep", "exit 1")
        self.tool("dnf", 'case "$1" in check-upgrade) printf "\\nkernel.x86_64  6.18.1-200.fc44  updates\\nzlib.x86_64  1.3-2.fc44  updates\\n"; exit 100 ;;'
                         ' advisory) echo "[]" ;; esac')
        self.tool("flatpak", "exit 0")
        result = self.check()
        self.assertEqual([p["name"] for p in result["dnf"]], ["kernel", "zlib"])
        self.assertTrue(result["reboot"])

    def test_months_of_advisories_fit(self):
        self.tool("pgrep", "exit 1")
        self.tool("dnf", 'case "$1" in check-upgrade) echo "zlib.x86_64  1.3-2.fc44  updates"; exit 100 ;; advisory)'
                         ' awk \'BEGIN { printf "["; for (i = 0; i < 9000; i++) printf "{\\"type\\":\\"security\\",\\"nevra\\":\\"other-%d-1.fc44.x86_64\\"},", i;'
                         ' print "{\\"type\\":\\"security\\",\\"nevra\\":\\"zlib-1.3-2.fc44.x86_64\\"}]" }\' ;; esac')
        self.tool("flatpak", "exit 0")
        self.assertTrue(self.check()["dnf"][0]["security"])

    def test_a_question_about_a_key_never_hangs_the_check(self):
        self.tool("pgrep", "exit 1")
        self.tool("dnf", 'case "$1" in check-upgrade) echo " Some Repo   100% | 1.0 KiB/s | 1.0 KiB | 00m01s" >&2; read answer && [ "$answer" = y ] ||'
                         ' echo ">>> repomd.xml GPG signature verification error: Signing key not found" >&2;'
                         ' printf "zlib.x86_64  1.3-2.fc44  updates\\nObsoleting packages\\nold.x86_64  1.0-1.fc44  updates\\n"; exit 100 ;; advisory) echo "[]" ;; esac')
        self.tool("flatpak", "exit 0")
        result = self.check()
        self.assertEqual(result["unread"], ["Some Repo"])
        self.assertEqual([p["name"] for p in result["dnf"]], ["zlib"])


if __name__ == "__main__":
    unittest.main()

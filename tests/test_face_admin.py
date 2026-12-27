"""Face ID for sudo and admin prompts: the helper's edits, on copies of the system's files."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SUDO = "#%PAM-1.0\nauth       include      system-auth\naccount    include      system-auth\n"
CONF = "[auth]\nabort_if_ssh = true\nrequire_confirmation_elevation = false\n[liveness]\nenabled = true\nthreshold = 0.8\n"


@unittest.skipUnless(Path("/usr/lib64/security/pam_gaze.so").exists(), "needs Gaze")
class FaceAdmin(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp(prefix="lumen-face-"))
        self.addCleanup(shutil.rmtree, self.root)
        for p, text in (("etc/pam.d/sudo", SUDO), ("usr/lib/pam.d/polkit-1", SUDO), ("etc/gaze/config.toml", CONF)):
            (self.root / p).parent.mkdir(parents=True, exist_ok=True)
            (self.root / p).write_text(text)

    def run_(self, *args):
        return subprocess.run(["sh", ROOT / "scripts/gaze-admin.sh", *args], env={**os.environ, "LUMEN_TEST_ROOT": str(self.root)}, capture_output=True, text=True)

    def test_sudo_on_twice_and_off(self):
        f = self.root / "etc/pam.d/sudo"
        for _ in range(2):
            r = self.run_("sudo", "on")
            self.assertEqual(r.returncode, 0, r.stderr)
        t = f.read_text()
        self.assertEqual(t.count("pam_gaze.so"), 1)
        self.assertLess(t.index("pam_faillock"), t.index("pam_gaze.so"))
        self.assertLess(t.index("pam_gaze.so"), t.index("system-auth"))         # the password path is still there
        self.assertIn("require_confirmation_elevation = true", (self.root / "etc/gaze/config.toml").read_text())
        self.assertEqual(self.run_("sudo", "off").returncode, 0)
        self.assertEqual(f.read_text(), SUDO)

    def test_prompts_file_comes_and_goes(self):
        f = self.root / "etc/pam.d/polkit-1"
        for _ in range(2):
            self.assertEqual(self.run_("prompts", "on").returncode, 0)
        self.assertEqual(f.read_text().count("pam_gaze.so"), 1)
        self.assertIn("system-auth", f.read_text())
        self.assertEqual(self.run_("prompts", "off").returncode, 0)
        self.assertFalse(f.exists())

    def test_refuses_what_it_does_not_know(self):
        (self.root / "etc/gaze/config.toml").write_text("[auth]\n")
        self.assertNotEqual(self.run_("sudo", "on").returncode, 0)
        self.assertEqual((self.root / "etc/pam.d/sudo").read_text(), SUDO)
        for bad in (("sudo", "maybe"), ("login", "on"), ("sudo",)):
            self.assertNotEqual(self.run_(*bad).returncode, 0)


if __name__ == "__main__":
    unittest.main()

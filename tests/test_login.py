"""The login screen: it loads in SDDM's own greeter, and installing it can be undone.

The root step runs as "root" in a throwaway copy of the system folders (bubblewrap); nothing real is touched.
"""
import os, pathlib, shutil, subprocess, tempfile, unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
THEME = ROOT / "theme/login"
ADMIN = ROOT / "scripts/login-admin.sh"


def theme_in(folder):
    folder.mkdir()
    for f in THEME.iterdir():
        shutil.copy(f, folder)
    (folder / "theme.conf.user").write_text("[General]\nbackground=background.jpg\nblurred=blurred.jpg\n")
    for f in ("background.jpg", "blurred.jpg"):
        subprocess.run(["magick", "-size", "64x36", "gradient:navy-black", str(folder / f)], check=True)


class Login(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp(prefix="lumen-login-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    @unittest.skipUnless(shutil.which("sddm-greeter-qt6") and shutil.which("magick"), "no SDDM here")
    def test_loads(self):
        theme_in(self.tmp / "t")
        env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
        r = subprocess.run(["timeout", "4", "sddm-greeter-qt6", "--test-mode", "--theme", str(self.tmp / "t")],
                           env=env, capture_output=True, text=True)
        said = [l for l in (r.stdout + r.stderr).splitlines() if "Main.qml:" in l or "Fallback" in l]
        self.assertEqual(said, [])

    @unittest.skipUnless(shutil.which("bwrap") and shutil.which("magick"), "needs bubblewrap")
    def test_install_and_undo(self):
        theme_in(self.tmp / "t")
        # no system bus in there: systemd's own offline mode makes the same links
        (self.tmp / "bin").mkdir()
        (self.tmp / "bin/systemctl").write_text('#!/bin/sh\nexec /usr/bin/systemctl --root=/ "$@"\n')
        (self.tmp / "bin/systemctl").chmod(0o755)
        script = r'''
set -e
mkdir -p /etc/systemd/system /etc/sddm.conf.d /var/lib/sddm
printf '[Theme]\nCurrent=mine\n' > /etc/sddm.conf
for u in sddm plasmalogin; do printf '[Service]\nExecStart=/bin/true\n[Install]\nAlias=display-manager.service\n' > /usr/lib/systemd/system/$u.service; done
ln -s /usr/lib/systemd/system/plasmalogin.service /etc/systemd/system/display-manager.service
dm() { basename "$(readlink /etc/systemd/system/display-manager.service)"; }
for n in 1 2; do sh "$1" theme "$2"; done        # twice: an update must not forget what was there first
echo "$(dm) $(grep Current /etc/sddm.conf.d/90-lumen.conf) $([ -e /etc/sddm.conf ] && echo old) $(ls /usr/share/sddm/themes/lumen | wc -l)"
sh "$1" remove
echo "$(dm) $(grep Current /etc/sddm.conf) $(ls /etc/sddm.conf.d /usr/share/sddm/themes | grep -c lumen)"
'''
        r = subprocess.run(["bwrap", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--unshare-user", "--uid", "0", "--gid", "0",
                            "--tmpfs", "/etc", "--tmpfs", "/var/lib", "--tmpfs", "/usr/share/sddm", "--tmpfs", "/usr/lib/systemd/system",
                            "--ro-bind", "/etc/passwd", "/etc/passwd", "--ro-bind", "/etc/group", "/etc/group",
                            "--ro-bind-try", "/etc/alternatives", "/etc/alternatives", "--ro-bind-try", "/etc/ld.so.cache", "/etc/ld.so.cache",
                            "--setenv", "PATH", f"{self.tmp}/bin:/usr/bin:/usr/sbin", "--unsetenv", "PKEXEC_UID", "--unsetenv", "SUDO_UID",
                            "sh", "-c", script, "sh", str(ADMIN), str(self.tmp / "t")], capture_output=True, text=True)
        if "isn't installed" in r.stderr or r.stderr.startswith("bwrap:"):
            self.skipTest(r.stderr.strip())
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(r.stdout.split("\n")[:5], ["ok", "ok", "sddm.service Current=lumen  6", "ok", "plasmalogin.service Current=mine 0"])

    def test_refuses(self):
        self.assertEqual(subprocess.run(["sh", str(ADMIN), "other"], capture_output=True).returncode, 2)
        if os.getuid():
            self.assertEqual(subprocess.run(["sh", str(ADMIN), "remove"], capture_output=True).returncode, 1)


if __name__ == "__main__":
    unittest.main()

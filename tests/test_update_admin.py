"""scripts/update-admin.sh: the one thing Lumen does as root keeps a copy first and takes nothing but its two words."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class UpdateAdmin(unittest.TestCase):
    def run_it(self, *args, fs="btrfs", snapshot=0, old=(), installs=True, code=0):
        with tempfile.TemporaryDirectory() as t:
            t = Path(t)
            keep = t / "restore"
            for name in old:
                (keep / name).mkdir(parents=True)
            script = t / "update-admin.sh"
            script.write_text((ROOT / "scripts/update-admin.sh").read_text().replace("dir=/.lumen-restore", f"dir={keep}"))
            for name, body in {"id": "echo 0", "stat": f"echo {fs}", "dnf": f'echo "dnf $*" >> {t}/log; {"touch " + str(t) + "/new;" if installs else ""} exit {code}',
                               "rpm": f'echo "a 1 x"; [ -e {t}/new ] && echo "b 2 x"; echo "gpg-pubkey $$ x"',
                              
                               "btrfs": f'echo "btrfs $2" >> {t}/log; [ "$2" = snapshot ] && {{ [ {snapshot} = 0 ] && mkdir "$5"; exit {snapshot}; }}; rmdir "$3"'}.items():
                (t / name).write_text(f"#!/bin/sh\n{body}\n")
                (t / name).chmod(0o755)
            r = subprocess.run(["sh", str(script), *args], env=dict(os.environ, PATH=f"{t}:{os.environ['PATH']}"), capture_output=True, text=True)
            log = (t / "log").read_text().splitlines() if (t / "log").exists() else []
            return r, log, sorted(p.name for p in keep.iterdir()) if keep.exists() else []

    def test_nothing_else_is_accepted(self):
        for args in ((), ("remove",), ("upgrade", "x"), ("hold", "--exclude=x")):
            r, log, _ = self.run_it(*args)
            self.assertEqual((r.returncode, log), (2, []), args)

    def test_a_copy_comes_first_and_two_are_kept(self):
        r, log, kept = self.run_it("upgrade", old=("2026-01-01_000000", "2026-02-01_000000"))
        self.assertEqual(log, ["btrfs snapshot", "btrfs delete", "dnf upgrade --refresh -y"])
        self.assertEqual(len(kept), 2)
        self.assertNotIn("2026-01-01_000000", kept)

    def test_hold_leaves_hyprland_and_quickshell(self):
        _, log, _ = self.run_it("hold", fs="ext2/ext3")
        self.assertEqual(len(log), 1)
        self.assertIn("--exclude=hypr*,aquamarine*", log[0])

    def test_no_copy_is_said_and_no_old_one_is_lost(self):
        r, log, kept = self.run_it("upgrade", snapshot=1, old=("2026-01-01_000000", "2026-02-01_000000", "2026-03-01_000000"))
        self.assertIn("without one", r.stdout)
        self.assertEqual(len(kept), 3)
        self.assertEqual(log[-1], "dnf upgrade --refresh -y")

    def test_an_update_that_installs_nothing_has_failed(self):
        self.assertEqual(self.run_it("hold")[0].returncode, 0)
        r, _, _ = self.run_it("hold", installs=False)       # a new key alone doesn't count
        self.assertEqual(r.returncode, 1)
        self.assertIn("Nothing was installed", r.stderr)
        self.assertEqual(self.run_it("upgrade", code=7)[0].returncode, 7)


if __name__ == "__main__":
    unittest.main()

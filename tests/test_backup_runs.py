"""Backups started from Settings must survive Settings, and say when a run died.

Settings used to run backups as a child of the Backup page, so closing Settings
or opening another page killed them half-way, and nothing recorded it. These
checks run backup.sh and cloud-backup.sh in a throwaway home and state folder;
nothing touches your real backups. The cloud checks use a local rclone remote.
"""
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
BACKUP = ROOT / "scripts/backup.sh"
CLOUD = ROOT / "scripts/cloud-backup.sh"


def wait_until(check, timeout=30):
    deadline = time.time() + timeout
    while time.time() < deadline:
        if check():
            return True
        time.sleep(0.2)
    return False


class Sandbox:
    def __init__(self):
        self.temp = tempfile.TemporaryDirectory(prefix="lumen-backup-")
        self.base = Path(self.temp.name)
        self.home = self.base / "home"
        (self.home / "Documents").mkdir(parents=True)
        (self.home / "Documents" / "notes.txt").write_text("keep me\n")
        self.dest = self.base / "drive"
        self.dest.mkdir()
        self.bin = self.base / "bin"
        self.bin.mkdir()
        (self.base / "rclone.conf").write_text("[testcloud]\ntype = local\n")
        self.env = dict(os.environ, HOME=str(self.home), XDG_STATE_HOME=str(self.base / "state"),
                        LUMEN_ROOT=str(ROOT), RCLONE_CONFIG=str(self.base / "rclone.conf"))
        self.env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)

    def stall(self, tool, real=None):
        """A stand-in that hangs where the real tool would copy."""
        script = self.bin / tool
        if real:
            script.write_text(f'#!/bin/sh\n[ "$1" = copy ] && exec sleep 120\nexec {real} "$@"\n')
        else:
            script.write_text("#!/bin/sh\nexec sleep 120\n")
        script.chmod(0o755)
        self.env["PATH"] = f"{self.bin}:{os.environ['PATH']}"

    def run(self, script, *args):
        # From inside the sandbox: a local rclone remote resolves relative paths here
        result = subprocess.run([str(script), *args], env=self.env, cwd=self.base,
                                capture_output=True, text=True, timeout=60)
        lines = [json.loads(l) for l in result.stdout.splitlines() if l.startswith("{")]
        return lines[-1] if lines else {}

    def kill_run(self, script):
        """Kill a detached run with everything it started, as a logout or crash would."""
        found = subprocess.run(["pgrep", "-f", f"{script} run"], capture_output=True, text=True).stdout.split()
        pids = [p for p in found if f"XDG_STATE_HOME={self.env['XDG_STATE_HOME']}".encode() in Path(f"/proc/{p}/environ").read_bytes()]
        self.assert_true(pids, "no detached run to kill")
        os.killpg(os.getpgid(int(pids[0])), signal.SIGKILL)

    def assert_true(self, value, message):
        if not value:
            raise AssertionError(message)

    def cleanup(self):
        for script in (BACKUP, CLOUD):
            for pid in subprocess.run(["pgrep", "-f", f"{script} run"], capture_output=True, text=True).stdout.split():
                try:
                    if f"XDG_STATE_HOME={self.env['XDG_STATE_HOME']}".encode() in Path(f"/proc/{pid}/environ").read_bytes():
                        os.killpg(os.getpgid(int(pid)), signal.SIGKILL)
                except (FileNotFoundError, ProcessLookupError, PermissionError):
                    pass
        self.temp.cleanup()


@unittest.skipUnless(shutil.which("rsync") and shutil.which("jq") and shutil.which("setsid") and shutil.which("flock"),
                     "backups need rsync, jq, setsid and flock")
class DriveBackupTest(unittest.TestCase):
    def setUp(self):
        self.box = Sandbox()
        self.box.run(BACKUP, "init")
        self.box.run(BACKUP, "set-dest", str(self.box.dest))

    def tearDown(self):
        self.box.cleanup()

    def status(self):
        return self.box.run(BACKUP, "status")

    def test_start_returns_and_the_backup_finishes_on_its_own(self):
        self.assertEqual(self.box.run(BACKUP, "start"), {"st": "started"})
        self.assertTrue(wait_until(lambda: not self.status()["running"]), "the backup never finished")
        status = self.status()
        self.assertTrue(status["last"]["ok"], status)
        self.assertEqual(status["progress"]["st"], "done")
        self.assertFalse(status["interrupted"])
        snapshot = self.box.dest / "Lumen Backups"
        self.assertTrue(list(snapshot.glob("*/*/Documents/notes.txt")), "the file was not backed up")

    def test_a_second_start_is_refused_while_one_runs(self):
        self.box.stall("rsync")
        self.box.run(BACKUP, "start")
        self.assertTrue(wait_until(lambda: self.status()["running"]))
        self.assertEqual(self.box.run(BACKUP, "start"), {"e": "A backup is already running."})

    def test_a_run_that_dies_is_reported_as_interrupted(self):
        self.box.stall("rsync")
        self.box.run(BACKUP, "start")
        self.assertTrue(wait_until(lambda: self.status()["running"]))
        self.assertTrue(wait_until(lambda: "started" in json.loads((self.box.base / "state/lumen/backup.json").read_text())))
        self.box.kill_run(BACKUP)
        self.assertTrue(wait_until(lambda: not self.status()["running"]))
        self.assertTrue(self.status()["interrupted"])

    def test_start_without_a_drive_says_so(self):
        self.box.dest.rmdir()
        self.assertEqual(self.box.run(BACKUP, "start"), {"e": "The backup drive isn't connected."})


@unittest.skipUnless(shutil.which("rclone") and shutil.which("jq") and shutil.which("setsid") and shutil.which("flock"),
                     "cloud backups need rclone, jq, setsid and flock")
class CloudBackupTest(unittest.TestCase):
    def setUp(self):
        self.box = Sandbox()
        self.box.run(BACKUP, "init")
        subprocess.run([str(CLOUD), "set", "testcloud:", "cloud"], env=self.box.env, cwd=self.box.base,
                       check=True, capture_output=True)

    def tearDown(self):
        self.box.cleanup()

    def status(self):
        return self.box.run(CLOUD, "status")

    def test_start_returns_and_the_upload_finishes_on_its_own(self):
        self.assertEqual(self.box.run(CLOUD, "start"), {"st": "started"})
        self.assertTrue(wait_until(lambda: not self.status()["running"]), "the cloud backup never finished")
        status = self.status()
        self.assertTrue(status["cloud"]["last"]["ok"], status)
        self.assertFalse(status["interrupted"])
        self.assertEqual((self.box.base / "cloud/current/Documents/notes.txt").read_text(), "keep me\n")
        self.assertTrue((self.box.base / "state/lumen/cloud-backup.log").exists(), "the log must outlive a reboot")

    def test_a_second_start_is_refused_and_a_dead_run_is_reported(self):
        self.box.stall("rclone", real=shutil.which("rclone"))
        self.box.run(CLOUD, "start")
        self.assertTrue(wait_until(lambda: self.status()["running"]))
        self.assertEqual(self.box.run(CLOUD, "start"), {"e": "A cloud backup is already running."})
        self.box.kill_run(CLOUD)
        self.assertTrue(wait_until(lambda: not self.status()["running"]))
        self.assertTrue(self.status()["interrupted"])

    def test_flags_google_drive_on_the_shared_client_id(self):
        (self.box.base / "rclone.conf").write_text("[testcloud]\ntype = local\n\n[gd]\ntype = drive\n\n[own]\ntype = drive\nclient_id = mine\n")
        remotes = {r["name"]: r["sharedClientId"] for r in self.status()["remotes"]}
        self.assertEqual(remotes, {"testcloud": False, "gd": True, "own": False})


if __name__ == "__main__":
    unittest.main()

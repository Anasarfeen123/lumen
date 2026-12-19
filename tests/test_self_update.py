"""Updater integration tests use local git repositories and private state only."""
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

SOURCE = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("git") and shutil.which("jq") and shutil.which("flock"), "git, jq and flock required")
class SelfUpdateTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.origin = self.base / "origin"
        self.installed = self.base / "installed"
        self.runtime = self.base / "run"
        self.runtime.mkdir()
        self.state = self.base / "state"
        self.env = dict(os.environ, XDG_RUNTIME_DIR=str(self.runtime), XDG_STATE_HOME=str(self.state),
                        LUMEN_ROOT=str(self.installed), GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
                        GIT_AUTHOR_NAME="Lumen test", GIT_AUTHOR_EMAIL="test@example.invalid",
                        GIT_COMMITTER_NAME="Lumen test", GIT_COMMITTER_EMAIL="test@example.invalid")
        self.git(self.base, "init", "-b", "main", str(self.origin))
        for name in ("scripts/lumen-self-update.sh", "scripts/validate-update.py", "bin/lumen"):
            target = self.origin / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(SOURCE / name, target)
        (self.origin / "theme").mkdir()
        (self.origin / "theme/build.py").write_text('''from pathlib import Path
import os, sys, time
root = Path(__file__).resolve().parents[1]
if os.environ.get("LUMEN_TEST_GATE") and root.name != "installed":
    gate = Path(os.environ["LUMEN_TEST_GATE"])
    (gate / "ready").touch()
    while not (gate / "release").exists(): time.sleep(0.01)
if (root / "fail-all").exists(): sys.exit(1)
if "--check" not in sys.argv:
    out = root / "generated"
    out.mkdir(exist_ok=True)
    (out / "theme.txt").write_text("new")
    if root.name == "installed" and ((root / "fail-live").exists() or os.environ.get("LUMEN_TEST_LIVE_FAIL")):
        sys.exit(1)
''')
        (self.origin / "shell").mkdir()
        (self.origin / "shell/shell.qml").write_text("import QtQuick\nItem {}\n")
        (self.origin / ".gitignore").write_text("generated/\n")
        self.commit(self.origin)
        self.git(self.base, "clone", str(self.origin), str(self.installed))
        self.before = self.head()
        (self.installed / "generated").mkdir()
        (self.installed / "generated/theme.txt").write_text("original")
        self.rollback = self.state / "lumen/update-rollback"

    def git(self, folder, *args):
        return subprocess.run(["git", "-C", str(folder), *args], env=self.env,
                              check=True, capture_output=True, text=True).stdout.strip()

    def commit(self, folder):
        self.git(folder, "add", ".")
        self.git(folder, "commit", "-m", "test revision")
        return self.git(folder, "rev-parse", "HEAD")

    def head(self):
        return self.git(self.installed, "rev-parse", "HEAD")

    def publish(self, name="change.txt", content="change"):
        target = self.origin / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content)
        return self.commit(self.origin)

    def run_update(self, mode="apply", cli=False, extra_env=None):
        command = [str(self.installed / "bin/lumen"), "update", mode] if cli else [str(self.installed / "scripts/lumen-self-update.sh"), mode]
        result = subprocess.run(command, env=dict(self.env, **(extra_env or {})), capture_output=True, text=True, timeout=30)
        if cli:
            return result
        self.assertTrue(result.stdout.strip(), result.stderr)
        return result, json.loads(result.stdout.strip().splitlines()[-1])

    def assert_original(self):
        self.assertEqual(self.head(), self.before)
        self.assertEqual((self.installed / "generated/theme.txt").read_text(), "original")

    def test_update_validates_and_keeps_recovery_point(self):
        target = self.publish()
        result, data = self.run_update()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(data["state"], "updated")
        self.assertEqual(self.head(), target)
        self.assertEqual(self.rollback.read_text().split()[0], self.before)
        self.assertFalse([p for p in self.runtime.glob("lumen-update.*") if p.is_dir()])

    def test_python_syntax_failure_does_not_touch_checkout(self):
        self.publish("scripts/broken.py", "def (\n")
        result, data = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(data["state"], "failed")
        self.assert_original()
        self.assertFalse(self.rollback.exists())

    def test_shell_syntax_failure_does_not_touch_checkout(self):
        self.publish("scripts/broken.sh", "#!/bin/sh\nif then\n")
        result, _ = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assert_original()

    def test_staged_build_failure_does_not_touch_checkout(self):
        self.publish("fail-all")
        result, _ = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assert_original()

    def test_live_build_failure_restores_code_and_generated_theme(self):
        self.publish("fail-live")
        result, data = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(data["recovered"])
        self.assert_original()
        self.assertFalse(self.rollback.exists())

    def test_failed_update_preserves_previous_recovery_point(self):
        self.rollback.parent.mkdir(parents=True)
        self.rollback.write_text(self.before + " 123\n")
        self.publish("fail-live")
        self.run_update()
        self.assertEqual(self.rollback.read_text(), self.before + " 123\n")

    def test_dirty_checkout_is_preserved(self):
        self.publish()
        local = self.installed / "shell/shell.qml"
        local.write_text("my local changes")
        result, data = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(data["state"], "dirty")
        self.assertEqual(local.read_text(), "my local changes")
        self.assert_original()

    def test_diverged_history_is_preserved(self):
        self.publish()
        (self.installed / "local.txt").write_text("local")
        local_head = self.commit(self.installed)
        result, data = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(data["state"], "diverged")
        self.assertEqual(self.head(), local_head)

    def test_lock_does_not_overwrite_active_progress(self):
        progress = self.runtime / "lumen-self-update.json"
        progress.write_text('{"state":"validating"}')
        with (self.runtime / "lumen-self-update.lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            result, data = self.run_update("check")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(data["state"], "busy")
        self.assertEqual(json.loads(progress.read_text())["state"], "validating")

    def test_rollback_is_validated_and_rebuilt(self):
        self.publish()
        self.run_update()
        result, data = self.run_update("rollback")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(data["state"], "rolledback")
        self.assertEqual(self.head(), self.before)
        self.assertFalse(self.rollback.exists())

    def test_failed_rollback_restores_the_current_version(self):
        target = self.publish()
        self.run_update()
        result, data = self.run_update("rollback", extra_env={"LUMEN_TEST_LIVE_FAIL": "1"})
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(data["recovered"])
        self.assertEqual(self.head(), target)
        self.assertEqual(self.rollback.read_text().split()[0], self.before)

    def test_cli_returns_nonzero_on_update_failure(self):
        self.publish("fail-all")
        result = self.run_update(cli=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("failed validation", result.stdout)

    def test_stash_and_update_keeps_local_work(self):
        target = self.publish()
        (self.installed / "draft.txt").write_text("keep this draft")
        result, data = self.run_update("stash-apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(data["state"], "updated")
        self.assertEqual(self.head(), target)
        self.assertEqual(self.git(self.installed, "show", "stash@{0}^3:draft.txt"), "keep this draft")

    def paused_update(self):
        gate = self.base / "gate"
        gate.mkdir()
        process = subprocess.Popen([str(self.installed / "scripts/lumen-self-update.sh"), "apply"],
                                   env=dict(self.env, LUMEN_TEST_GATE=str(gate)),
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        def cleanup():
            (gate / "release").touch()
            if process.poll() is None:
                process.terminate()
            process.communicate(timeout=10)
        self.addCleanup(cleanup)
        deadline = time.monotonic() + 5
        while not (gate / "ready").exists() and process.poll() is None and time.monotonic() < deadline:
            time.sleep(0.01)
        self.assertTrue((gate / "ready").exists(), "Updater did not reach staged validation")
        return process, gate

    def test_edits_during_validation_are_preserved(self):
        self.publish()
        process, gate = self.paused_update()
        local = self.installed / "shell/shell.qml"
        local.write_text("edits made during validation")
        (gate / "release").touch()
        out, _ = process.communicate(timeout=10)
        self.assertNotEqual(process.returncode, 0)
        self.assertEqual(json.loads(out.splitlines()[-1])["state"], "dirty")
        self.assertEqual(local.read_text(), "edits made during validation")
        self.assert_original()

    def test_only_the_validated_revision_is_applied(self):
        validated = self.publish()
        process, gate = self.paused_update()
        self.publish("later.txt", "published while validation was running")
        (gate / "release").touch()
        out, err = process.communicate(timeout=10)
        self.assertEqual(process.returncode, 0, err + out)
        self.assertEqual(self.head(), validated)
        self.assertFalse((self.installed / "later.txt").exists())

    def test_unreachable_remote_preserves_installation(self):
        self.origin.rename(self.base / "offline-origin")
        result, data = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(data["state"], "offline")
        self.assert_original()


if __name__ == "__main__":
    unittest.main()

import importlib.util
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


agents = load("agents", "agents.py")
restore = load("snapshot_restore", "snapshot-restore.py")


class Agents(unittest.TestCase):
    def test_claude_sessions(self):
        start = agents.stat(os.getpid())[1]
        me = {"pid": os.getpid(), "procStart": start, "kind": "interactive", "cwd": "/p/shop", "name": "Fix it", "statusUpdatedAt": 5}
        with tempfile.TemporaryDirectory() as d:
            agents.CLAUDE = Path(d)
            for i, extra in enumerate(({"status": "busy"}, {"status": "waiting"}, {"status": "idle", "name": ""}, {"status": "shell"},
                                       {"status": "busy", "kind": "bg"}, {"status": "busy", "procStart": "1"}, {"status": "busy", "pid": 2 ** 30})):
                Path(d, f"{i}.json").write_text(json.dumps({**me, **extra}))
            Path(d, "half.json").write_text('{"pid":')
            got = list(agents.claude())
        self.assertEqual([(a["state"], a["name"]) for a in got], [("working", "Fix it"), ("waiting", "Fix it"), ("idle", "shop"), ("working", "Fix it")])
        self.assertIn(os.getpid(), got[0]["pids"])

    def test_codex_turns(self):
        ev = lambda t: '{"timestamp":"x","ordinal":1,"type":"event_msg","payload":{"type":"%s","turn_id":"1"}}\n' % t
        self.assertEqual(agents.turn(""), "idle")
        self.assertEqual(agents.turn(ev("task_started") + ev("token_count")), "working")
        self.assertEqual(agents.turn(ev("task_started") + ev("task_complete")), "idle")
        self.assertEqual(agents.turn(ev("task_started") + ev("turn_aborted")), "idle")


class Work(unittest.TestCase):
    def test_a_project_window_comes_back_whole(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d, "lumen/work/shop-1.kitty-session")
            f.parent.mkdir(parents=True)
            f.write_text("# /p/my shop\ncd /p/my shop\n")
            w = {"class": "kitty", "cwd": "", "cmd": ["kitty", "--directory", "/p/my shop", "--session", str(f)]}
            self.assertTrue(restore.command(w).endswith("work.sh again '/p/my shop'"))
            f.unlink()
            self.assertNotIn("work.sh", restore.command({**w, "cwd": "/p"}))

    def test_an_agent_that_changed_nothing_leaves_nothing(self):
        with tempfile.TemporaryDirectory() as d:
            repo, tools = Path(d, "shop"), Path(d, "bin")
            repo.mkdir(), tools.mkdir()
            git = lambda *a: subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", "-C", repo, *a], capture_output=True, text=True, check=True).stdout
            git("init", "-q"), git("commit", "-q", "--allow-empty", "-m", "x")
            env = {**os.environ, "PATH": f"{tools}:{os.environ['PATH']}", "SHELL": "/bin/true", "XDG_STATE_HOME": d}
            for body, copies in (("pwd", 0), ("echo x > made", 1)):
                (tools / "codex").write_text(f"#!/bin/sh\n{body}\n")
                (tools / "codex").chmod(0o755)
                subprocess.run([ROOT / "scripts/work.sh", "copy", repo, "codex"], env=env, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=20)
                self.assertEqual(len(git("worktree", "list").splitlines()) - 1, copies, body)
            self.assertFalse((repo / "made").exists())


if __name__ == "__main__":
    unittest.main()

"""Your server: reading its state, and backups that are whole, browsable and never touch your files.
"ssh" here is a stand-in that runs the command in a folder playing the server."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SERVER = ROOT / "scripts/server.py"
SSH = r'''#!/bin/bash
[ "$1" = -G ] && { echo "identityfile ${KEY:-/none}"; exit 0; }
[ -e "$FAKE/down" ] && { echo "ssh: connect to host: timed out" >&2; exit 255; }
[ -e "$FAKE/locked" ] && { echo "Permission denied (publickey)." >&2; exit 255; }
while [ $# -gt 0 ]; do case $1 in -o) shift 2;; -l) shift 2;; -*) shift;; *) break;; esac; done
shift
cd "$FAKE/home" && export HOME="$FAKE/home" && exec bash -c "$*"
'''


class Server(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="lumen-server-")
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name)
        self.home, self.fake, self.bin = base / "me", base / "fake", base / "bin"
        for d in (self.home / "Documents/venv", self.fake / "home", self.bin):
            d.mkdir(parents=True)
        (self.home / "Documents/a b.txt").write_text("one")
        (self.home / "Documents/same.txt").write_text("same")
        (self.home / "Documents/venv/big").write_text("x")
        self.state = self.home / ".local/state/lumen"
        (self.state / "ai").mkdir(parents=True)
        (self.state / "ai/gemini.key").write_text("secret")
        (self.state / "shell.json").write_text("{}")
        (self.state / "backup.json").write_text(json.dumps({"folders": [str(self.home / "Documents")], "exclude": ["node_modules"]}))
        for name, text in (("ssh", SSH), ("docker", "#!/bin/sh\nexit 1\n")):
            (self.bin / name).write_text(text)
            (self.bin / name).chmod(0o755)
        self.env = dict(os.environ, HOME=str(self.home), FAKE=str(self.fake), PATH=f"{self.bin}:{os.environ['PATH']}")
        for k in ("XDG_STATE_HOME", "HYPRLAND_INSTANCE_SIGNATURE"):
            self.env.pop(k, None)

    def run_it(self, *a):
        r = subprocess.run([str(SERVER), *a], env=self.env, capture_output=True, text=True, timeout=60)
        return json.loads(r.stdout)

    def conf(self):
        return json.loads((self.state / "server.json").read_text())

    def copies(self):
        d = next((self.fake / "home/lumen-backups").iterdir())
        return d, sorted(p for p in d.iterdir() if p.name[0] == "2" and p.is_dir())

    def test_state(self):
        self.assertEqual(self.run_it("status")["state"], "none")
        self.assertIn("error", self.run_it("set", "me@box; rm -rf /"))
        self.assertIn("error", self.run_it("set", "-oProxyCommand=x@y"))
        self.assertTrue(self.run_it("set", "me@box").get("ok"))
        s = self.run_it("status")
        self.assertEqual(s["state"], "ok")
        self.assertGreater(s["disk"], 0)
        (self.fake / "locked").touch()
        self.assertEqual(self.run_it("status")["state"], "login")
        # the same answer, but because the key's passphrase hasn't been typed yet
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "secret", "-f", str(self.home / "key")], check=True)
        self.env.update(KEY=str(self.home / "key"), SSH_AUTH_SOCK="/nowhere")
        self.assertEqual(self.run_it("status")["state"], "locked")

    def test_backup(self):
        self.run_it("set", "me@box")
        self.assertTrue(self.run_it("backup").get("ok"))
        d, (one,) = self.copies()
        self.assertEqual((one / "Documents/a b.txt").read_text(), "one")
        self.assertFalse((one / "Documents/venv").exists())
        self.assertTrue((one / ".local/state/lumen/shell.json").exists())
        self.assertFalse((one / ".local/state/lumen/ai/gemini.key").exists())
        self.assertEqual(d.stat().st_mode & 0o077, 0)
        # the next: a changed file is new, the rest is the same file on disk, a deleted one stays in the old copy
        old = one.rename(d / "2026-01-01_0000")
        (self.home / "Documents/a b.txt").write_text("two!")
        extra = self.home / "Documents/gone.txt"
        (old / "Documents/gone.txt").write_text("gone")
        for i in range(2, 17):
            (d / f"2025-01-{i:02d}_0000").mkdir()
        self.assertTrue(self.run_it("backup").get("ok"))
        d, all_ = self.copies()
        new = all_[-1]
        self.assertEqual(len(all_), 14)
        self.assertEqual((new / "Documents/a b.txt").read_text(), "two!")
        self.assertEqual((old / "Documents/a b.txt").read_text(), "one")
        self.assertEqual((new / "Documents/same.txt").stat().st_ino, (old / "Documents/same.txt").stat().st_ino)
        self.assertFalse((new / "Documents/gone.txt").exists() or extra.exists())
        # back again, next to your files, never over them
        r = self.run_it("restore", old.name, "Documents")
        self.assertEqual((Path(r["path"]) / "a b.txt").read_text(), "one")
        self.assertEqual((self.home / "Documents/a b.txt").read_text(), "two!")
        self.assertIn("error", self.run_it("restore", old.name, "../x"))

    def test_a_dropped_connection_leaves_the_last_copy(self):
        self.run_it("set", "me@box")
        self.run_it("backup")
        (self.fake / "down").touch()
        self.assertIn("error", self.run_it("backup"))
        self.assertEqual(len(self.copies()[1]), 1)
        self.assertTrue(self.conf()["backup"]["failed"])

    def test_by_itself_only_when_due(self):
        self.run_it("set", "me@box")
        self.assertEqual(self.run_it("backup", "--auto"), {"ok": True, "due": False})
        self.assertFalse((self.fake / "home/lumen-backups").exists())

    def test_a_phone_on_tailscale_is_linked_once(self):
        me = {"BackendState": "Running", "Self": {"UserID": 1}, "Peer": {
            "a": {"UserID": 1, "OS": "android", "HostName": "phone", "TailscaleIPs": ["100.64.0.9"], "Online": True},
            "b": {"UserID": 2, "OS": "android", "HostName": "not mine", "TailscaleIPs": ["100.64.0.8"], "Online": True},
            "c": {"UserID": 1, "OS": "linux", "HostName": "box", "TailscaleIPs": ["100.64.0.7"], "Online": True}}}
        (self.fake / "net.json").write_text(json.dumps(me))
        for name, text in (("tailscale", 'cat "$FAKE/net.json"'), ("kdeconnect-cli", "exit 0"),
                           ("busctl", 'case " $* " in *" set-property "*) echo "$*" >> "$FAKE/set";; *) echo "as 0";; esac')):
            (self.bin / name).write_text("#!/bin/sh\n" + text + "\n")
            (self.bin / name).chmod(0o755)
        for _ in range(2):
            r = subprocess.run([str(ROOT / "scripts/link.sh"), "tailnet"], env=self.env, capture_output=True, text=True, timeout=20)
        self.assertEqual([p["ip"] for p in json.loads(r.stdout)["phones"]], ["100.64.0.9"])
        self.assertEqual((self.fake / "set").read_text().count("\n"), 1)
        self.assertIn("customDevices as 1 100.64.0.9", (self.fake / "set").read_text())


if __name__ == "__main__":
    unittest.main()

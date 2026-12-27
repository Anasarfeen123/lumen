import importlib.util
import json
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("dev_list", Path(__file__).parent.parent / "scripts/dev-list.py")
dev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dev)


class DevList(unittest.TestCase):
    def test_ports_are_yours_and_listed_once(self):
        text = '''LISTEN 0 511 127.0.0.1:5173 0.0.0.0:* users:(("node",pid=42,fd=20))
LISTEN 0 511 [::1]:5173 [::]:* users:(("node",pid=42,fd=21))
LISTEN 0 511 *:3000 *:* users:(("next-server",pid=43,fd=20))
LISTEN 0 4096 127.0.0.1:631 0.0.0.0:*
'''
        got = dev.ports(text, cwd=lambda pid: f"/p/{pid}")
        self.assertEqual([(p["port"], p["name"], p["dir"], p["open"]) for p in got],
                         [(3000, "next-server", "/p/43", True), (5173, "node", "/p/42", False)])

    def test_podman_and_docker(self):
        pod = json.dumps([{"Id": "a" * 64, "Names": ["old"], "Image": "docker.io/library/mysql:8", "State": "exited", "Status": "Exited (0)"},
                          {"Id": "b" * 64, "Names": ["web"], "Image": "quay.io/x/web", "State": "running", "Status": "Up 2 hours"},
                          {"Id": "c" * 64, "Names": ["infra"], "IsInfra": True, "State": "running"}])
        got = dev.containers(pod, "podman")
        self.assertEqual([(c["name"], c["image"], c["running"]) for c in got], [("web", "quay.io/x/web", True), ("old", "mysql:8", False)])
        dock = json.dumps({"ID": "d1", "Names": "db", "Image": "postgres", "State": "running", "Status": "Up"})
        self.assertEqual(dev.containers(dock + "\n" + dock, "docker")[1]["name"], "db")
        self.assertEqual(dev.containers("", "docker"), [])

    def test_a_server_is_the_command_you_typed_with_all_it_started(self):
        p = lambda ppid, exe, args, mb: dict(ppid=ppid, born=ppid, exe=exe, args=args, mb=mb)
        ps = {1: p(0, "/usr/bin/kitty", ["kitty"], 9), 2: p(1, "/bin/bash", ["bash"], 9), 3: p(2, "/usr/bin/node-22", ["npm"], 10),
              4: p(3, "/bin/sh", ["sh", "-c", "next dev"], 1), 5: p(4, "/usr/bin/node", ["next"], 100), 6: p(5, "/usr/bin/node", ["worker"], 50),
              7: p(1, "/usr/bin/syncthing", ["syncthing"], 5), 8: p(1, "/usr/bin/python3", ["python3", "/x/lumen/scripts/server.py"], 5)}
        heard = [dict(port=n, pid=i, name="", dir="/w/app", open=False) for n, i in ((3000, 5), (3001, 6), (8384, 7), (9000, 8))]
        got = dev.servers(heard, ps, unit=lambda pid: "")
        self.assertEqual([(s["pid"], s["ports"], s["mb"], s["name"]) for s in got], [(3, [3000, 3001], 161, "app")])

    def test_containers_of_a_project_are_one(self):
        row = lambda i, name, state, project: json.dumps({"ID": i, "Names": name, "State": state, "Ports": "0.0.0.0:80->80/tcp, [::]:80->80/tcp" if i == "a" else "",
                                                          "Labels": f"x=1,com.docker.compose.project={project}" if project else ""})
        got = dev.groups("\n".join([row("a", "web", "running", "shop"), row("b", "db", "running", "shop"), row("c", "job", "exited", "shop"), row("d", "solo", "exited", "")]),
                         "docker", held=lambda tool, i: 10)
        self.assertEqual([(g["name"], g["running"], g["total"], g["ports"], g["mb"], g["up"]) for g in got],
                         [("shop", 2, 3, [80], 20, ["a", "b"]), ("solo", 0, 1, [], 0, [])])

    def test_stop_ends_it_and_never_a_stranger(self):
        with tempfile.TemporaryDirectory() as t:
            one = subprocess.Popen([sys.executable, "-c", "import subprocess,sys; subprocess.run([sys.executable, '-c', 'import time; time.sleep(60)'])"], cwd=t)
            self.addCleanup(one.kill)
            time.sleep(0.5)
            ps = dev.processes()
            mine = dev.tree(one.pid, ps)
            self.assertEqual(len(mine), 2)
            self.assertEqual(dev.stop(one.pid, ps[one.pid]["born"] + 1), {"ok": True})      # another program with that number
            self.assertIsNone(one.poll())
            import threading
            threading.Thread(target=one.wait, daemon=True).start()
            self.assertEqual(dev.stop(one.pid, ps[one.pid]["born"]), {"ok": True})
            self.assertFalse(set(mine) & set(dev.processes()))


if __name__ == "__main__":
    unittest.main()

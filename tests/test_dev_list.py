import importlib.util
import json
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


if __name__ == "__main__":
    unittest.main()

"""Halo looking things up: which source answers, what is kept of a page, and what it refuses to open."""
import importlib.util
import json
from pathlib import Path
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

spec = importlib.util.spec_from_file_location("halo_web", Path(__file__).resolve().parents[1] / "scripts/halo-web.py")
web = importlib.util.module_from_spec(spec)
spec.loader.exec_module(web)


class Site(BaseHTTPRequestHandler):
    status, seen = 200, []

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        Site.seen.append((body, dict(self.headers)))
        self.send_response(Site.status)
        self.end_headers()
        self.wfile.write(json.dumps({"results": [{"title": "Tower &amp; height", "url": "http://127.0.0.1:1/x", "content": "The tower is 828 metres tall."}]}).encode())

    def log_message(self, *a):
        pass


class Look(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        web.STATE = self.tmp.name
        web.FILES = {"key": self.tmp.name + "/tavily.key", "searx": self.tmp.name + "/searx.url"}
        server = HTTPServer(("127.0.0.1", 0), Site)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        web.TAVILY = "http://127.0.0.1:%d" % server.server_port
        Site.status, Site.seen = 200, []
        for name in ("github", "stack", "wikipedia"):
            old = getattr(web, name)
            self.addCleanup(setattr, web, name, old)
            setattr(web, name, lambda q, n=name: [web.source(n, "https://example.org/" + n, "About " + q + " from " + n)] if n == "wikipedia" else [])

    def test_without_and_with_a_key(self):
        d = web.look("how tall is the tower")
        self.assertEqual((d["from"], d["sources"][0]["title"]), ("Tavily", "Tower & height"))
        self.assertIn("828", d["sources"][0]["text"])
        self.assertEqual(Site.seen[0][1].get("X-Tavily-Access-Mode"), "keyless")
        self.assertEqual(web.keep("key", "tvly-abcdefgh123"), "saved")
        web.look("how tall is the tower")
        self.assertEqual(Site.seen[1][1].get("Authorization"), "Bearer tvly-abcdefgh123")
        self.assertEqual(Path(web.FILES["key"]).stat().st_mode & 0o777, 0o600)
        self.assertEqual(web.keep("key", ""), "forgotten")
        self.assertRaises(ValueError, web.keep, "key", "hello")
        self.assertRaises(ValueError, web.keep, "searx", "file:///etc/passwd")

    def test_open_sources_when_used_up(self):
        Site.status = 429
        d = web.look("how tall is the tower")
        self.assertEqual((d["from"], d["note"], d["sources"][0]["site"]), ("open sources", "The search is used up for now.", "example.org"))

    def test_keeps_what_the_question_is_about(self):
        page = "\n\n".join(["Cookies help us make this site better for every visitor."] * 30 + ["The bridge opened in 1932 and is 1149 metres long in total."])
        self.assertIn("1932", web.about(page, "when did the bridge open", 300))
        self.assertLessEqual(len(web.about(page, "when did the bridge open", 300)), 330)

    def test_a_result_cannot_point_inside(self):
        for url in ("http://127.0.0.1/", "http://localhost:631/", "http://192.168.1.1/", "http://[::1]/", "file:///etc/passwd", "http://169.254.169.254/x", "http://100.64.0.9/"):
            self.assertFalse(web.outside(url), url)
            self.assertIn("error", web.read(url, 2, True))


if __name__ == "__main__":
    unittest.main()

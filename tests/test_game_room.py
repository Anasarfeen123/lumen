"""games.py room: which program holds the memory, and Halo's local models let go."""
import http.server, json, os, sys, tempfile, threading, unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import games


class Room(unittest.TestCase):
    def test_all_processes_of_a_program_count_together(self):
        with tempfile.TemporaryDirectory() as t:
            for pid, exe, anon, swap in ((1, "browser", 400, 100), (2, "browser", 300, 0), (3, "editor", 600, 0), (4, "qs", 9000, 0), (5, "steamwebhelper", 9000, 0)):
                d = Path(t, str(pid)); d.mkdir()
                os.symlink(f"/usr/lib/{exe}", d / "exe")
                (d / "status").write_text(f"VmRSS:\t9999999 kB\nRssAnon:\t{anon * 1024} kB\nVmSwap:\t{swap * 1024} kB\n")
            Path(t, "self").mkdir()
            got = games.holders(Path(t))
            self.assertEqual([(g["app"], g["mb"], sorted(g["pids"])) for g in got], [("browser", 800, [1, 2]), ("editor", 600, [3])])

    def test_models_are_let_go(self):
        asked = []

        class Ollama(http.server.BaseHTTPRequestHandler):
            def answer(self, body):
                self.send_response(200); self.end_headers(); self.wfile.write(json.dumps(body).encode())
            def do_GET(self):
                self.answer({"models": [{"name": "small"}]})
            def do_POST(self):
                asked.append(json.loads(self.rfile.read(int(self.headers["Content-Length"])))); self.answer({})
            def log_message(self, *a):
                pass

        s = http.server.HTTPServer(("127.0.0.1", 0), Ollama)
        threading.Thread(target=s.serve_forever, daemon=True).start()
        self.addCleanup(s.server_close); self.addCleanup(s.shutdown)
        r = games.room(f"http://127.0.0.1:{s.server_port}")
        self.assertEqual(asked, [{"model": "small", "keep_alive": 0}])
        self.assertGreater(r["free"], 0)

    def test_without_ollama(self):
        self.assertIn("free", games.room("http://127.0.0.1:1"))


if __name__ == "__main__":
    unittest.main()

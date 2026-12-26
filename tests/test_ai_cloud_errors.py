"""A cloud provider's own error reaches you. Gemini sends its as a list, which used to read as "sent an empty answer"."""
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest

AI = Path(__file__).resolve().parents[1] / "scripts/ai.sh"


class CloudErrors(unittest.TestCase):
    def ask(self, body):
        seen = {}

        class Handler(BaseHTTPRequestHandler):
            def do_POST(self):
                seen.update(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))
                data = json.dumps(body, indent=2).encode()
                self.send_response(404)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *_):
                pass
        server = HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            with tempfile.TemporaryDirectory() as d:
                os.makedirs(d + "/lumen/ai")
                Path(d + "/lumen/ai/gemini.key").write_text("not-a-real-key")
                Path(d + "/r.json").write_text(json.dumps({"provider": "gemini", "model": "gemini-3.5-flash-lite", "system": "", "messages": [{"role": "user", "text": "hi"}]}))
                env = dict(os.environ, XDG_STATE_HOME=d, XDG_RUNTIME_DIR=d, LUMEN_AI_URL_GEMINI="http://127.0.0.1:%d" % server.server_port)
                out = subprocess.run([str(AI), "ask", d + "/r.json"], env=env, capture_output=True, text=True, timeout=30).stdout
        finally:
            server.shutdown()
            server.server_close()
        return json.loads(out.strip().splitlines()[-1]), seen

    def test_the_reason_is_shown(self):
        error = {"error": {"code": 404, "message": "This model is no longer available."}}
        for body in ([error], error):
            answer, sent = self.ask(body)
            self.assertEqual(answer["e"], "This model is no longer available.")
            self.assertEqual(sent["reasoning_effort"], "low")


if __name__ == "__main__":
    unittest.main()

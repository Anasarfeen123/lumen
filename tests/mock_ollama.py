"""A small stand-in for Ollama's HTTP API, for Halo's baseline checks.

    python3 tests/mock_ollama.py <port-file> <log-file>

Binds a free local port, writes it to <port-file>, and logs every chat request
and stream event as JSON lines to <log-file>. What a chat does depends on the
last user message:

    contains STALL   one word, then a heartbeat word every 0.2 s for 20 s
                     (a long answer); logs when the client goes away
    contains CUT     two words, then the connection drops mid-answer
    model "missing"  Ollama's 404 "model not found" error
    otherwise        "Hello from mock." streamed in three parts, then done

While a file named <log-file>.down exists, every request is refused, as if
Ollama had stopped.
"""
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MODELS = [
    {"name": "tiny:1b", "size": 800_000_000, "details": {"family": "llama", "parameter_size": "1B"}},
    {"name": "seeing:4b", "size": 3_000_000_000, "details": {"family": "gemma3", "parameter_size": "4B"}},
    {"name": "qwen3.5:9b", "size": 6_600_000_000, "details": {"family": "qwen35", "parameter_size": "9B"}},
]
lock = threading.Lock()


def log(event):
    event["at"] = time.time()
    with lock, open(LOG, "a") as out:
        out.write(json.dumps(event) + "\n")


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def send_json(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def down(self):
        if os.path.exists(LOG + ".down"):
            self.send_json(503, {"error": "stopped"})
            return True
        return False

    def do_GET(self):
        if self.down():
            return
        if self.path == "/api/tags":
            self.send_json(200, {"models": MODELS})
        elif self.path == "/api/ps":
            self.send_json(200, {"models": []})
        else:
            self.send_json(404, {"error": "not found"})

    def chunk(self, obj):
        data = (json.dumps(obj) + "\n").encode()
        self.wfile.write(b"%x\r\n%s\r\n" % (len(data), data))
        self.wfile.flush()

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("content-length", 0))) or b"{}")
        if self.down():
            return
        if self.path != "/api/chat":
            self.send_json(200, {})
            return
        users = [m for m in body.get("messages", []) if m.get("role") == "user"]
        last = users[-1]["content"] if users else ""
        log({"chat": body})
        if body.get("model") == "missing":
            self.send_json(404, {"error": 'model "missing" not found, try pulling it first'})
            return
        self.send_response(200)
        self.send_header("content-type", "application/x-ndjson")
        self.send_header("transfer-encoding", "chunked")
        self.end_headers()
        try:
            if "STALL" in last:
                self.chunk({"message": {"content": "Working"}})
                log({"stream": "stall-started"})
                for _ in range(100):
                    time.sleep(0.2)
                    self.chunk({"message": {"content": "."}})
                log({"stream": "stall-finished"})
            elif "CUT" in last:
                self.chunk({"message": {"content": "The first"}})
                self.chunk({"message": {"content": " half"}})
                self.close_connection = True
                self.connection.shutdown(2)
                log({"stream": "cut"})
                return
            else:
                for part in ("Hello", " from", " mock."):
                    self.chunk({"message": {"content": part}})
                self.chunk({"done": True, "eval_count": 3, "eval_duration": 30_000_000})
            self.wfile.write(b"0\r\n\r\n")
        except (BrokenPipeError, ConnectionResetError):
            log({"stream": "client-gone"})


if __name__ == "__main__":
    port_file, LOG = sys.argv[1], sys.argv[2]
    class Server(ThreadingHTTPServer):
        daemon_threads = True

        def handle_error(self, request, address):
            pass                # clients hanging up mid-request are expected here

    server = Server(("127.0.0.1", 0), Handler)
    with open(port_file + ".tmp", "w") as out:
        out.write(str(server.server_address[1]))
    os.replace(port_file + ".tmp", port_file)
    server.serve_forever()

#!/usr/bin/env python3
"""halo-hear.py — Halo's ears with Parakeet (NVIDIA's open speech model), on the processor.

  halo-hear.py <model folder> <port> [threads]

Loads encoder/decoder/joiner.int8.onnx and tokens.txt, then answers like
whisper-server does, on 127.0.0.1 only: POST /inference with a 16 kHz mono WAV
in "file" → {"text": "…"}. So scripts/halo-voice.py treats both the same.
Run by the Python that has sherpa-onnx (scripts/halo-voice-setup.sh ears).
Nothing is written to disk; it ends with the process that started it.
"""
import io
import json
import sys
import threading
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import numpy as np


def wav_in(body):
    """The WAV inside a multipart form (or the body itself), as floats."""
    at = body.find(b"RIFF")
    if at < 0:
        raise ValueError("no audio")
    size = int.from_bytes(body[at + 4:at + 8], "little") + 8
    with wave.open(io.BytesIO(body[at:at + size])) as w:
        if w.getnchannels() != 1 or w.getsampwidth() != 2:
            raise ValueError("16-bit mono only")
        return w.getframerate(), np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float32) / 32768


def main():
    folder, port = sys.argv[1], int(sys.argv[2])
    threads = int(sys.argv[3]) if len(sys.argv) > 3 else 4
    import sherpa_onnx
    ears = sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=folder + "/encoder.int8.onnx", decoder=folder + "/decoder.int8.onnx", joiner=folder + "/joiner.int8.onnx",
        tokens=folder + "/tokens.txt", num_threads=threads, model_type="nemo_transducer")
    one = threading.Lock()

    def hear(rate, samples):
        with one:
            s = ears.create_stream()
            s.accept_waveform(rate, samples)
            ears.decode_stream(s)
            return s.result.text.strip()
    hear(16000, np.zeros(8000, np.float32))             # the first run is the slow one

    class Handler(BaseHTTPRequestHandler):
        def do_POST(self):
            try:
                body = self.rfile.read(min(int(self.headers.get("Content-Length", 0)), 200_000_000))
                code, answer = 200, {"text": hear(*wav_in(body))}
            except (ValueError, EOFError, wave.Error) as e:
                code, answer = 400, {"error": str(e)}
            data = json.dumps(answer).encode()
            try:
                self.send_response(code)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
            except (BrokenPipeError, ConnectionResetError):
                pass

        def log_message(self, *_):
            pass
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()


if __name__ == "__main__":
    main()

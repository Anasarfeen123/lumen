#!/usr/bin/env python3
"""halo-speak.py — Halo's mouth: stays loaded while you talk, so words come at once.

Started by "halo-voice.py speaker" with the Python that has Piper (or this one
without it, for espeak-ng). Reads one JSON object per line on stdin:

  {"say": "One sentence.", "id": 3, "rate": 1.0, "voice": "af_heart"}   queue it
  {"end": 3}                       nothing more for utterance 3
  {"stop": true}                   silence now, forget what's queued

and prints:

  {"ready": "kokoro"}              the engine: kokoro | piper | espeak
  {"play": 3}                      the first sound of utterance 3 is out
  {"env": [0–1 …], "at": 1.2}      loudness per 40 ms, from 1.2 s after "play"
  {"done": 3}                      it has all been heard

Sentences are made ahead while earlier ones play. It ends when stdin closes.

Engines, best first: Kokoro (~/.local/share/lumen/kokoro: model.onnx,
tokenizer.json, voices/*.bin), Piper (~/.local/share/lumen/voices), espeak-ng.
Kokoro needs only what Piper brings along: onnxruntime, numpy and its espeak.
"""
import array
import glob
import io
import json
import os
import queue
import re
import shutil
import subprocess
import sys
import threading
import time
import wave

HOME = os.path.expanduser("~")
DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share", "lumen")
KOKORO = os.path.join(DATA, "kokoro")
STEP = 0.04          # seconds per loudness value
VOLUME = "0.8"

_print = threading.Lock()


def out(obj):
    with _print:
        try:
            sys.stdout.write(json.dumps(obj) + "\n")
            sys.stdout.flush()
        except (BrokenPipeError, ValueError):
            os._exit(0)


def pieces(text, limit):
    """Long text in parts of at most `limit` characters, cut at a pause if there is one."""
    text = text.strip()
    while len(text) > limit:
        cut = max(text.rfind(c, limit // 4, limit) for c in (", ", "; ", ": ")) + 1
        if cut <= 0 and limit >= 280:
            cut = text.rfind(" ", 1, limit)
        if cut <= 0:                     # no pause to cut at: a bit longer, or as it is
            if limit >= 280:
                cut = limit
            else:
                yield from pieces(text, 280)
                return
        yield text[:cut].strip()
        text = text[cut:].strip()
    if text:
        yield text


# ── engines: say(text, voice, rate) → 16-bit mono samples ───────────────────

class Kokoro:
    name = "kokoro"
    rate = 24000
    # espeak's sounds, in the letters Kokoro was trained on
    US = [("ʔˌn", "tn"), ("ʔn", "tn"), ("ʔ", "t"), ("aɪ", "I"), ("aʊ", "W"), ("dʒ", "ʤ"), ("eɪ", "A"), ("tʃ", "ʧ"), ("ɔɪ", "Y"),
          ("oʊ", "O"), ("əl", "ᵊl"), ("ɚɹ", "əɹ"), ("ɚ", "əɹ"), ("ɜːɹ", "ɜɹ"), ("ɜː", "ɜɹ"), ("ɪə", "iə"), ("ɾ", "T"), ("ɐ", "ə"), ("ː", "")]
    GB = [("ʔ", "t"), ("aɪ", "I"), ("aʊ", "W"), ("dʒ", "ʤ"), ("eɪ", "A"), ("tʃ", "ʧ"), ("ɔɪ", "Y"), ("eə", "ɛː"), ("iə", "ɪə"),
          ("əʊ", "Q"), ("ɚ", "ə"), ("ɐ", "ə")]

    def __init__(self):
        import numpy
        import onnxruntime
        from piper.phonemize_espeak import EspeakPhonemizer
        self.np = numpy
        with open(KOKORO + "/tokenizer.json", encoding="utf-8") as f:
            self.vocab = json.load(f)["model"]["vocab"]
        o = onnxruntime.SessionOptions()
        o.intra_op_num_threads = max(2, min(6, (os.cpu_count() or 4) // 2))
        o.inter_op_num_threads = 1
        self.model = onnxruntime.InferenceSession(KOKORO + "/model.onnx", o, providers=["CPUExecutionProvider"])
        self.espeak = EspeakPhonemizer()
        self.voices = {}
        self.say("Hi.", "", 1.0)            # the first run is the slow one: get it over with

    def voice(self, name):
        have = sorted(os.path.basename(p)[:-4] for p in glob.glob(KOKORO + "/voices/*.bin"))
        if name not in have:
            name = "af_heart" if "af_heart" in have else have[0]
        if name not in self.voices:
            self.voices[name] = self.np.fromfile(KOKORO + "/voices/" + name + ".bin", dtype=self.np.float32).reshape(-1, 1, 256)
        return name, self.voices[name]

    def phonemes(self, text, british):
        done = []
        for s in self.espeak.phonemize("en-gb-x-rp" if british else "en-us", text):
            p = "".join(s).replace("ʲ", "").replace("r", "ɹ")
            for a, b in (self.GB if british else self.US):
                p = p.replace(a, b)
            done.append("".join(c for c in p if c in self.vocab))
        return " ".join(done)

    def say(self, text, voice, rate):
        np = self.np
        name, style = self.voice(voice)
        parts = []
        for piece in pieces(text, 280):
            ids = [self.vocab[c] for c in self.phonemes(piece, name[0] == "b")][:508]
            if not ids:
                continue
            y = self.model.run(None, {"input_ids": np.array([[0] + ids + [0]], dtype=np.int64),
                                      "style": style[min(len(ids), len(style) - 1)],
                                      "speed": np.array([rate], dtype=np.float32)})[0].reshape(-1)
            # its silence at both ends varies: a short, even breath instead
            loud = np.flatnonzero(np.abs(y) > 0.01)
            if not len(loud):
                continue
            y = y[max(0, loud[0] - 960):loud[-1] + 1200]
            parts += [y, np.zeros(int(self.rate * 0.16), dtype=np.float32)]
        if not parts:
            return b""
        return (np.clip(np.concatenate(parts), -1, 1) * 32767).astype("<i2").tobytes()


class Piper:
    name = "piper"
    rate = 22050

    def __init__(self):
        from piper import PiperVoice, SynthesisConfig
        self.load, self.config = PiperVoice.load, SynthesisConfig
        self.files = sorted(p for p in glob.glob(DATA + "/voices/*.onnx") if os.path.exists(p + ".json"))
        if not self.files:
            raise FileNotFoundError("no Piper voice")
        self.loaded = {}
        self.pick("")

    def pick(self, voice):
        want = "en_GB" if voice[:1] == "b" else "en_US"
        path = ([p for p in self.files if os.path.basename(p).startswith(want)] or self.files)[0]
        if path not in self.loaded:
            self.loaded[path] = self.load(path)
        return self.loaded[path]

    def say(self, text, voice, rate):
        v = self.pick(voice)
        self.rate = v.config.sample_rate
        return b"".join(c.audio_int16_bytes for c in v.synthesize(text, self.config(length_scale=1 / rate))) + bytes(int(self.rate * 0.16) * 2)


class Espeak:
    name = "espeak"
    rate = 22050

    def __init__(self):
        if not shutil.which("espeak-ng"):
            raise FileNotFoundError("no espeak-ng")

    def say(self, text, voice, rate):
        p = subprocess.run(["espeak-ng", "-v", "en-gb-x-rp" if voice[:1] == "b" else "en-us", "-s", str(int(168 * rate)), "-p", "42", "--stdout", "--", text],
                           capture_output=True, check=False)
        try:
            with wave.open(io.BytesIO(p.stdout)) as w:
                self.rate = w.getframerate()
                return w.readframes(w.getnframes() if w.getnframes() < 1 << 28 else 1 << 24)
        except (wave.Error, EOFError):
            return b""


def engine():
    for e in (Kokoro, Piper, Espeak):
        if e is Kokoro and not os.path.exists(KOKORO + "/model.onnx"):
            continue
        try:
            return e()
        except Exception as x:          # a half-finished download, a missing package: the next one
            sys.stderr.write("%s: %s\n" % (e.name, x))
    return None


# ── playing ─────────────────────────────────────────────────────────────────

def envelope(pcm, rate):
    """Loudness per STEP, 0–1."""
    data = array.array("h", pcm)
    n = max(1, int(rate * STEP))
    vals = []
    for i in range(0, len(data), n):
        chunk = data[i:i + n:4]
        vals.append((sum(x * x for x in chunk) / max(1, len(chunk))) ** 0.5)
    peak = max(vals, default=0)
    return [round(min(1.0, (v / peak) ** 0.6), 2) if peak else 0 for v in vals]


class Mouth:
    """Two threads: one makes the sound of each sentence, one plays it."""

    def __init__(self, eng):
        self.eng = eng
        self.text = queue.Queue()
        self.sound = queue.Queue()
        self.turn = 0                 # goes up on stop: anything older is dropped
        self.player = None
        self.next = None              # taken from the queue, not played yet
        self.lock = threading.Lock()
        threading.Thread(target=self.make, daemon=True).start()
        threading.Thread(target=self.play, daemon=True).start()

    def add(self, item):
        self.text.put((self.turn, item))

    def stop(self):
        with self.lock:
            self.turn += 1
            if self.player:
                self.player.kill()

    def make(self):
        begun = None
        while True:
            turn, m = self.text.get()
            if turn != self.turn:
                continue
            if "end" in m:
                self.sound.put((turn, m["end"], None, 0))
                continue
            # a long opening sentence starts with its first few words, so it starts soon
            parts = list(pieces(str(m["say"]), 280 if begun == (turn, m.get("id")) else 90))
            begun = (turn, m.get("id"))
            try:
                rate = max(0.6, min(1.6, float(m.get("rate") or 1)))
                for text in parts:
                    pcm = self.eng.say(text, str(m.get("voice") or ""), rate) if turn == self.turn else b""
                    if pcm:
                        self.sound.put((turn, m.get("id"), pcm, self.eng.rate))
            except Exception as x:
                sys.stderr.write("say: %s\n" % x)

    def play(self):
        while True:
            turn, uid, pcm, rate = self.next or self.sound.get()
            self.next = None
            if turn != self.turn:
                continue
            if pcm is None:                       # nothing to say after all
                out({"done": uid})
                continue
            self.utterance(turn, uid, pcm, rate)

    def utterance(self, turn, uid, pcm, rate):
        with self.lock:
            if turn != self.turn:
                return
            try:
                self.player = p = subprocess.Popen(["pw-cat", "--playback", "--raw", "--rate", str(rate), "--channels", "1", "--format", "s16",
                                                    "--volume", VOLUME, "-"], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except OSError:
                out({"done": uid})
                return
        start, sent = time.monotonic(), 0.0       # seconds of sound given to the player
        out({"play": uid})
        try:
            while pcm is not None:
                out({"env": envelope(pcm, rate), "at": round(sent, 2)})
                p.stdin.write(pcm)
                p.stdin.flush()
                sent += len(pcm) / 2 / rate
                # the next sentence; quiet (not a stall) if it isn't ready in time
                while True:
                    try:
                        item = self.sound.get(timeout=0.03)
                        if item[0] == turn:
                            pcm = item[2]
                            break
                        self.next = item             # already the next thing to say: not ours to drop
                        raise BrokenPipeError
                    except queue.Empty:
                        if turn != self.turn:
                            raise BrokenPipeError
                        if sent - (time.monotonic() - start) < 0.2:
                            p.stdin.write(bytes(int(rate * 0.05) * 2))
                            p.stdin.flush()
                            sent += 0.05
            p.stdin.close()
        except (BrokenPipeError, OSError, ValueError):
            p.kill()
        p.wait()
        with self.lock:
            self.player = None
        if turn == self.turn:
            out({"done": uid})


def main():
    eng = engine()
    if not eng:
        out({"error": "no-voice"})
        return
    mouth = Mouth(eng)
    out({"ready": eng.name})
    for line in sys.stdin:
        try:
            m = json.loads(line)
        except ValueError:
            continue
        if not isinstance(m, dict):
            continue
        if m.get("stop"):
            mouth.stop()
        elif "end" in m or re.search(r"\w", str(m.get("say") or "")):
            mouth.add(m)
    mouth.stop()


if __name__ == "__main__":
    main()

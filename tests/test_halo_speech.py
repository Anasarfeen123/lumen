"""Halo's voice: what it says for what it wrote, and the speaker that says it."""
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
JS = (ROOT / "shell/services/speech.js").read_text().replace(".pragma library", "")


def js(expr):
    r = subprocess.run(["node", "-e", JS + ";process.stdout.write(JSON.stringify(" + expr + "))"], capture_output=True, text=True, check=True)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "needs node")
class Words(unittest.TestCase):
    def test_shorthand_is_said_in_words(self):
        self.assertEqual(js('spoken("At 9:05 AM, 80% and 3h 20m, 2.5 GB")'), "At 9 oh 5 A M, 80 percent and 3 hours 20 minutes, 2.5 gigabytes")

    def test_markdown_and_code_are_not_read(self):
        t = json.dumps("**See it:**\n```sh\nrm -rf x\n```\nThen `stop`\n- one")
        self.assertEqual(js(f"plain({t})"), "See it: The code is on screen. Then stop. one")
        self.assertNotIn("code", js(f"plain({t}, true)"))

    def test_an_unfinished_answer_is_cut_at_whole_sentences(self):
        self.assertEqual(js('ready("Hello the", 0)'), 0)
        self.assertEqual(js('ready("Hello there. This", 0)'), 13)
        self.assertEqual(js('ready("See Dr. Who at 3.5 km", 0)'), 0)
        t = json.dumps("Run this. ```sh\nls. x\n")            # the code block isn't finished
        self.assertEqual(js(f"ready({t}, 0)"), 10)

    def test_long_answers_stop_at_a_sentence(self):
        r = js('sentences("One two. Three four. Five six.", 18)')
        self.assertEqual((r["list"], r["more"]), (["One two."], True))


class Speaker(unittest.TestCase):
    def test_long_text_is_cut_at_pauses(self):
        spec = importlib.util.spec_from_file_location("speak", ROOT / "scripts/halo-speak.py")
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        text = "word " * 30 + "end, " + "word " * 40
        for limit in (90, 280):
            parts = list(m.pieces(text, limit))
            self.assertEqual(" ".join(parts).split(), text.split())
            self.assertTrue(all(len(p) <= 280 for p in parts))

    def test_it_speaks_in_order_and_stops_at_once(self):
        with tempfile.TemporaryDirectory() as d:
            # a stand-in for espeak-ng (0.4 s of sound) and for the player (takes as long as the sound)
            for name, body in {
                "espeak-ng": "import sys,wave\nw=wave.open(sys.stdout.buffer,'wb');w.setnchannels(1);w.setsampwidth(2);w.setframerate(22050);w.writeframes(b'\\1\\2'*8820)",
                "pw-cat": "import sys,time\nn=len(sys.stdin.buffer.read())\ntime.sleep(n/44100)",
            }.items():
                f = Path(d, name)
                f.write_text(f"#!{sys.executable}\n{body}\n")
                f.chmod(0o755)
            env = dict(os.environ, PATH=d + ":" + os.environ["PATH"], XDG_DATA_HOME=d)
            p = subprocess.Popen([sys.executable, str(ROOT / "scripts/halo-speak.py")], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, env=env)
            try:
                def send(*msgs):
                    for m in msgs:
                        p.stdin.write(json.dumps(m) + "\n")
                    p.stdin.flush()

                def until(key):
                    while True:
                        m = json.loads(p.stdout.readline())
                        if key in m:
                            return m[key]
                self.assertEqual(until("ready"), "espeak")
                send({"say": "One.", "id": 1}, {"say": "Two.", "id": 1}, {"end": 1})
                self.assertEqual((until("play"), until("done")), (1, 1))
                send({"say": "Three.", "id": 2})
                self.assertEqual(until("play"), 2)
                t = time.time()
                send({"stop": True}, {"say": "Four.", "id": 3}, {"end": 3})
                self.assertEqual(until("play"), 3)               # nothing more about 2
                self.assertLess(time.time() - t, 2)
                self.assertEqual(until("done"), 3)
            finally:
                p.stdin.close()
                self.assertEqual(p.wait(5), 0)
                p.stdout.close()


if __name__ == "__main__":
    unittest.main()

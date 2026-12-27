"""scripts/meeting-notes.py: the recorder, and what goes into a note. No
microphone, no model: sound files and made-up answers."""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
import wave
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPT = ROOT + "/scripts/meeting-notes.py"
spec = importlib.util.spec_from_file_location("meeting_notes", SCRIPT)
mn = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mn)

TS = [{"who": "them", "at": 0, "end": 9, "text": "The hall is free on the twenty third of January. George, order the battery by Friday."},
      {"who": "me", "at": 10, "end": 15, "text": "I will fix the motor code before the tenth of January."}]


class Notes(unittest.TestCase):
    def test_only_what_was_said(self):
        got = mn.tidy({"title": "Demo.", "summary": "S", "points": ["- The hall is free.", "The hall is free", "", "Me will fix the code by the tenth", "battery costs 6000 rupees", "battery costs 2500 rupees"], "decisions": ["Demo on 23 January"], "questions": [],
                       "todos": [{"who": "George", "what": "Order the battery", "when": "by Friday"}, {"who": "Priya", "what": "Book the hall", "when": "Monday"},
                                 {"who": "me", "what": "Fix the motor code", "when": "before January 10th"}, {"who": "Others", "what": "Fix the motor code", "when": ""}]},
                      "\n".join(mn.lines(TS)))
        self.assertEqual([(t["who"], t["when"]) for t in got["todos"]], [("George", "by Friday"), ("", ""), ("Me", "before January 10th")])
        self.assertEqual(got["points"], ["The hall is free.", "I will fix the code by the tenth", "Battery costs 6000 rupees", "Battery costs 2500 rupees"])
        self.assertEqual(got["title"], "Demo")

    def test_dates_compare(self):
        self.assertEqual(mn.plain("the twenty-third"), ["the", "23"])
        self.assertEqual(mn.plain("January 23rd"), ["january", "23"])

    def test_echo_of_the_speakers(self):
        said = [TS[0], {"who": "me", "at": 2, "end": 6, "text": "the twenty third of January George order"}, TS[1]]
        self.assertEqual(mn.without_echo(said), TS)

    def test_a_long_call_goes_in_parts(self):
        asked = []

        def think(model, system, text, schema, limit=0):
            asked.append(text)
            return {"title": "Demo", "summary": "All set."} if "title" in schema["properties"] else \
                {"points": ["Point %d" % len(asked)], "decisions": [], "todos": [], "questions": []}
        with mock.patch.object(mn, "think", think):
            got = mn.write_up("m", ["[0:00] Me: " + "word " * 400] * 12)
        self.assertGreater(len(asked), 2)
        self.assertEqual(got["title"], "Demo")
        self.assertTrue(all(len(a) < 14000 for a in asked))

    def test_model_stays_on_this_computer(self):
        have = {"models": [{"name": "big:cloud", "size": 6e9}, {"name": "far", "size": 5e9, "remote_host": "https://x"}, {"name": "nomic-embed-text", "size": 6e8},
                           {"name": "nine", "size": 1.2e9}, {"name": "four", "size": 6e8}]}
        with mock.patch.object(mn, "ask", lambda *a, **k: have):
            self.assertEqual(mn.writer(), "nine")
        with mock.patch.object(mn, "ask", mock.Mock(side_effect=OSError)):
            self.assertEqual(mn.writer(), "")

    def test_note_and_back(self):
        with tempfile.TemporaryDirectory() as d:
            meta = {"app": "Google Meet", "began": 1798390000, "ended": 1798390600, "marks": [12], "notes": d}
            notes = {"title": "Demo / plan", "summary": "All set.", "points": ["P"], "decisions": [], "questions": [],
                     "todos": [{"who": "Me", "what": "Fix it", "when": "Friday"}, {"who": "George", "what": "Buy it", "when": ""}, {"who": "", "what": "Ask the college", "when": ""}]}
            paths = []
            for _ in range(2):                      # the same name twice: two notes
                p, fd = mn.note_file(meta, notes["title"])
                with os.fdopen(fd, "w") as f:
                    f.write(mn.markdown(meta, notes, TS))
                paths.append(p)
            self.assertEqual(len(set(paths)), 2)
            run = lambda *a: subprocess.run([sys.executable, SCRIPT, *a], capture_output=True, text=True).stdout
            todos = json.loads(run("todos", paths[0]))
            self.assertEqual([(t["text"], t["mine"]) for t in todos], [("Fix it (Friday)", True), ("George: Buy it", False), ("Ask the college", True)])
            self.assertNotIn("twenty third", run("summary", paths[0]))
            past = json.loads(run("list", "--notes", d))
            self.assertEqual((past[0]["title"], past[0]["open"]), ("Demo / plan", 3))
            self.assertIn("10 min", past[0]["line"])

    def test_only_its_own_folder_is_removed(self):
        with tempfile.TemporaryDirectory() as d:
            open(d + "/me.opus", "w").close()
            mn.discard(d)
            self.assertTrue(os.path.exists(d + "/me.opus"))


@unittest.skipUnless(shutil.which("ffmpeg"), "no ffmpeg")
class Recorder(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        with wave.open(self.d + "/a.wav", "wb") as w:
            w.setnchannels(1), w.setsampwidth(2), w.setframerate(16000)
            w.writeframes(b"\x00\x10\x00\xf0" * 8000)
        self.env = {**os.environ, "XDG_STATE_HOME": self.d + "/state", "XDG_RUNTIME_DIR": self.d + "/run", "HOME": self.d, "LUMEN_MEETING_OLLAMA": "http://127.0.0.1:9",
                    "LUMEN_MEETING_TEST_ME": self.d + "/a.wav", "LUMEN_MEETING_TEST_THEM": self.d + "/a.wav", "LUMEN_MEETING_EARS": "1"}
        os.mkdir(self.d + "/run")

    def run_(self, *a):
        return subprocess.run([sys.executable, SCRIPT, *a], env=self.env, capture_output=True, text=True, timeout=30)

    def state(self, what="recording"):
        return mn.load(self.d + "/run/lumen-meeting/%s.json" % what)

    def until(self, f):
        end = time.time() + 15
        while time.time() < end and not f():
            time.sleep(0.1)
        return f()

    def tearDown(self):
        self.run_("cancel")
        time.sleep(0.3)
        shutil.rmtree(self.d, ignore_errors=True)

    def test_start_mark_cancel(self):
        self.run_("start", "--app", "Zoom", "--call", "--notes", self.d + "/n")
        self.assertTrue(self.until(lambda: self.state().get("on")))
        folder = self.state()["dir"]
        self.assertTrue(self.state()["call"])
        self.assertIn("already", self.run_("start").stderr)
        self.assertEqual(os.stat(folder).st_mode & 0o077, 0)
        self.run_("mark")
        self.assertTrue(self.until(lambda: self.state().get("marks") == 1))
        time.sleep(1.5)
        self.run_("cancel")
        self.assertTrue(self.until(lambda: not self.state().get("on")))
        self.assertFalse(os.path.exists(folder))
        self.assertIn("not recording", self.run_("stop").stderr)


if __name__ == "__main__":
    unittest.main()

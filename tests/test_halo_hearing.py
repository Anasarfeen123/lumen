"""Halo's ears: when you're done talking, and names spelled right (scripts/halo-voice.py). No model, no microphone."""
import importlib.util
import os
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("halo_voice", ROOT / "scripts/halo-voice.py")
hv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hv)


class Hearing(unittest.TestCase):
    def test_unfinished_sentences_get_more_time(self):
        for text in ("Remind me to", "Remind me too.", "Open", "Turn on the", "Call mum and", "Can you"):
            self.assertGreater(hv.pause_for(text), 1.5, text)
        for text in ("Turn on dark mode.", "What's the weather tomorrow?", "Remind me to call mum at five."):
            self.assertLess(hv.pause_for(text), 1.0, text)

    def test_names_and_thinking_noises(self):
        for heard, want in (("Um, open a maze CC", "Open AmazeCC"), ("Open amazing cc please", "Open AmazeCC please"),
                            ("hey hello, what's the time", "Hey Halo, what's the time"), ("check my c g p a", "Check my CGPA"),
                            ("get an umbrella", "Get an umbrella"), ("Remind me too. Call mum at five.", "Remind me to call mum at five."), ("[BLANK_AUDIO]", "")):
            self.assertEqual(hv.clean(heard), want)
        self.assertEqual(hv.clean("this maze is hard"), "This maze is hard")

    def test_parakeet_only_when_complete_and_wanted(self):
        with tempfile.TemporaryDirectory() as d:
            old, hv.DATA = hv.DATA, d
            try:
                self.assertIsNone(hv.wants_parakeet("auto"))
                os.makedirs(d + "/parakeet")
                Path(d + "/parakeet/encoder.int8.onnx").touch()       # a download that stopped halfway
                self.assertIsNone(hv.wants_parakeet("auto"))
            finally:
                hv.DATA = old
        self.assertIsNone(hv.wants_parakeet("balanced"))


if __name__ == "__main__":
    unittest.main()

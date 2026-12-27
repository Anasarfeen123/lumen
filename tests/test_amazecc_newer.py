import os
import pathlib
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "scripts"))
import amazecc as A

OWN = "http://127.0.0.1:3000"


class NewerApi(unittest.TestCase):
    """a newer AmazeCC beside your own answers only the routes it does better"""

    def sent(self, path, answer, new=A.NEWER):
        urls = []

        def once(api, p, body, timeout=120):
            urls.append(api)
            r = answer(api)
            if isinstance(r, Exception):
                raise r
            return r
        with patch.object(A, "newer", lambda api: new), patch.object(A, "post_once", once), patch.object(A.time, "sleep"):
            try:
                A.post(OWN, path, {})
            except A.ApiError:
                urls.append("error")
        return urls

    def test_routes(self):
        ok = lambda api: {}
        self.assertEqual(self.sent("attendance", ok), [A.NEWER])
        self.assertEqual(self.sent("schedule", ok), [OWN])
        self.assertEqual(self.sent("attendance", ok, None), [OWN])

    def test_falls_back(self):
        self.assertEqual(self.sent("attendance", lambda api: A.ApiError("gone", 404) if api == A.NEWER else {}), [A.NEWER, OWN])
        self.assertEqual(self.sent("attendance", lambda api: A.ApiError("no session", 401) if api == A.NEWER else {}), [A.NEWER, "error"])

    def test_not_for_an_api_elsewhere_or_without_a_checkout(self):
        with patch.object(A.subprocess, "run") as run, tempfile.TemporaryDirectory() as d:
            self.assertIsNone(A.newer("https://api.example.org"))
            with patch.object(A, "NEWER_DIR", os.path.join(d, "none")):
                self.assertIsNone(A.newer(OWN))
            run.assert_not_called()

    def test_known_slots_and_counts_stay(self):
        c = lambda **k: dict({"id": "C1", "slots": ["NILL"], "venue": "", "attended": None, "total": None, "pct": None}, **k)
        known = c(slots=["B2", "TB2"], venue="AB1", attended=2, total=5, pct=40.0)
        prev = {"semester": "S", "courses": [known]}
        self.assertEqual(A.keep_known([c()], prev, "S"), [known])
        self.assertEqual(A.keep_known([c()], prev, "T"), [c()])
        new = c(slots=["A1"], venue="X", attended=3, total=6, pct=50.0)
        self.assertEqual(A.keep_known([dict(new)], prev, "S"), [new])


if __name__ == "__main__":
    unittest.main()

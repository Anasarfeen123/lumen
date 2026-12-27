"""Passkeys: Lumen's security key against a real client library (python-fido2, if it's installed)."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import threading
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import passkey as P
import vault as V

try:
    from fido2.ctap import CtapError
    from fido2.ctap2 import Ctap2
    from fido2.hid import CtapHidDevice
    from fido2.hid.base import CtapHidConnection, HidDescriptor
except ImportError:
    CtapHidConnection = None


class Cbor(unittest.TestCase):
    def test_there_and_back(self):
        for x in (0, 23, 24, 255, 256, 65536, 1 << 32, -1, -7, -257, b"", b"x" * 300, "é", [1, [2]], {1: "a", "id": b"b", -1: True, 3: False}):
            self.assertEqual(P.load(P.dump(x)), x)
        self.assertEqual(P.dump({"type": 1, "id": 2, 3: 4, -1: 5}).hex(), "a40304200562696402647479706501")       # keys in CTAP's order

    def test_nonsense(self):
        for bad in ("", "a1", "5f41ff", "a20101" "0102", "ff", "1b", "5affffffff00", "c001", "0101", "81" * 20 + "01", "a1a00100"):
            with self.assertRaises(ValueError, msg=bad):
                P.load(bytes.fromhex(bad))


@unittest.skipUnless(CtapHidConnection and importlib.util.find_spec("pykeepass") and importlib.util.find_spec("cryptography"), "needs python-fido2 and pykeepass")
class AgainstAClient(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        V.STATE = Path(self.dir.name) / "state"
        self.vault = V.Vault()
        self.do(do="state", file=self.dir.name + "/p.kdbx")
        self.do(do="create", password="correct horse")
        self.said, self.verified, self.refuse, out = [], True, None, []
        test = self

        def ask(q):                       # what the shell does, with someone who always says yes
            test.said.append(q)
            if q["ask"] in ("gone", "touch") or test.refuse == "wait":
                return test.key.answer({"n": q["n"], "ok": True}) if q["ask"] == "touch" else None
            if test.refuse:
                return test.key.answer({"n": q["n"], "error": test.refuse})
            r = {**q, "do": "pass_" + q["ask"], "verified": test.verified and q.get("up", True)}
            if q["ask"] == "get":
                fit = [e for e in test.do(do="state")["entries"] if e["passkey"] and e["passkey"]["rp"] == q["rp"] and (not q["allow"] or e["passkey"]["id"] in q["allow"])]
                if not fit:
                    return test.key.answer({"n": q["n"], "error": "none"})
                r["id"] = fit[0]["id"]
            a = test.do(**r)
            test.key.answer({"n": a["n"], **a["pass"]})
        self.key = P.Key(out.append, ask)

        class Wire(CtapHidConnection):
            def write_packet(self, data): test.key.packet(bytes(data))
            def close(self): pass

            def read_packet(self):
                while not out:
                    test.key.tick()
                    threading.Event().wait(0.02)
                return out.pop(0)
        self.dev = CtapHidDevice(HidDescriptor("x", 0, 0, 64, 64, "x", None), Wire())
        self.ctap = Ctap2(self.dev)

    def do(self, **r):
        a = V.answer(self.vault, json.dumps(r))
        self.assertNotIn("error", a, a)
        return a

    def make(self, user=b"u1", name="sam", exclude=None, rp="example.com", algs=(-7,), **k):
        return self.ctap.make_credential(b"h" * 32, {"id": rp, "name": "Example"}, {"id": user, "name": name, "displayName": "Sam"},
                                         [{"type": "public-key", "alg": a} for a in algs], exclude, options={"rk": True, "uv": True}, **k)

    def test_what_it_is(self):
        self.assertEqual(self.ctap.info.versions, ["FIDO_2_0"])
        self.assertTrue(self.ctap.info.options["uv"])
        self.assertEqual(self.dev.ping(b"x" * 1000), b"x" * 1000)

    def test_make_and_sign_in(self):
        for alg in (-7, -8):
            rp = f"a{-alg}.example"
            att = self.make(rp=rp, algs=(-257, alg))
            cred = att.auth_data.credential_data
            cred.public_key.verify(bytes(att.auth_data) + b"h" * 32, att.att_stmt["sig"])
            self.assertEqual(att.auth_data.rp_id_hash, hashlib.sha256(rp.encode()).digest())
            self.assertEqual(int(att.auth_data.flags), 0x5D)              # there, verified, may be synced, is synced, new key
            for allow in (None, [{"type": "public-key", "id": cred.credential_id}]):
                a = self.ctap.get_assertion(rp, b"c" * 32, allow, options={"uv": True})
                a.verify(b"c" * 32, cred.public_key)
                self.assertEqual(a.user["id"], b"u1")
                self.assertEqual(int(a.auth_data.flags), 0x1D)

    def test_says_when_it_wasnt_checked(self):
        cred = self.make().auth_data.credential_data
        self.verified = False
        a = self.ctap.get_assertion("example.com", b"c" * 32)
        self.assertEqual(int(a.auth_data.flags) & 0x05, 0x01)
        a = self.ctap.get_assertion("example.com", b"c" * 32, options={"up": False})
        a.verify(b"c" * 32, cred.public_key)
        self.assertEqual(int(a.auth_data.flags) & 0x05, 0x00)

    def error(self, code, f):
        with self.assertRaises(CtapError) as e:
            f()
        self.assertEqual(int(e.exception.code), code)

    def test_no(self):
        self.error(P.NONE, lambda: self.ctap.get_assertion("example.com", b"c" * 32))
        cred = self.make().auth_data.credential_data
        self.error(P.NONE, lambda: self.ctap.get_assertion("examp1e.com", b"c" * 32))
        self.error(P.EXCLUDED, lambda: self.make(exclude=[{"type": "public-key", "id": cred.credential_id}]))
        self.error(P.ALGORITHM, lambda: self.make(algs=(-257,)))
        self.error(P.NO_PIN, lambda: self.make(pin_uv_param=b""))
        self.refuse = "denied"
        self.error(P.DENIED, lambda: self.make(user=b"u2"))
        self.error(P.INVALID_LENGTH, lambda: self.ctap.get_assertion("example.com", b"short"))
        self.assertIsNone(self.key.job)

    def test_the_browser_gives_up(self):
        self.refuse = "wait"
        stop = threading.Event()
        threading.Timer(0.3, stop.set).start()
        self.error(P.CANCELLED, lambda: self.ctap.get_assertion("example.com", b"c" * 32, event=stop))
        self.assertEqual(self.said[-1]["ask"], "gone")
        self.key.answer({"n": self.said[-1]["n"], "error": "denied"})          # too late: nothing happens

    def test_where_it_goes(self):
        self.do(do="save", title="Example", user="sam", password="pw", url="https://www.example.com/login")
        self.make()
        e, = self.do(do="state")["entries"]
        self.assertEqual((e["title"], e["password"], e["passkey"]["rp"]), ("Example", True, "example.com"))
        self.make()                                                          # a new one for the same account replaces it
        self.make(user=b"u2", name="kim")
        self.assertEqual([x["user"] for x in self.do(do="state")["entries"]], ["sam", "kim"])
        text = json.dumps(self.do(do="state"))
        self.assertNotIn("PRIVATE", text)
        self.do(do="lock")
        self.do(do="unlock", password="correct horse")                       # it's in the file
        self.assertTrue(self.ctap.get_assertion("example.com", b"c" * 32).signature)
        self.do(do="pass_drop", id=e["id"])
        self.assertIsNone(next(x for x in self.do(do="state")["entries"] if x["user"] == "sam")["passkey"])


if __name__ == "__main__":
    unittest.main()

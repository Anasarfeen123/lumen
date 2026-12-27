"""Passwords: sign-in codes match the standard, and the file survives saving, a phone's change and a wrong password."""
import base64
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("vault", ROOT / "scripts/vault.py")
V = importlib.util.module_from_spec(spec)
spec.loader.exec_module(V)


class Codes(unittest.TestCase):
    def test_rfc_6238(self):
        for alg, seed, want in (("SHA1", b"12345678901234567890", "94287082"), ("SHA256", b"12345678901234567890123456789012", "46119246"),
                                ("SHA512", (b"1234567890" * 7)[:64], "90693936")):
            o = V.read_otp(f"otpauth://totp/A:b?secret={base64.b32encode(seed).decode().rstrip('=')}&digits=8&algorithm={alg}")
            self.assertEqual(V.code(o, 59), want)

    def test_links_and_bare_keys(self):
        o = V.read_otp("otpauth://totp/GitHub:me%40x.y?secret=JBSWY3DPEHPK3PXP&issuer=GitHub")
        self.assertEqual((o["title"], o["user"]), ("GitHub", "me@x.y"))
        self.assertEqual(V.read_otp(V.write_otp(o))["user"], "me@x.y")
        self.assertTrue(V.read_otp("jbsw y3dp ehpk 3pxp"))
        for bad in ("", "hello world!", "otpauth://hotp/a?secret=JBSWY3DPEHPK3PXP", "otpauth://totp/a"):
            self.assertIsNone(V.read_otp(bad))

    def test_google_authenticator_export(self):
        def field(n, b):
            return bytes([n << 3 | 2, len(b)]) + b
        one = field(1, b"Hello!\xde\xad\xbe\xef") + field(2, b"GitHub:me") + field(3, b"GitHub") + bytes([4 << 3, 1, 5 << 3, 1, 6 << 3, 2])
        link = "otpauth-migration://offline?data=" + base64.b64encode(field(1, one)).decode().replace("+", "%2B").replace("/", "%2F")
        o = V.read_otp(V.read_export(link)[0])
        self.assertEqual((o["title"], o["user"], o["secret"]), ("GitHub", "me", "JBSWY3DPEHPK3PXP"))

    def test_new_passwords(self):
        p = V.make(20)
        self.assertEqual(len(p), 20)
        self.assertNotEqual(p, V.make(20))
        self.assertTrue(any(c.isdigit() for c in p) and any(c.isupper() for c in p) and any(not c.isalnum() for c in p))


@unittest.skipUnless(V.Vault().lib(), "needs python3-pykeepass")
class File(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="lumen-vault-")
        self.addCleanup(tmp.cleanup)
        V.STATE = Path(tmp.name) / "state"
        self.path = Path(tmp.name) / "P.kdbx"
        self.v = V.Vault()
        self.assertEqual(self.ask(do="state", file=str(self.path))["state"], "none")
        self.assertIn("error", self.ask(do="create", password="short"))
        self.assertEqual(self.ask(do="create", password="correct horse")["state"], "open")

    def test_another_master_password(self):
        kept, V.KEYRING = V.KEYRING, ["application", "lumen-test", "type", "none"]
        self.addCleanup(setattr, V, "KEYRING", kept)
        self.ask(do="save", title="A", user="me", password="pw1")
        self.assertEqual(self.ask(do="rekey", old="nope nope", password="battery staple")["error"], "Wrong password")
        self.assertIn("error", self.ask(do="rekey", old="correct horse", password="short"))
        a = self.ask(do="rekey", old="correct horse", password="battery staple")
        self.assertEqual((a["state"], a["rekeyed"], len(a["entries"])), ("open", True, 1))
        self.ask(do="save", title="B", user="me", password="pw2")                      # and it goes on with the new one
        other = V.Vault()
        self.ask(other, do="state", file=str(self.path))
        self.assertEqual(self.ask(other, do="unlock", password="correct horse")["error"], "Wrong password")
        self.assertEqual(len(self.ask(other, do="unlock", password="battery staple")["entries"]), 2)

    def ask(self, v=None, **r):
        return V.answer(v or self.v, json.dumps(r))

    def test_keep_change_and_remove(self):
        r = self.ask(do="save", title="GitHub", user="me", password="s3cret", url="https://github.com", otp="JBSWY3DPEHPK3PXP")
        e = r["entries"][0]
        self.assertEqual((e["title"], e["user"], e["code"]), ("GitHub", "me", True))
        self.assertNotIn("s3cret", json.dumps(r))
        self.assertEqual(len(self.ask(do="codes")["codes"][0]["code"]), 6)
        # changing the name keeps the password and the code
        self.ask(do="save", id=e["id"], title="GitHub.com", user="me", url="")
        self.assertEqual(self.ask(do="show", id=e["id"])["shown"]["password"], "s3cret")
        self.assertTrue(self.ask(do="state")["entries"][0]["code"])
        self.assertEqual(self.ask(do="remove", id=e["id"])["entries"], [])
        self.assertEqual(self.path.stat().st_mode & 0o077, 0)

    def test_locked_and_wrong_password(self):
        self.ask(do="save", title="A", password="x")
        self.assertEqual(self.ask(do="lock")["state"], "locked")
        self.assertNotIn("entries", self.ask(do="codes"))
        self.assertEqual(self.ask(do="unlock", password="nope nope")["error"], "Wrong password")
        self.assertEqual(self.ask(do="unlock", password="correct horse")["state"], "open")

    def test_a_change_from_the_phone_is_kept(self):
        phone = V.Vault()
        self.ask(phone, do="state", file=str(self.path))
        self.ask(phone, do="unlock", password="correct horse")
        self.ask(phone, do="save", title="From the phone", password="p")
        os.utime(self.path)
        r = self.ask(do="save", title="From here", password="h")
        self.assertEqual([e["title"] for e in r["entries"]], ["From here", "From the phone"])

    def test_import_from_a_browser(self):
        f = self.path.with_name("logins.csv")
        f.write_text('"url","username","password"\n"https://www.example.com/x","me","p,w"\n"https://b.org","you","z"\n')
        self.assertEqual(self.ask(do="import", path=str(f))["imported"], 2)
        self.assertEqual(self.ask(do="import", path=str(f))["imported"], 0)
        self.assertEqual([e["title"] for e in self.ask(do="state")["entries"]], ["b.org", "example.com"])


class Site(unittest.TestCase):
    def session(self, home, windows):
        import ctypes
        import struct
        raw = json.dumps({"windows": windows}).encode()
        lib = ctypes.CDLL("liblz4.so.1")
        out = ctypes.create_string_buffer(lib.LZ4_compressBound(len(raw)))
        n = lib.LZ4_compress_default(raw, out, len(raw), len(out))
        f = Path(home) / ".librewolf/x.default/sessionstore-backups/recovery.jsonlz4"
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_bytes(b"mozLz40\0" + struct.pack("<I", len(raw)) + out.raw[:n])

    def test_the_tab_in_front(self):
        tab = lambda *pages: {"index": len(pages), "entries": [{"title": t, "url": u} for t, u in pages]}
        with tempfile.TemporaryDirectory() as home:
            self.session(home, [{"selected": 2, "tabs": [tab(("Sign in", "https://other.example/")), tab(("Home", "https://a.org/"), ("Sign in", "https://www.bank.example/login")),
                                                         tab(("News", "https://news.example/")), tab(("Same", "https://x.example/")), tab(("Same", "https://y.example/")), tab(("Local", "file:///etc/passwd"))]}])
            self.assertEqual(V.tab_site("Sign in — LibreWolf", home), {"site": "bank.example", "sure": True})
            self.assertEqual(V.tab_site("News — LibreWolf", home), {"site": "news.example", "sure": False})
            for title in ("Same — LibreWolf", "Local — LibreWolf", "Home — LibreWolf", "", "Sign in — LibreWolf Private Browsing"):
                self.assertEqual(V.tab_site(title, home)["site"], "", title)


if __name__ == "__main__":
    unittest.main()

"""Mail: against a pretend IMAP server in this process. No real inbox is touched."""
import importlib.util
import json
from email.message import EmailMessage
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("mail", ROOT / "scripts/halo-mail.py")
M = importlib.util.module_from_spec(spec)
spec.loader.exec_module(M)


def mail(subject, text="", html=""):
    m = EmailMessage()
    m["From"], m["Subject"], m["Date"] = "Library <desk@example.org>", subject, "Mon, 04 Jan 2027 10:00:00 +0000"
    if text:
        m.set_content(text)
        if html:
            m.add_alternative(html, subtype="html")
    else:
        m.set_content(html, subtype="html")
    return m.as_bytes()


class Server:
    capabilities = ("IMAP4REV1", "MOVE")

    def __init__(self, box):
        self.box, self.seen, self.asked, self.moved, self.write = box, set(), [], [], None

    def uid(self, do, *a):
        self.asked.append((do, *a))
        if do == "search":
            return "OK", [" ".join(u for u in self.box if u not in self.seen).encode()]
        if do == "fetch":
            out = []
            for u in a[0].split(","):
                out += [(b"1 (UID " + u.encode() + b" BODY[]<0> {1}", self.box[u]), b")"]
            return "OK", out
        if do == "store":
            self.seen.add(a[0])
        if do == "move":
            self.moved.append((a[0], a[1]))
        return "OK", [b""]

    def list(self):
        return "OK", [rb'(\HasNoChildren) "/" "INBOX"', rb'(\All \HasNoChildren) "/" "[Gmail]/All Mail"']

    def logout(self):
        pass


class Mail(unittest.TestCase):
    def setUp(self):
        self.s = Server({"1": mail("Book due", "Hello,\n\nIt's due on 2027-01-09.\nRoom 1234"),
                         "2": mail("Your sign-in", html="<style>p{color:red}</style><p>Your verification code is <b>482 913</b></p><p>Thanks</p>")})
        old = M.connect
        self.addCleanup(setattr, M, "connect", old)

        def connect(c, write=False):
            self.s.write = write
            return self.s
        M.connect = connect

    def test_list_fetches_only_what_is_new(self):
        known = {}
        got = M.fetch(self.s, 25, known)
        self.assertEqual([m["subject"] for m in got], ["Your sign-in", "Book due"])
        self.assertEqual(got[0]["code"], "482913")
        self.assertNotIn("code", got[1])
        self.assertEqual(got[0]["snippet"], "Your verification code is 482 913 Thanks")
        self.s.box["3"] = mail("New", "hi")
        M.fetch(self.s, 25, known)
        fetched = [a[1] for a in self.s.asked if a[0] == "fetch"]
        self.assertEqual(fetched, ["1,2", "3"])
        self.assertTrue(all("PEEK" in a[2] for a in self.s.asked if a[0] == "fetch"))

    def test_only_what_you_press_changes_anything(self):
        self.assertIn("It's due", M.act({}, {"do": "read", "uid": "1"})["text"])
        self.assertFalse(self.s.write)
        self.assertEqual((self.s.seen, self.s.moved), (set(), []))
        M.act({}, {"do": "seen", "uid": "1"})
        M.act({}, {"do": "archive", "uid": "2"})
        self.assertEqual((self.s.seen, self.s.moved), ({"1"}, [("2", '"[Gmail]/All Mail"')]))
        self.assertEqual(M.act({}, {"do": "seen", "uid": "1:*"}), {})

    def test_codes(self):
        for text, want in {"G-123456 is your Google verification code": "123456", "Use code 4821 to log in": "4821", "Your OTP: 991 204.": "991204",
                           "Order 88213377 has shipped": "", "Copyright 2027. Verify your address": "", "Passcode A7K2Q9 expires soon": "A7K2Q9"}.items():
            self.assertEqual(M.sign_in_code(text), want, text)

    def test_plain_errors(self):
        import imaplib
        import socket
        self.assertFalse(M.plain(imaplib.IMAP4.error("[AUTHENTICATIONFAILED] Invalid credentials"))[1])
        self.assertTrue(M.plain(socket.gaierror(-2, "x"))[1])


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""halo-mail.py — your inbox (IMAP). Standard library only.

  halo-mail.py status            JSON: {configured, user, host}
  halo-mail.py set <host> <user> the password (an app password) is read from stdin,
                                 never the command line; kept 600 in
                                 ~/.local/state/lumen/mail.json
  halo-mail.py remove            forget it
  halo-mail.py test              JSON: {ok, unread} or {ok: false, error}
  halo-mail.py unread [n]        JSON: [{uid, from, email, subject, date, snippet, code?}] — the
                                 newest n (20) unread in the inbox, without marking them read
  halo-mail.py serve             what the shell runs: the same list as {"unread": […]} at once, and
                                 again the moment something arrives (IMAP IDLE; else every 5 minutes).
                                 Requests, one JSON per line:
                                   {"do": "read", "uid"}     {"text": …}, still unread
                                   {"do": "seen" | "archive", "uid"}   only when you press it
                                   {"do": "code", "uid"}     its sign-in code, to the clipboard
                                   {"do": "check"}
Lumen never sends mail: drafts open in your mail app.
For Gmail: turn on 2-Step Verification, then make an app password at
https://myaccount.google.com/apppasswords and paste it in Settings → Calendar & mail.
"""
import email
import email.header
import email.policy
import email.utils
import html
import imaplib
import json
import os
import re
import socket
import subprocess
import sys
import threading

CONF = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "lumen", "mail.json")
START = 24000                    # bytes of each mail for its first lines (attachments come last)
_out = threading.Lock()


def out(o):
    with _out:
        print(json.dumps(o), flush=True)


def load():
    try:
        with open(CONF) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save(c):
    os.makedirs(os.path.dirname(CONF), exist_ok=True)
    old = os.umask(0o077)
    try:
        with open(CONF + ".tmp", "w") as f:
            json.dump(c, f)
        os.replace(CONF + ".tmp", CONF)
    finally:
        os.umask(old)
    os.chmod(CONF, 0o600)


def dec(v):
    try:
        return str(email.header.make_header(email.header.decode_header(v or ""))).strip()
    except Exception:
        return (v or "").strip()


def connect(c, write=False):
    m = imaplib.IMAP4_SSL(c["host"], int(c.get("port", 993)), timeout=20)
    m.login(c["user"], c["password"])
    m.select("INBOX", readonly=not write)
    return m


def plain(e):
    """(why, whether trying again later can help)"""
    s = str(e)
    if isinstance(e, imaplib.IMAP4.error) and re.search(r"AUTHENTICATIONFAILED|Invalid credentials|LOGIN|password", s, re.I):
        return "The app password was refused. Make a new one and connect again.", False
    if isinstance(e, socket.gaierror) or isinstance(e, (TimeoutError, ConnectionError)):
        return "Not reachable now", True
    return "The mail server said no: " + s[:120], True


def words(msg):
    """The text of a mail, as you'd read it."""
    part = msg.get_body(preferencelist=("plain", "html"))
    if part is None:
        return ""
    try:
        t = part.get_content()
    except (LookupError, ValueError, KeyError):
        t = (part.get_payload(decode=True) or b"").decode("utf-8", "replace")
    if part.get_content_type() == "text/html":
        t = re.sub(r"(?is)<(style|script|head|title)\b.*?(</\1>|$)", " ", t)
        t = re.sub(r"(?i)<(br|/p|/div|/tr|/h\d|/li)\b[^>]*>", "\n", t)
        t = html.unescape(re.sub(r"(?s)<[^>]*(>|$)", " ", t))
    t = re.sub(r"[\u200b-\u200f\u034f\u00ad\ufeff]", "", t).replace("\u00a0", " ")
    t = re.sub(r"[ \t]+", " ", t.replace("\r", ""))
    return re.sub(r"\n\s*\n\s*", "\n\n", re.sub(r" ?\n ?", "\n", t)).strip()


CODE_WORDS = r"(?:code|otp|pin|passcode|one[- ]time|verification|verify)"


def sign_in_code(text):
    """A code to type somewhere, only where the mail calls it one."""
    for m in re.finditer(r"(?<![\w./#-])(?:G-)?(\d{3}[ -]\d{3}|\d{4,8}|(?=[A-Z0-9]*\d)(?=[A-Z0-9]*[A-Z])[A-Z0-9]{6,8})(?![\w/-])(?!\.\d)", text):
        near = text[max(0, m.start() - 90):m.start()] + " | " + text[m.end():m.end() + 50]
        if re.search(r"\b" + CODE_WORDS + r"\b", near, re.I) and not re.fullmatch(r"(19|20)\d\d", m[1]):
            return re.sub(r"[ -]", "", m[1])
    return ""


def describe(uid, raw):
    msg = email.message_from_bytes(raw, policy=email.policy.default)
    name, addr = email.utils.parseaddr(dec(str(msg.get("From") or "")))
    try:
        when = email.utils.parsedate_to_datetime(str(msg["Date"])).timestamp() * 1000 if msg.get("Date") else 0
    except (ValueError, TypeError):
        when = 0
    subject = dec(str(msg.get("Subject") or "")) or "(no subject)"
    try:
        text = words(msg)
    except Exception:
        text = ""
    line = " ".join(text.split())
    r = {"uid": uid, "from": name or addr, "email": addr, "subject": subject, "date": int(when), "snippet": line[:160]}
    c = sign_in_code(subject + " \n" + line[:1500])
    if c:
        r["code"] = c
    return r


def fetch(m, n, known):
    """The newest n unread; known: {uid: described}, so only new ones are fetched, all in one go."""
    data = m.uid("search", None, "UNSEEN")[1]
    uids = [u.decode() for u in (data[0] or b"").split()][-n:]
    new = [u for u in uids if u not in known]
    for u in [u for u in known if u not in uids]:
        del known[u]
    if new:
        for part in m.uid("fetch", ",".join(new), "(UID BODY.PEEK[]<0.%d>)" % START)[1]:
            if isinstance(part, tuple):
                u = re.search(rb"UID (\d+)", part[0])
                if u:
                    known[u[1].decode()] = describe(u[1].decode(), part[1])
    return [known[u] for u in reversed(uids) if u in known]


def unread(n=20):
    c = load()
    if not c.get("password"):
        return {"error": "not set up"}
    try:
        m = connect(c)
        res = fetch(m, n, {})
        m.logout()
        return res
    except (imaplib.IMAP4.error, OSError) as e:
        return {"error": plain(e)[0]}


# ── staying connected ───────────────────────────────────────────────────────
def folder_for(m, flag):
    for line in m.list()[1] or []:
        f = re.match(rb'\(([^)]*)\) (?:"[^"]*"|NIL) (.+)$', line or b"")
        if f and flag.lower().encode() in f[1].lower().split():
            return f[2].decode()
    return None


def act(c, r):
    """One thing you pressed, on a connection of its own."""
    uid = str(r.get("uid", ""))
    if not uid.isdigit():
        return {}
    m = connect(c, write=r["do"] != "read")
    try:
        if r["do"] == "read":
            part = next((p for p in m.uid("fetch", uid, "(BODY.PEEK[]<0.1500000>)")[1] if isinstance(p, tuple)), None)
            return {"text": words(email.message_from_bytes(part[1], policy=email.policy.default))[:8000] if part else "It's gone", "uid": uid}
        if r["do"] == "seen":
            m.uid("store", uid, "+FLAGS.SILENT", "(\\Seen)")
        else:
            to = folder_for(m, "\\Archive") or folder_for(m, "\\All")
            if not to or b"MOVE" not in b" ".join(x if isinstance(x, bytes) else x.encode() for x in m.capabilities):
                return {"error": "This mail server has no archive"}
            if m.uid("move", uid, to)[0] != "OK":
                return {"error": "Couldn't archive it"}
        return {"done": r["do"], "uid": uid}
    finally:
        m.logout()


def listen(c, known, wake):
    for line in sys.stdin:
        try:
            r = json.loads(line)
        except ValueError:
            continue
        if r.get("do") == "check":
            wake.set()
        elif r.get("do") == "code":
            code = known.get(str(r.get("uid")), {}).get("code")
            if code:
                subprocess.run(["wl-copy", "--sensitive", "--type", "text/plain"], input=code, text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                out({"done": "code"})
        elif r.get("do") in ("read", "seen", "archive"):
            try:
                a = act(c, r)
            except (imaplib.IMAP4.error, OSError) as e:
                a = {"error": plain(e)[0]}
            out({"re": r["do"], **a})
            if a.get("done"):
                wake.set()
    os._exit(0)                                          # the shell is gone


def wait(m, wake, seconds):
    """Until the server says something, or the time's up."""
    if hasattr(m, "idle") and "IDLE" in m.capabilities:          # what you do here comes back through it too
        with m.idle(duration=seconds) as idler:
            for kind, _ in idler:
                if kind in ("EXISTS", "EXPUNGE", "FETCH"):
                    return
    else:
        wake.wait(seconds)


def serve():
    c = load()
    if not c.get("password"):
        out({"error": "not set up"})
        return
    known, wake, pause, last = {}, threading.Event(), 15, None
    threading.Thread(target=listen, args=(c, known, wake), daemon=True).start()
    while True:
        try:
            m = connect(c)
            pause = 15
            while True:
                wake.clear()
                now = fetch(m, 25, known)
                if now != last:
                    out({"unread": now})
                    last = now
                wait(m, wake, 300)
                m.noop()
        except (imaplib.IMAP4.error, OSError) as e:
            why, again = plain(e)
            out({"error": why, "away": again})
            if not again:
                return
            wake.wait(pause)
            pause = min(600, pause * 2)


def main():
    a = sys.argv[1:]
    if not a:
        print(__doc__)
        sys.exit(2)
    if a[0] == "status":
        c = load()
        out({"configured": bool(c.get("password")), "user": c.get("user", ""), "host": c.get("host", "")})
    elif a[0] == "set" and len(a) == 3:
        pw = sys.stdin.readline().strip().replace(" ", "")
        if not pw:
            out({"ok": False, "error": "No password given."})
            return
        c = {"host": a[1], "user": a[2], "password": pw, "port": 993}
        try:
            connect(c).logout()
        except (imaplib.IMAP4.error, OSError) as e:      # what didn't work isn't kept
            out({"ok": False, "error": plain(e)[0]})
            return
        save(c)
        out({"ok": True, "error": ""})
    elif a[0] == "remove":
        try:
            os.remove(CONF)
        except OSError:
            pass
        out({"ok": True})
    elif a[0] == "test":
        r = unread(50)
        out({"ok": False, "error": r["error"]} if isinstance(r, dict) else {"ok": True, "unread": len(r)})
    elif a[0] == "unread":
        out(unread(int(a[1]) if len(a) > 1 else 20))
    elif a[0] == "serve":
        serve()
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()

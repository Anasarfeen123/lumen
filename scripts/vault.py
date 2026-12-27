#!/usr/bin/env python3
"""vault.py — your passwords and sign-in codes (Lumen's Passwords, Ctrl+Super+K).

They live in one KeePass file (KDBX 4: AES-256, with a slow key so guessing the
password is slow), opened with pykeepass from Fedora's repositories. KeePassXC and
KeePassDX (Android) and Strongbox (iPhone) open the same file.

  vault.py serve     what the shell runs: one JSON request per line in, one answer out.
                     The open file is only in this process's memory; it's gone on lock.
  vault.py passwd [file]     change the master password, in a terminal

  {"do": "state", "file": path}          {"state": "missing" | "none" | "locked" | "open", …}
  {"do": "create" | "unlock", "password": …, "remember": bool}
  {"do": "face"}                         look at you (Gaze), then the key from your keyring
  {"do": "remember", "on": bool, "password": …}    keep that key in the login keyring, or forget it
  {"do": "lock"}
  {"do": "rekey", "old", "password"}     another master password
  {"do": "codes"}                        [{id, code, left, period}]
  {"do": "copy" | "type", "id", "what": "password" | "user" | "code" | "login"}
  {"do": "show", "id"}                   {password, notes}
  {"do": "save", "id"?, title, user, password?, url, notes, otp?}
  {"do": "remove", "id"}                 to the file's own recycle bin
  {"do": "make", "length", "words"}      a new password
  {"do": "scan"}                         a code's QR on the screen: {title, user, otp}
  {"do": "import", "path"}               a browser's or Bitwarden's CSV
  {"do": "pass_make" | "pass_get", …}    passkeys, for scripts/passkey.py: {"pass": {auth, sig, …}}
  {"do": "pass_drop", "id"}              forget an entry's passkey

Passwords come in on stdin and go out through the clipboard (marked as a password, so
no history keeps it; cleared after 30 s) or as key presses: never on a command line.
"""
import base64
import csv
import ctypes
import hashlib
import hmac
import json
import os
import re
import secrets
import shutil
import struct
import subprocess
import sys
import threading
import time
import urllib.parse
from pathlib import Path

HERE = Path(__file__).resolve().parent
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "lumen"
CLEAR_AFTER = 30
KEEP_COPIES = 5
KEYRING = ["application", "lumen", "type", "vault"]


# ── passkeys (WebAuthn) ─────────────────────────────────────────────────────
# Kept in the entry the way KeePassXC and KeePassDX keep theirs, so either can use them.
KPEX = "KPEX_PASSKEY_"


def b64(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def unb64(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def auth_data(rp, verified, synced, present=True, credential=b""):
    """What gets signed: which site, that you were there, that it was you."""
    flags = (0x01 if present else 0) | (0x04 if verified else 0) | (0x18 if synced else 0) | (0x40 if credential else 0)
    return hashlib.sha256(rp.encode()).digest() + bytes([flags]) + bytes(4) + credential


def new_key(algs):
    """(private key as PEM, public key as COSE, algorithm): the first kind the site takes."""
    from cryptography.hazmat.primitives import serialization as ser
    from cryptography.hazmat.primitives.asymmetric import ec, ed25519
    from passkey import dump
    alg = next(a for a in algs if a in (-7, -8))
    if alg == -7:
        key = ec.generate_private_key(ec.SECP256R1())
        n = key.public_key().public_numbers()
        cose = {1: 2, 3: -7, -1: 1, -2: n.x.to_bytes(32, "big"), -3: n.y.to_bytes(32, "big")}
    else:
        key = ed25519.Ed25519PrivateKey.generate()
        cose = {1: 1, 3: -8, -1: 6, -2: key.public_key().public_bytes(ser.Encoding.Raw, ser.PublicFormat.Raw)}
    return key.private_bytes(ser.Encoding.PEM, ser.PrivateFormat.PKCS8, ser.NoEncryption()).decode(), dump(cose), alg


def sign(pem, data):
    from cryptography.hazmat.primitives import hashes, serialization as ser
    from cryptography.hazmat.primitives.asymmetric import ec, padding, rsa
    key = ser.load_pem_private_key(pem.encode(), None)
    if isinstance(key, ec.EllipticCurvePrivateKey):
        return key.sign(data, ec.ECDSA(hashes.SHA256()))
    if isinstance(key, rsa.RSAPrivateKey):                  # KeePassXC can make these
        return key.sign(data, padding.PKCS1v15(), hashes.SHA256())
    return key.sign(data)


# ── which site the browser shows ────────────────────────────────────────────
# Firefox and LibreWolf write their open tabs to a file every 15 seconds. The window's
# title is looked up there, so Passwords knows the address and not just what the page
# calls itself. Nothing of it is kept. Private windows are never in that file.
BROWSERS = (".librewolf", ".config/librewolf/librewolf", ".mozilla/firefox", ".config/mozilla/firefox")


def mozlz4(raw):
    if raw[:8] != b"mozLz40\0":
        raise ValueError("not a session file")
    size = struct.unpack("<I", raw[8:12])[0]
    if size > 200_000_000:
        raise ValueError("too big")
    lib = ctypes.CDLL("liblz4.so.1")
    out = ctypes.create_string_buffer(size)
    if lib.LZ4_decompress_safe(raw[12:], out, len(raw) - 12, size) != size:
        raise ValueError("damaged")
    return out.raw


def tab_site(title, home=None):
    """{"site": host, "sure": bool} for a window title; site is "" when it can't tell. sure: it's the tab in front of a window."""
    title = re.sub(r"\s+[—–-]\s+(LibreWolf|Mozilla Firefox|Firefox)$", "", title or "").strip()
    none = {"site": "", "sure": False}
    if not title or re.search(r"Private Browsing$", title):
        return none
    front, others = set(), set()
    for root in BROWSERS:
        for f in (Path(home or Path.home()) / root).glob("*/sessionstore-backups/recovery.jsonlz4"):
            try:
                if time.time() - f.stat().st_mtime > 7 * 86400:
                    continue
                d = json.loads(mozlz4(f.read_bytes()))
            except (OSError, ValueError, AttributeError):
                continue
            for w in d.get("windows", []):
                for i, tab in enumerate(w.get("tabs", []), 1):
                    seen = tab.get("entries") or []
                    if not seen:
                        continue
                    e = seen[min(max(tab.get("index", len(seen)), 1), len(seen)) - 1]
                    if (e.get("title") or "").strip() != title:
                        continue
                    u = urllib.parse.urlsplit(e.get("url", ""))
                    if u.scheme in ("http", "https") and u.hostname:
                        (front if i == w.get("selected") else others).add(re.sub(r"^www\.", "", u.hostname.lower()))
    if len(front) == 1:
        return {"site": front.pop(), "sure": True}
    return {"site": others.pop(), "sure": False} if not front and len(others) == 1 else none


# ── sign-in codes (RFC 6238) ────────────────────────────────────────────────
def secret_bytes(s):
    s = re.sub(r"[\s-]", "", s).upper().rstrip("=")
    return base64.b32decode(s + "=" * (-len(s) % 8))


def read_otp(text):
    """An otpauth:// link, or the bare secret a site shows, as {secret, digits, period, algorithm, …}; None if it's neither."""
    text = (text or "").strip()
    o = {"digits": 6, "period": 30, "algorithm": "sha1", "title": "", "user": ""}
    try:
        if text.startswith("otpauth://"):
            u = urllib.parse.urlsplit(text)
            if u.netloc.lower() != "totp":
                return None
            q = dict(urllib.parse.parse_qsl(u.query))
            label = urllib.parse.unquote(u.path.lstrip("/"))
            issuer, _, user = label.rpartition(":")
            o.update(secret=q["secret"], digits=int(q.get("digits", 6)), period=int(q.get("period", 30)),
                     algorithm=q.get("algorithm", "sha1").lower().replace("-", ""), title=q.get("issuer") or issuer or user, user=user.strip())
        else:
            o["secret"] = text
        if len(secret_bytes(o["secret"])) < 5 or o["algorithm"] not in ("sha1", "sha256", "sha512") or not 6 <= o["digits"] <= 8 or not 10 <= o["period"] <= 300:
            return None
        return o
    except (KeyError, ValueError):
        return None


def write_otp(o, title="", user=""):
    q = {"secret": re.sub(r"[\s=-]", "", o["secret"]).upper(), "issuer": title or o["title"], "digits": o["digits"], "period": o["period"], "algorithm": o["algorithm"].upper()}
    label = urllib.parse.quote(f"{q['issuer']}:{user or o['user']}")
    return f"otpauth://totp/{label}?{urllib.parse.urlencode(q)}"


def code(o, now=None):
    n = int((time.time() if now is None else now) // o["period"])
    mac = hmac.new(secret_bytes(o["secret"]), struct.pack(">Q", n), getattr(hashlib, o["algorithm"])).digest()
    at = mac[-1] & 15
    return str((struct.unpack(">I", mac[at:at + 4])[0] & 0x7fffffff) % 10 ** o["digits"]).zfill(o["digits"])


def protobuf(b):
    """Just enough to read Google Authenticator's export."""
    i, out = 0, []

    def varint():
        nonlocal i
        n = shift = 0
        while True:
            c = b[i]
            i += 1
            n |= (c & 127) << shift
            shift += 7
            if c < 128:
                return n
    while i < len(b):
        key = varint()
        if key & 7 == 0:
            out.append((key >> 3, varint()))
        elif key & 7 == 2:
            n = varint()
            out.append((key >> 3, b[i:i + n]))
            i += n
        else:
            raise ValueError("unknown field")
    return out


def read_export(link):
    """otpauth-migration://offline?data=… → otpauth links"""
    data = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(link).query))["data"]
    out = []
    for field, value in protobuf(base64.b64decode(data.replace(" ", "+"))):
        if field != 1:
            continue
        e = dict(protobuf(value))
        if e.get(6, 2) != 2:                 # counter-based: not a TOTP
            continue
        user = e.get(2, b"").decode("utf-8", "replace")
        title = e.get(3, b"").decode("utf-8", "replace") or user.split(":")[0]
        o = {"secret": base64.b32encode(e[1]).decode(), "digits": 8 if e.get(5) == 2 else 6, "period": 30,
             "algorithm": {2: "sha256", 3: "sha512"}.get(e.get(4), "sha1"), "title": title, "user": user.split(":")[-1].strip()}
        out.append(write_otp(o))
    return out


# ── new passwords ───────────────────────────────────────────────────────────
def make(length=20, words=False):
    if words:
        for p in ("/usr/share/dict/words",):
            if os.path.exists(p):
                pool = [w for w in Path(p).read_text().split() if re.fullmatch(r"[a-z]{4,8}", w)]
                if len(pool) > 5000:
                    return "-".join(secrets.choice(pool) for _ in range(5)) + "-" + str(secrets.randbelow(90) + 10)
    sets = ["abcdefghijkmnopqrstuvwxyz", "ABCDEFGHJKLMNPQRSTUVWXYZ", "23456789", "!#%+:=?@_-"]
    length = max(8, min(64, int(length)))
    while True:
        p = "".join(secrets.choice("".join(sets)) for _ in range(length))
        if all(any(c in s for c in p) for s in sets):
            return p


class Vault:
    def __init__(self):
        self.path, self.kp, self.password, self.stamp = None, None, None, 0
        self.clearing = 0

    # ── the file ──
    def lib(self):
        try:
            import pykeepass
            return pykeepass
        except ImportError:
            return None

    def state(self, **k):
        s = "missing" if not self.lib() else "none" if not (self.path and self.path.exists()) else "open" if self.kp else "locked"
        out = {"state": s, "file": str(self.path or "")}
        if s == "open":
            out["entries"] = self.entries()
        return {**out, **k}

    def do_state(self, r):
        p = Path(os.path.expanduser(r["file"])) if r.get("file") else self.path
        if p != self.path:
            self.do_lock({})
            self.path = p
        elif self.kp:
            try:
                self.fresh()
            except Exception:                       # gone, or another password now
                self.do_lock({})
        return self.state()

    def open(self, password):
        self.kp = self.lib().PyKeePass(str(self.path), password=password)
        self.password, self.stamp = password, self.path.stat().st_mtime_ns

    def do_unlock(self, r):
        try:
            self.open(r["password"])
        except Exception as e:                      # pykeepass has several for "wrong password"
            self.kp = None
            return self.state(error="Wrong password" if "redential" in type(e).__name__ else "This file can't be opened")
        if r.get("remember"):
            self.keyring(r["password"])
        return self.state()

    def do_create(self, r):
        if self.path.exists():
            return self.state(error="There's one here already")
        if len(r.get("password", "")) < 8:
            return self.state(error="At least 8 characters")
        self.path.parent.mkdir(parents=True, exist_ok=True)
        old = os.umask(0o077)
        try:
            self.lib().create_database(str(self.path), password=r["password"])
        finally:
            os.umask(old)
        return self.do_unlock(r)

    def do_rekey(self, r):
        new = r.get("password", "")
        if len(new) < 8:
            return self.state(error="At least 8 characters")
        before = self.password
        try:
            self.open(r["old"])                     # also when it's open already: is it really you?
        except Exception as e:
            if before:
                self.open(before)
            return self.state(error="Wrong password" if "redential" in type(e).__name__ else "This file can't be opened")
        self.kp.password = self.password = new
        try:
            self.save()                             # opens the new one with the new password before it replaces the old
        except Exception:
            self.open(r["old"])
            raise
        # Face ID opens it with the password in the keyring: that one too, or not at all
        had = subprocess.run(["secret-tool", "lookup", *KEYRING], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0 if shutil.which("secret-tool") else False
        if had and not self.keyring(new):
            self.keyring(None)
            return self.state(rekeyed=True, remembered=False)
        return self.state(rekeyed=True)

    def do_lock(self, r):
        self.kp = self.password = None
        return self.state()

    def fresh(self):
        """The phone may have changed the file since: start from what's there now."""
        if self.path.stat().st_mtime_ns != self.stamp:
            self.open(self.password)

    def save(self):
        copies = STATE / "vault-copies"                  # sealed, like the file itself
        copies.mkdir(parents=True, exist_ok=True, mode=0o700)
        shutil.copy2(self.path, copies / time.strftime("%Y%m%d-%H%M%S.kdbx"))
        for old in sorted(copies.glob("*.kdbx"))[:-KEEP_COPIES]:
            old.unlink()
        tmp = self.path.with_name("." + self.path.name + ".new")
        old = os.umask(0o077)
        try:
            self.kp.save(str(tmp))
        finally:
            os.umask(old)
        self.lib().PyKeePass(str(tmp), password=self.password)     # it opens again, before it replaces the good one
        os.replace(tmp, self.path)
        self.stamp = self.path.stat().st_mtime_ns

    # ── what's in it ──
    def all(self):
        bin_ = self.kp.recyclebin_group
        return [e for e in self.kp.entries if not (bin_ is not None and e.group is not None and e.group.uuid == bin_.uuid)]

    def otp(self, e):
        o = read_otp(e.otp or "")
        if not o:                                       # KeePassXC's older way
            seed = e.custom_properties.get("TOTP Seed")
            o = read_otp(seed) if seed else None
            m = re.match(r"(\d+);(\d)$", e.custom_properties.get("TOTP Settings", "") or "")
            if o and m:
                o.update(period=int(m[1]), digits=int(m[2]))
        return o

    def entries(self):
        return sorted(({"id": e.uuid.hex, "title": e.title or e.url or "(no name)", "user": e.username or "", "url": e.url or "",
                        "group": "" if e.group is None or e.group.is_root_group else e.group.name or "",
                        "password": bool(e.password), "passkey": self.passkey(e), "code": self.otp(e) is not None} for e in self.all()), key=lambda x: x["title"].lower())

    def passkey(self, e):
        """{"rp", "id"} when it has one: whose it is, and its public name."""
        p = e.custom_properties
        rp, id_ = p.get(KPEX + "RELYING_PARTY"), p.get(KPEX + "CREDENTIAL_ID")
        return {"rp": rp, "id": id_.rstrip("="), "user": p.get(KPEX + "USERNAME") or e.username or ""} if rp and id_ and p.get(KPEX + "PRIVATE_KEY_PEM") else None

    def do_pass_make(self, r):
        self.fresh()
        have = [k for k in map(self.passkey, self.all()) if k and k["rp"] == r["rp"]]
        if {k["id"] for k in have} & set(r["exclude"]):
            return {"n": r["n"], "pass": {"error": "excluded"}}
        from passkey import AAGUID
        name = r["user"] or r["display"]
        pem, cose, alg = new_key(r["algs"])
        cred = secrets.token_bytes(32)
        auth = auth_data(r["rp"], r["verified"], True, credential=AAGUID + struct.pack(">H", len(cred)) + cred + cose)
        sig = sign(pem, auth + unb64(r["hash"]))
        # again for the same account there: the site forgets the old one, and so does this
        old = next((e for e in self.all() if (k := self.passkey(e)) and k["rp"] == r["rp"] and e.custom_properties.get(KPEX + "USER_HANDLE") == r["handle"]), None)
        host = lambda u: re.sub(r"^www\.", "", (urllib.parse.urlsplit(u if "://" in (u or "") else "https://" + (u or "")).hostname or "").lower())
        e = old or next((e for e in self.all() if name and e.username == name and not self.passkey(e) and (host(e.url) == r["rp"] or host(e.url).endswith("." + r["rp"]))), None)
        if e is None:
            e = self.kp.add_entry(self.kp.root_group, r["rpName"].strip() or r["rp"], name, "", url="https://" + r["rp"], force_creation=True)
        else:
            e.save_history()
        for k, v, hidden in (("USERNAME", name, False), ("CREDENTIAL_ID", b64(cred), True), ("PRIVATE_KEY_PEM", pem, True), ("RELYING_PARTY", r["rp"], False),
                             ("USER_HANDLE", r["handle"], True), ("FLAG_BE", "1", False), ("FLAG_BS", "1", False)):
            e.set_custom_property(KPEX + k, v, protect=hidden)
        e.touch(modify=True)
        self.save()                                         # only once it's on the disk does the site hear of it
        return self.state(n=r["n"], **{"pass": {"auth": b64(auth), "sig": b64(sig), "alg": alg}})

    def do_pass_get(self, r):
        e = self.find(r["id"])
        k = self.passkey(e) if e else None
        if not k or k["rp"] != r["rp"] or (r["allow"] and k["id"] not in r["allow"]):
            return {"n": r["n"], "pass": {"error": "none"}}
        p = e.custom_properties
        auth = auth_data(k["rp"], r["verified"], p.get(KPEX + "FLAG_BE") == "1", r["up"])
        handle = p.get(KPEX + "USER_HANDLE") or ""
        return {"n": r["n"], "pass": {"id": k["id"], "auth": b64(auth), "sig": b64(sign(p[KPEX + "PRIVATE_KEY_PEM"], auth + unb64(r["hash"]))), "handle": handle.rstrip("="), "user": k["user"]}}

    def do_pass_drop(self, r):
        self.fresh()
        e = self.find(r["id"])
        if e and self.passkey(e):
            e.save_history()
            for k in [k for k in e.custom_properties if k.startswith(KPEX)]:
                e.delete_custom_property(k)
            self.save()
        return self.state()

    def find(self, id_):
        return next((e for e in self.all() if e.uuid.hex == id_), None)

    def do_codes(self, r):
        out, now = [], time.time()
        for e in self.all():
            o = self.otp(e)
            if o:
                out.append({"id": e.uuid.hex, "code": code(o, now), "left": o["period"] - now % o["period"], "period": o["period"]})
        return {"codes": out}

    def do_show(self, r):
        e = self.find(r["id"])
        return {"shown": {"id": r["id"], "password": e.password or "", "notes": e.notes or ""}} if e else {"error": "It's gone"}

    def do_save(self, r):
        self.fresh()
        e = self.find(r["id"]) if r.get("id") else None
        otp = r.get("otp")
        if otp:
            o = read_otp(otp)
            if not o:
                return {"error": "That isn't a setup key or an otpauth link"}
            otp = write_otp(o, r.get("title", ""), r.get("user", ""))
        if not (r.get("title") or "").strip():
            return {"error": "Give it a name"}
        if e is None:
            if r.get("id"):
                return {"error": "It's gone"}
            e = self.kp.add_entry(self.kp.root_group, r["title"], r.get("user", ""), r.get("password") or "", url=r.get("url", ""),
                                  notes=r.get("notes") or None, force_creation=True)
        else:
            e.save_history()
            e.title, e.username, e.url = r["title"], r.get("user", ""), r.get("url", "")
            if r.get("password"):
                e.password = r["password"]
            if "notes" in r:
                e.notes = r["notes"]
        if otp:
            e.otp = otp
        e.touch(modify=True)
        self.save()
        return self.state(saved=e.uuid.hex)

    def do_remove(self, r):
        self.fresh()
        e = self.find(r["id"])
        if e:
            self.kp.trash_entry(e)
            self.save()
        return self.state()

    # ── out ──
    def value(self, r):
        e = self.find(r["id"])
        if e is None:
            return None
        o = self.otp(e) if r["what"] == "code" else None
        return {"user": e.username, "password": e.password, "code": code(o) if o else None}.get(r["what"])

    def do_copy(self, r):
        v = self.value(r)
        if not v:
            return {"error": "Nothing to copy"}
        subprocess.run(["wl-copy", "--sensitive", "--type", "text/plain"], input=v, text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if r["what"] != "user":
            self.clearing += 1
            threading.Timer(CLEAR_AFTER, self.clear, (self.clearing, hashlib.sha256(v.encode()).digest())).start()
        return {"copied": r["what"]}

    def clear(self, turn, was):
        if turn != self.clearing:
            return
        try:
            now = subprocess.run(["wl-paste", "-n"], capture_output=True, timeout=3).stdout
            if hashlib.sha256(now).digest() == was:       # still ours: something copied since stays
                subprocess.run(["wl-copy", "--clear"], timeout=3)
        except (OSError, subprocess.TimeoutExpired):
            pass

    def do_type(self, r):
        if r["what"] == "login":
            user, pw = self.value({**r, "what": "user"}), self.value({**r, "what": "password"})
            keys = [(user, ["-"]), (None, ["-k", "Tab"]), (pw, ["-"])] if user else [(pw, ["-"])]
        else:
            keys = [(self.value(r), ["-"])]
        time.sleep(0.35)                                   # the panel gives the window its keyboard back
        for text, args in keys:
            if text is None and args == ["-"]:
                return {"error": "Nothing to type"}
            subprocess.run(["wtype", *args], input=text, text=True)
        return {"typed": r["what"]}

    def do_where(self, r):
        return {"where": tab_site(r.get("title"))}

    def do_make(self, r):
        return {"made": make(r.get("length", 20), r.get("words", False))}

    def do_scan(self, r):
        p = subprocess.run([sys.executable, str(HERE / "qr.py"), "region"], capture_output=True, text=True)
        try:
            codes = json.loads(p.stdout).get("codes", [])
        except ValueError:
            codes = []
        for c in codes:
            if c.startswith("otpauth-migration://"):
                return self.bring([{"title": o["title"], "user": o["user"], "otp": link} for link in read_export(c) for o in [read_otp(link)]])
            o = read_otp(c) if c.startswith("otpauth://") else None
            if o:
                return {"scanned": {"title": o["title"], "user": o["user"], "otp": c}}
        return {"error": "No sign-in code there"}

    def do_import(self, r):
        with open(os.path.expanduser(r["path"]), newline="", encoding="utf-8-sig") as f:
            rows = []
            for row in csv.DictReader(f):
                row = {(k or "").lower(): v or "" for k, v in row.items()}

                def pick(*names):
                    return next((row[n] for n in names if row.get(n)), "")
                url = pick("url", "login_uri", "website")
                rows.append({"title": pick("name", "title") or re.sub(r"^www\.", "", urllib.parse.urlsplit(url).hostname or url), "url": url,
                             "user": pick("username", "login_username", "user", "email"), "password": pick("password", "login_password"),
                             "notes": pick("note", "notes"), "otp": pick("login_totp", "otpauth", "totp")})
        rows = [x for x in rows if x["title"] and (x["password"] or x["otp"])]
        return self.bring(rows) if rows else {"error": "No passwords in that file"}

    def bring(self, rows):
        self.fresh()
        have = {(e.title or "", e.username or "", e.password or "") for e in self.all()}
        n = 0
        for x in rows:
            o = read_otp(x.get("otp"))
            if (x["title"], x.get("user", ""), x.get("password", "")) in have:
                continue
            e = self.kp.add_entry(self.kp.root_group, x["title"], x.get("user", ""), x.get("password", ""), url=x.get("url", ""), notes=x.get("notes") or None, force_creation=True)
            if o:
                e.otp = write_otp(o, x["title"], x.get("user", ""))
            n += 1
        if n:
            self.save()
        return self.state(imported=n)

    # ── Face ID ──
    def keyring(self, password):
        if password is None:
            subprocess.run(["secret-tool", "clear", *KEYRING], capture_output=True)
            return True
        return subprocess.run(["secret-tool", "store", "--label=Lumen Passwords", *KEYRING], input=password, text=True, capture_output=True).returncode == 0

    def do_remember(self, r):
        if not r["on"]:
            self.keyring(None)
            return {"remembered": False}
        if not self.password:
            return {"error": "Unlock it first"}
        return {"remembered": True} if self.keyring(self.password) else {"error": "The login keyring isn't available"}

    def do_face(self, r):
        if subprocess.run(["gaze", "auth", "--silent"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
            return self.state(faceMissed=True)
        p = subprocess.run(["secret-tool", "lookup", *KEYRING], capture_output=True, text=True)
        if p.returncode or not p.stdout:
            return self.state(error="Type your password once to turn Face ID back on")
        return self.do_unlock({"password": p.stdout})


NEEDS_OPEN = {"pass_make", "pass_get", "pass_drop", "codes", "show", "save", "remove", "copy", "type", "scan", "import"}


def answer(v, line):
    try:
        r = json.loads(line)
        do = r.get("do", "")
        if do not in {m[3:] for m in dir(v) if m.startswith("do_")}:
            return {"error": "?"}
        if do in NEEDS_OPEN and not v.kp:
            return v.state(re=do)
        return {"re": do, **getattr(v, "do_" + do)(r)}
    except Exception as e:                                  # never the message: it could quote what was typed
        return {"error": f"Didn't work ({type(e).__name__})"}


def passwd(path):
    import getpass
    v = Vault()
    if v.do_state({"file": path})["state"] != "locked":
        sys.exit(f"No passwords file at {path}")
    old = getpass.getpass("Current master password: ")
    if "error" in (a := v.do_unlock({"password": old})):
        sys.exit(a["error"])
    while True:
        new = getpass.getpass("New master password (8 characters or more; a few words are good): ")
        if len(new) < 8:
            print("At least 8 characters.")
        elif getpass.getpass("Again: ") != new:
            print("They're not the same.")
        else:
            break
    a = v.do_rekey({"old": old, "password": new})
    print(a.get("error") or f"Changed. {len(a['entries'])} entries are in it." + (" Turn Face ID on again in Passwords." if a.get("remembered") is False else ""))


def main():
    if sys.argv[1:2] == ["passwd"] and len(sys.argv) < 4:
        ctypes.CDLL(None).prctl(4, 0, 0, 0, 0)
        shared = Path.home() / "Shared"
        return passwd(sys.argv[2] if len(sys.argv) == 3 else str((shared if shared.is_dir() else Path.home() / "Documents") / "Passwords.kdbx"))
    if sys.argv[1:] != ["serve"]:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    ctypes.CDLL(None).prctl(4, 0, 0, 0, 0)                  # no core dumps, no other program reading its memory
    v = Vault()
    for line in sys.stdin:
        print(json.dumps(answer(v, line), ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()

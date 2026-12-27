#!/usr/bin/env python3
"""passkey.py — Lumen's Passwords as a security key, so any browser can use passkeys.

Linux browsers know passkeys only from a USB security key. This is one, in software: a
virtual HID device (/dev/uhid) that speaks CTAP 2.0. It holds no secrets and decides
nothing. What a site asks for goes to the shell as a line of JSON, the shell asks you, and
scripts/vault.py makes the signature. Nothing here ever sees a private key.

  passkey.py serve     until stdin closes. Out, one line each:
      {"ready": true}
      {"n", "ask": "make", rp, rpName, user, display, handle, hash, algs, exclude, uv}
      {"n", "ask": "get",  rp, hash, allow, uv, up}      up false: the browser only looks
                                                         which of its keys are here
      {"n", "ask": "touch"}                              just "is someone there?"
      {"n", "ask": "gone"}                               the browser gave up
    In: {"n", "auth", "sig", "id"?, "alg"?, "handle"?, "user"?}   or {"n", "ok": true}
        or {"n", "error": "denied" | "none" | "excluded" | "algorithm" | "failed"}
      (bytes as base64url)
  passkey.py check     exit 0 when /dev/uhid can be used (scripts/passkey-setup.sh)

Spec: https://fidoalliance.org/specs/fido-v2.0-ps-20190130/
"""
import base64
import errno
import json
import os
import secrets
import select
import struct
import sys
import time

UHID = "/dev/uhid"
AAGUID = bytes.fromhex("6c756d656e4b4e4f9d1b0a5e7c3f2a84")          # what kind of key this is: the same for everyone
PACKET, MAX_MESSAGE = 64, 64 - 7 + 128 * (64 - 5)
BROADCAST = 0xFFFFFFFF
PING, MSG, INIT, WINK, CBOR, CANCEL, KEEPALIVE, ERROR = 0x01, 0x03, 0x06, 0x08, 0x10, 0x11, 0x3B, 0x3F
WAIT = 120                                                          # seconds for you to answer

OK, INVALID_COMMAND, INVALID_LENGTH, CBOR_TYPE, CBOR_BAD, MISSING, EXCLUDED = 0x00, 0x01, 0x03, 0x11, 0x12, 0x14, 0x19
ALGORITHM, DENIED, OPTION, CANCELLED, NONE, TIMED_OUT, NOT_ALLOWED, NO_PIN, OTHER = 0x26, 0x27, 0x2B, 0x2D, 0x2E, 0x2F, 0x30, 0x35, 0x7F
SAID = {"denied": DENIED, "none": NONE, "excluded": EXCLUDED, "algorithm": ALGORITHM}


def b64(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def unb64(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


# ── CBOR, as much of it as CTAP uses ────────────────────────────────────────
def dump(x):
    def head(kind, n):
        for i, (limit, f) in enumerate(((24, None), (1 << 8, ">B"), (1 << 16, ">H"), (1 << 32, ">I"), (1 << 64, ">Q"))):
            if n < limit:
                return bytes([kind << 5 | (n if f is None else 23 + i)]) + (b"" if f is None else struct.pack(f, n))
        raise ValueError("too big")
    if x is True or x is False:
        return b"\xf5" if x else b"\xf4"
    if isinstance(x, int):
        return head(0, x) if x >= 0 else head(1, -1 - x)
    if isinstance(x, bytes):
        return head(2, len(x)) + x
    if isinstance(x, str):
        return head(3, len(x.encode())) + x.encode()
    if isinstance(x, list):
        return head(4, len(x)) + b"".join(map(dump, x))
    if isinstance(x, dict):
        rows = sorted(((dump(k), dump(v)) for k, v in x.items()), key=lambda r: (r[0][0] >> 5, len(r[0]), r[0]))
        return head(5, len(x)) + b"".join(k + v for k, v in rows)
    raise TypeError(type(x))


def load(data):
    def item(i, depth):
        if depth > 8:
            raise ValueError("too deep")
        kind, n = data[i] >> 5, data[i] & 31
        i += 1
        if kind == 7:
            if n in (20, 21, 22):
                return {20: False, 21: True, 22: None}[n], i
            raise ValueError("not used here")
        if n > 23:
            if n > 27:
                raise ValueError("no fixed length")
            size = 1 << (n - 24)
            if i + size > len(data):
                raise ValueError("cut short")
            n, i = int.from_bytes(data[i:i + size], "big"), i + size
        if kind < 2:
            return (n if kind == 0 else -1 - n), i
        if n > len(data) - i:
            raise ValueError("cut short")
        if kind in (2, 3):
            raw = data[i:i + n]
            return (raw if kind == 2 else raw.decode()), i + n
        if kind == 4:
            out = []
            for _ in range(n):
                v, i = item(i, depth + 1)
                out.append(v)
            return out, i
        if kind == 5:
            out = {}
            for _ in range(n):
                k, i = item(i, depth + 1)
                if not isinstance(k, (int, str, bytes)) or k in out:
                    raise ValueError("bad key")
                out[k], i = item(i, depth + 1)
            return out, i
        raise ValueError("not used here")
    try:
        v, end = item(0, 0)
    except IndexError:
        raise ValueError("cut short") from None
    if end != len(data):
        raise ValueError("more than one")
    return v


class Refuse(Exception):
    def __init__(self, code):
        self.code = code


def need(m, key, kind):
    if key not in m:
        raise Refuse(MISSING)
    if not isinstance(m[key], kind) or isinstance(m[key], bool):
        raise Refuse(CBOR_TYPE)
    return m[key]


def key_ids(m, key):
    out = []
    for d in m.get(key) or []:
        if not isinstance(d, dict):
            raise Refuse(CBOR_TYPE)
        if d.get("type") == "public-key":
            out.append(b64(need(d, "id", bytes)))
    return out


class Key:
    """The security key. `send` takes 64-byte packets for the browser, `ask` a dict for the shell."""

    def __init__(self, send, ask, clock=time.monotonic):
        self.send_packet, self.ask, self.clock = send, ask, clock
        self.channels, self.part, self.job, self.count = set(), None, None, 0
        # part: a message still coming in · job: what you're being asked

    # ── packets ──
    def send(self, cid, cmd, data=b""):
        self.send_packet((struct.pack(">IBH", cid, 0x80 | cmd, len(data)) + data[:PACKET - 7]).ljust(PACKET, b"\0"))
        rest, seq = data[PACKET - 7:], 0
        while rest:
            self.send_packet((struct.pack(">IB", cid, seq) + rest[:PACKET - 5]).ljust(PACKET, b"\0"))
            rest, seq = rest[PACKET - 5:], seq + 1

    def error(self, cid, code):
        self.send(cid, ERROR, bytes([code]))

    def packet(self, p):
        if len(p) < 7:
            return
        cid, first = struct.unpack(">IB", p[:5])
        if cid == 0:
            return
        if first & 0x80:
            cmd, size = first & 0x7F, struct.unpack(">H", p[5:7])[0]
            if cmd == INIT:
                return self.hello(cid, p[7:7 + size])
            if cid not in self.channels:
                return self.error(cid, 0x0B)
            if cmd == CANCEL:
                if self.job and self.job["cid"] == cid:
                    self.ask({"n": self.job["n"], "ask": "gone"})
                    self.finish(CANCELLED)
                return
            if self.job or (self.part and self.part["cid"] != cid):
                return self.error(cid, 0x06)                        # busy
            if size > MAX_MESSAGE:
                return self.error(cid, 0x03)
            self.part = {"cid": cid, "cmd": cmd, "size": size, "data": p[7:], "seq": 0, "at": self.clock()}
        else:
            if not self.part or self.part["cid"] != cid:
                return
            if first != self.part["seq"]:
                self.part = None
                return self.error(cid, 0x04)
            self.part["data"] += p[5:]
            self.part["seq"] += 1
        if len(self.part["data"]) >= self.part["size"]:
            m, self.part = self.part, None
            self.message(cid, m["cmd"], m["data"][:m["size"]])

    def hello(self, cid, nonce):
        if len(nonce) != 8:
            return self.error(cid, 0x03)
        if cid == BROADCAST:
            new = secrets.randbelow(BROADCAST - 1) + 1
            self.channels = set(list(self.channels)[-63:]) | {new} | ({self.job["cid"]} if self.job else set())
        else:                                                       # start again on this channel
            new = cid
            if self.part and self.part["cid"] == cid:
                self.part = None
            if self.job and self.job["cid"] == cid:
                self.ask({"n": self.job["n"], "ask": "gone"})
                self.job = None
        self.send(cid, INIT, nonce + struct.pack(">IBBBBB", new, 2, 1, 0, 0, 0x04 | 0x08))       # CBOR, and no old U2F

    def message(self, cid, cmd, data):
        if cmd == PING:
            return self.send(cid, PING, data)
        if cmd != CBOR:
            return self.error(cid, 0x01)
        if not data:
            return self.error(cid, 0x03)
        try:
            body = load(data[1:]) if len(data) > 1 else {}
            if not isinstance(body, dict):
                raise Refuse(CBOR_TYPE)
            self.command(cid, data[0], body)
        except Refuse as r:
            self.send(cid, CBOR, bytes([r.code]))
        except (ValueError, UnicodeDecodeError):
            self.send(cid, CBOR, bytes([CBOR_BAD]))

    # ── what a browser asks ──
    def command(self, cid, what, m):
        if what == 0x04:
            info = {1: ["FIDO_2_0"], 3: AAGUID, 4: {"rk": True, "up": True, "uv": True, "plat": False}, 5: MAX_MESSAGE}
            return self.send(cid, CBOR, bytes([OK]) + dump(info))
        if what not in (0x01, 0x02):
            raise Refuse(NOT_ALLOWED if what in (0x07, 0x08) else INVALID_COMMAND)
        make = what == 0x01
        hash_ = need(m, 1 if make else 2, bytes)
        options = m.get(7 if make else 5) or {}
        if not isinstance(options, dict):
            raise Refuse(CBOR_TYPE)
        pin = m.get(8 if make else 6)
        if pin == b"":                                              # Firefox and Chrome, with several keys plugged in: "which one?"
            return self.wait(cid, {"ask": "touch"}, lambda a: Refuse(NO_PIN))
        if pin is not None:
            raise Refuse(NO_PIN)
        if len(hash_) != 32:
            raise Refuse(INVALID_LENGTH)
        uv = options.get("uv") is True
        if make:
            rp, user, algs = need(m, 2, dict), need(m, 3, dict), need(m, 4, list)
            if options.get("up") is False:
                raise Refuse(OPTION)
            handle = need(user, "id", bytes)
            if not 1 <= len(handle) <= 64:
                raise Refuse(INVALID_LENGTH)
            wanted = [a.get("alg") for a in algs if isinstance(a, dict) and a.get("type") == "public-key"]
            if not {-7, -8} & set(wanted):
                raise Refuse(ALGORITHM)
            q = {"ask": "make", "rp": need(rp, "id", str), "rpName": str(rp.get("name") or ""), "user": str(user.get("name") or ""), "display": str(user.get("displayName") or ""),
                 "handle": b64(handle), "hash": b64(hash_), "algs": [a for a in wanted if a in (-7, -8)], "exclude": key_ids(m, 5), "uv": uv}
            return self.wait(cid, q, lambda a: {1: "packed", 2: unb64(a["auth"]), 3: {"alg": a["alg"], "sig": unb64(a["sig"])}})
        q = {"ask": "get", "rp": need(m, 1, str), "hash": b64(hash_), "allow": key_ids(m, 3), "uv": uv, "up": options.get("up") is not False}
        if m.get(3) and not q["allow"]:
            raise Refuse(NONE)

        def reply(a):
            out = {1: {"id": unb64(a["id"]), "type": "public-key"}, 2: unb64(a["auth"]), 3: unb64(a["sig"])}
            if a.get("handle"):
                out[4] = {"id": unb64(a["handle"]), **({"name": a["user"]} if a.get("user") and uv else {})}
            return out
        return self.wait(cid, q, reply)

    def wait(self, cid, question, reply):
        self.count += 1
        self.job = {"cid": cid, "n": self.count, "reply": reply, "until": self.clock() + WAIT, "beat": 0, "silent": question.get("up") is False}
        self.ask({"n": self.count, **question})

    def answer(self, a):
        """From the shell. Late answers, to something the browser gave up on, are for nobody."""
        if not self.job or not isinstance(a, dict) or a.get("n") != self.job["n"]:
            return
        if a.get("error"):
            return self.finish(SAID.get(a["error"], OTHER))
        try:
            r = self.job["reply"](a)
            self.finish(r.code if isinstance(r, Refuse) else OK, None if isinstance(r, Refuse) else r)
        except (KeyError, ValueError, TypeError):
            self.finish(OTHER)

    def finish(self, code, body=None):
        job, self.job = self.job, None
        self.send(job["cid"], CBOR, bytes([code]) + (dump(body) if body else b""))

    def tick(self):
        """Every 100 ms: tell the browser someone is being asked, and don't wait for ever."""
        now = self.clock()
        if self.part and now - self.part["at"] > 3:
            cid, self.part = self.part["cid"], None
            self.error(cid, 0x05)
        if self.job:
            if now > self.job["until"]:
                self.ask({"n": self.job["n"], "ask": "gone"})
                return self.finish(TIMED_OUT)
            if now - self.job["beat"] >= 0.09:
                self.job["beat"] = now
                self.send(self.job["cid"], KEEPALIVE, bytes([1 if self.job["silent"] else 2]))

    def gone(self):
        """The browser closed the device."""
        if self.job:
            self.ask({"n": self.job["n"], "ask": "gone"})
        self.job = self.part = None


# ── the device ──────────────────────────────────────────────────────────────
DESCRIPTOR = bytes.fromhex("06d0f10901a1010920150026ff007508954081020921150026ff00750895409102c0")
DESTROY, CLOSE, OUTPUT, GET_REPORT, GET_REPLY, CREATE2, INPUT2, SET_REPORT, SET_REPLY = 1, 5, 6, 9, 10, 11, 12, 13, 14
EVENT = 4 + 128 + 64 + 64 + 2 + 2 + 16 + 4096


def serve():
    try:
        fd = os.open(UHID, os.O_RDWR | os.O_CLOEXEC | os.O_NONBLOCK)
    except OSError as e:
        say({"error": "setup" if e.errno in (errno.EACCES, errno.EPERM, errno.ENOENT, errno.ENODEV) else "failed"})
        return 1
    os.write(fd, struct.pack("<I128s64s64sHHIIII", CREATE2, b"Lumen Passwords", b"", b"", len(DESCRIPTOR), 3, 0, 0, 1, 0) + DESCRIPTOR.ljust(4096, b"\0"))
    key = Key(lambda p: os.write(fd, struct.pack("<IH", INPUT2, len(p)) + p), say)
    say({"ready": True})
    typed = b""
    try:
        while True:
            for f in select.select([fd, 0], [], [], 0.1 if key.job or key.part else None)[0]:
                if f == 0:
                    got = os.read(0, 65536)
                    if not got:
                        return 0
                    *lines, typed = (typed + got).split(b"\n")
                    for line in lines:
                        try:
                            key.answer(json.loads(line))
                        except ValueError:
                            pass
                    continue
                ev = os.read(fd, EVENT)
                kind = struct.unpack_from("<I", ev)[0]
                if kind == OUTPUT:
                    size = struct.unpack_from("<H", ev, 4 + 4096)[0]
                    data = ev[4:4 + size]
                    key.packet(data[1:] if size == PACKET + 1 else data)            # the first byte is the report number
                elif kind == CLOSE:
                    key.gone()
                elif kind in (GET_REPORT, SET_REPORT):
                    id_ = struct.unpack_from("<I", ev, 4)[0]
                    os.write(fd, struct.pack("<IIHH", GET_REPLY, id_, errno.EIO, 0) if kind == GET_REPORT else struct.pack("<IIH", SET_REPLY, id_, errno.EIO))
            key.tick()
    finally:
        os.write(fd, struct.pack("<I", DESTROY))
        os.close(fd)


def say(x):
    print(json.dumps(x, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    if sys.argv[1:] == ["check"]:
        sys.exit(0 if os.access(UHID, os.R_OK | os.W_OK) else 1)
    if sys.argv[1:] != ["serve"]:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    sys.exit(serve())

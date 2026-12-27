#!/usr/bin/env python3
"""remote-input.py — your phone as a mouse and keyboard, on Hyprland.

KDE Connect's "Remote input" asks the desktop portal for RemoteDesktop, and Hyprland's
portal doesn't have it. This is that part: the portal starts it when something asks, you
allow it once, and it plays the movements and keys through /dev/uinput. It stops by itself
a minute after the last session closes.

  remote-input.py setup     lets the portal find it (three small files in your home), and
                            restarts the portal and KDE Connect so they look again
  remote-input.py remove    takes that away
  remote-input.py status    ready | off | nouinput
  remote-input.py serve     what D-Bus starts

Interface: https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.impl.portal.RemoteDesktop.html
(version 1: without ConnectToEIS, which KDE Connect then does without.)
"""
import fcntl
import json
import os
import re
import struct
import subprocess
import sys
import time
from pathlib import Path

NAME = "org.freedesktop.impl.portal.desktop.lumen"
IFACE = "org.freedesktop.impl.portal.RemoteDesktop"
HOME = Path.home()
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
PORTAL = DATA / "xdg-desktop-portal/portals/lumen.portal"
SERVICE = DATA / f"dbus-1/services/{NAME}.service"
CHOICE = CONFIG / "xdg-desktop-portal/hyprland-portals.conf"
LINE = f"{IFACE} = lumen"
KEYBOARD, POINTER = 1, 2
IDLE = 60

XML = f"""<node>
<interface name="{IFACE}">
 <method name="CreateSession"><arg type="o" direction="in"/><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
 <method name="SelectDevices"><arg type="o" direction="in"/><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
 <method name="Start"><arg type="o" direction="in"/><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
 <method name="NotifyPointerMotion"><arg type="o" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="d" direction="in"/><arg type="d" direction="in"/></method>
 <method name="NotifyPointerButton"><arg type="o" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="in"/></method>
 <method name="NotifyPointerAxis"><arg type="o" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="d" direction="in"/><arg type="d" direction="in"/></method>
 <method name="NotifyPointerAxisDiscrete"><arg type="o" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="in"/><arg type="i" direction="in"/></method>
 <method name="NotifyKeyboardKeycode"><arg type="o" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="in"/></method>
 <method name="NotifyKeyboardKeysym"><arg type="o" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="in"/></method>
 <property name="AvailableDeviceTypes" type="u" access="read"/><property name="version" type="u" access="read"/>
</interface>
<interface name="org.freedesktop.impl.portal.Session"><method name="Close"/><signal name="Closed"/><property name="version" type="u" access="read"/></interface>
<interface name="org.freedesktop.impl.portal.Request"><method name="Close"/></interface>
</node>"""

# ── keys and the mouse, through the kernel ──────────────────────────────────
EV_SYN, EV_KEY, EV_REL = 0, 1, 2
REL_X, REL_Y, REL_HWHEEL, REL_WHEEL, REL_WHEEL_HI, REL_HWHEEL_HI = 0, 1, 6, 8, 11, 12
SHIFT, MODS = 42, {29, 97, 56, 100, 125, 126}                       # Ctrl, Alt, Super
SET_EV, SET_KEY, SET_REL, DEV_SETUP, DEV_CREATE = 0x40045564, 0x40045565, 0x40045566, 0x405C5503, 0x5501

# a US keyboard: character → (key, with Shift)
CHARS = {" ": (57, False), "\n": (28, False), "\r": (28, False), "\t": (15, False), "\b": (14, False), "\x1b": (1, False)}
for keys, plain, shifted in ((range(2, 14), "1234567890-=", "!@#$%^&*()_+"), (range(16, 28), "qwertyuiop[]", "QWERTYUIOP{}"), (range(30, 42), "asdfghjkl;'`", 'ASDFGHJKL:"~'),
                             (range(43, 54), "\\zxcvbnm,./", "|ZXCVBNM<>?")):
    for k, a, b in zip(keys, plain, shifted):
        CHARS[a], CHARS[b] = (k, False), (k, True)


def character(sym):
    """An X keysym as the character it types, or None."""
    if 0x20 <= sym <= 0x7E or 0xA0 <= sym <= 0xFF:
        return chr(sym)
    if 0x01000100 <= sym <= 0x0110FFFF:
        return chr(sym - 0x01000000)
    return {0xFF08: "\b", 0xFF09: "\t", 0xFF0D: "\r", 0xFF8D: "\r", 0xFF1B: "\x1b", 0x20AC: "€"}.get(sym)


class Hands:
    def __init__(self):
        self.fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK | os.O_CLOEXEC)
        for ev in (EV_KEY, EV_REL):
            fcntl.ioctl(self.fd, SET_EV, ev)
        for k in [*range(1, 249), *range(0x110, 0x118)]:
            fcntl.ioctl(self.fd, SET_KEY, k)
        for r in (REL_X, REL_Y, REL_HWHEEL, REL_WHEEL, REL_WHEEL_HI, REL_HWHEEL_HI):
            fcntl.ioctl(self.fd, SET_REL, r)
        fcntl.ioctl(self.fd, DEV_SETUP, struct.pack("<HHHH80sI", 6, 0, 0, 1, b"Lumen remote input", 0))
        fcntl.ioctl(self.fd, DEV_CREATE)
        time.sleep(0.3)                                             # the compositor has to notice it first

    def emit(self, *events):
        for t, c, v in [*events, (EV_SYN, 0, 0)]:
            os.write(self.fd, struct.pack("<qqHHi", 0, 0, t, c, v))

    def close(self):
        os.close(self.fd)


class Input:
    """What the portal asks for, as kernel events. `type_text` is for what a US keyboard has no key for."""

    def __init__(self, hands, us=True, type_text=None):
        self.hands, self.us = hands, us
        self.type_text = type_text or (lambda c: subprocess.run(["wtype", "--", c], timeout=3, check=False))
        self.over = {"x": 0.0, "y": 0.0, "v": 0.0, "h": 0.0, "nv": 0, "nh": 0}
        self.down, self.shifted = set(), set()

    def whole(self, axis, d):
        self.over[axis] += d
        n = int(self.over[axis])
        self.over[axis] -= n
        return n

    def move(self, dx, dy):
        ev = [(EV_REL, c, n) for c, n in ((REL_X, self.whole("x", dx)), (REL_Y, self.whole("y", dy))) if n]
        if ev:
            self.hands.emit(*ev)

    def scroll(self, right, down):
        """In pixels, 15 to a notch; the wheel counts up and right, 120 to a notch."""
        ev = []
        for axis, notches, fine, coarse, d in (("v", "nv", REL_WHEEL_HI, REL_WHEEL, -down), ("h", "nh", REL_HWHEEL_HI, REL_HWHEEL, right)):
            n = self.whole(axis, d * 8)
            if not n:
                continue
            ev.append((EV_REL, fine, n))
            self.over[notches] += n
            whole = int(self.over[notches] / 120)
            if whole:
                self.over[notches] -= whole * 120
                ev.append((EV_REL, coarse, whole))
        if ev:
            self.hands.emit(*ev)

    def key(self, code, on):
        if not 0 < code < 0x300:
            return
        (self.down.add if on else self.down.discard)(code)
        self.hands.emit((EV_KEY, code, 1 if on else 0))

    def sym(self, sym, on):
        c = character(sym)
        if c is None:
            return
        k = CHARS.get(c)
        # Ctrl+C is a key; "é", or any letter on another layout, is a character
        if k and (self.us or self.down & MODS or c < " "):
            code, shift = k
            if on and shift and SHIFT not in self.down:
                self.shifted.add(code)
                self.key(SHIFT, True)
            self.key(code, on)
            if not on and code in self.shifted:
                self.shifted.discard(code)
                if not self.shifted:
                    self.key(SHIFT, False)
        elif on:
            self.type_text(c)

    def let_go(self):
        for code in list(self.down):
            self.key(code, False)
        self.shifted.clear()


class Dry:                                                          # tests: say it, don't do it
    def emit(self, *events):
        print(json.dumps(events), flush=True)

    def close(self):
        pass


def us_layout():
    try:
        o = json.loads(subprocess.run(["hyprctl", "getoption", "input:kb_layout", "-j"], capture_output=True, text=True, timeout=2).stdout)
        return o.get("str", "us").split(",")[0].strip() in ("us", "in", "")
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return True


# ── the portal's side ───────────────────────────────────────────────────────
def serve():
    from gi.repository import Gio, GLib
    dry = os.environ.get("LUMEN_REMOTE_DRY")                        # "yes" | "no": what the person answers
    node = Gio.DBusNodeInfo.new_for_xml(XML)
    face = {i.name: i for i in node.interfaces}
    loop = GLib.MainLoop()
    sessions, asked, tool = {}, {}, {"in": None}
    last = [time.monotonic()]

    def hands():
        if not tool["in"]:
            tool["in"] = Input(Dry() if dry else Hands(), us_layout())
        return tool["in"]

    def drop(path):
        s = sessions.pop(path, None)
        if s:
            bus.unregister_object(s["reg"])
        if tool["in"] and not any(x["on"] for x in sessions.values()):
            tool["in"].let_go()
            tool["in"].hands.close()
            tool["in"] = None

    def session_call(_b, _s, path, _i, _m, _p, inv):
        drop(path)
        inv.return_value(None)

    def result(inv, code, **r):
        inv.return_value(GLib.Variant("(ua{sv})", (code, r)))

    def permit(handle, app, then):
        """Ask on the screen. then(True) only for a press on Allow."""
        if dry:
            return then(dry == "yes")
        who = "KDE Connect" if "kdeconnect" in app or not app else app
        text = "Your paired phone wants to move the mouse and type." if who == "KDE Connect" else "It could click and type anything you can."
        try:
            p = Gio.Subprocess.new(["notify-send", "--app-name=Remote input", "--icon=input-mouse", "--urgency=critical", "--wait", "--action=yes=Allow", "--action=no=Not now",
                                    f"Let {who} control this computer?", text], Gio.SubprocessFlags.STDOUT_PIPE)
        except GLib.Error:
            return then(False)
        reg = bus.register_object(handle, face["org.freedesktop.impl.portal.Request"], lambda *a: (p.force_exit(), a[-1].return_value(None)), None, None)
        asked[handle] = p

        def done(proc, res):
            asked.pop(handle, None)
            bus.unregister_object(reg)
            try:
                _ok, out, _err = proc.communicate_utf8_finish(res)
            except GLib.Error:
                out = ""
            then((out or "").strip() == "yes")
        p.communicate_utf8_async(None, None, done)

    def call(_bus, _sender, _path, _iface, method, params, inv):
        last[0] = time.monotonic()
        a = params.unpack()
        if method == "CreateSession":
            _handle, session, app, _o = a
            reg = bus.register_object(session, face["org.freedesktop.impl.portal.Session"], session_call, lambda *_: GLib.Variant("u", 1), None)
            sessions[session] = {"app": app, "reg": reg, "on": False, "types": KEYBOARD | POINTER, "known": False, "keep": 0}
            return result(inv, 0, session_id=GLib.Variant("s", session.rsplit("/", 1)[-1]))
        s = sessions.get(a[1] if method in ("SelectDevices", "Start") else a[0])
        if s is None:
            return inv.return_dbus_error("org.freedesktop.portal.Error.NotFound", "No such session")
        if method == "SelectDevices":
            o = a[3]
            s["types"] = (o.get("types") or 3) & 3
            s["keep"] = min(int(o.get("persist_mode", 0)), 2)
            # the portal hands back what we gave it for this app, once you've allowed it
            s["known"] = tuple(o.get("restore_data") or ())[:2] == ("lumen", 1)
            return result(inv, 0)
        if method == "Start":
            def answered(yes):
                if not yes or a[1] not in sessions:
                    return result(inv, 1)
                try:
                    hands()
                except OSError:
                    return result(inv, 2)
                s["on"] = True
                r = {"devices": GLib.Variant("u", s["types"])}
                if s["keep"]:
                    r.update(persist_mode=GLib.Variant("u", s["keep"]), restore_data=GLib.Variant("(suv)", ("lumen", 1, GLib.Variant("b", True))))
                result(inv, 0, **r)
            return answered(True) if s["known"] else permit(a[0], s["app"], answered)
        if not s["on"]:
            return inv.return_dbus_error("org.freedesktop.portal.Error.NotAllowed", "Not started")
        i = hands()
        pointer = "Pointer" in method
        if not s["types"] & (POINTER if pointer else KEYBOARD):
            return inv.return_dbus_error("org.freedesktop.portal.Error.NotAllowed", "Not asked for")
        if method == "NotifyPointerMotion":
            i.move(a[2], a[3])
        elif method == "NotifyPointerButton" and 0x110 <= a[2] < 0x118:
            i.key(a[2], a[3])
        elif method == "NotifyPointerAxis":
            # KDE Connect counts up as positive here (it turns it round only for libei)
            i.scroll(a[2], -a[3] if "kdeconnect" in s["app"] or not s["app"] else a[3])
        elif method == "NotifyPointerAxisDiscrete":
            i.scroll(*((0, a[3] * 15) if a[2] == 0 else (a[3] * 15, 0)))
        elif method == "NotifyKeyboardKeycode":
            i.key(a[2], a[3])
        elif method == "NotifyKeyboardKeysym":
            i.sym(a[2], a[3])
        inv.return_value(None)

    def idle():
        if not sessions and not asked and time.monotonic() - last[0] > IDLE:
            loop.quit()
        return True

    bus = Gio.bus_get_sync(Gio.BusType.SESSION)
    bus.register_object("/org/freedesktop/portal/desktop", face[IFACE], call, lambda _b, _s, _p, _i, prop: GLib.Variant("u", 1 if prop == "version" else KEYBOARD | POINTER), None)
    Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.NONE, None, lambda *_: loop.quit())
    # the portal went away: nobody is left to close its sessions
    Gio.bus_watch_name_on_connection(bus, "org.freedesktop.portal.Desktop", Gio.BusNameWatcherFlags.NONE, None, lambda *_: [drop(p) for p in list(sessions)])
    GLib.timeout_add_seconds(10, idle)
    try:
        loop.run()
    finally:
        for p in list(sessions):
            drop(p)


# ── where the portal looks ──────────────────────────────────────────────────
def choose(text, on):
    """hyprland-portals.conf with or without our line; everything else as it was."""
    lines = [l for l in text.splitlines() if not re.match(rf"\s*{re.escape(IFACE)}\s*=\s*lumen\s*$", l)]
    if on:
        at = next((i for i, l in enumerate(lines) if l.strip() == "[preferred]"), None)
        if at is None:
            lines += ["[preferred]", "default = hyprland;gtk"]
            at = len(lines) - 2
        lines.insert(at + 1, LINE)
    return "\n".join(lines) + "\n"


def setup(on):
    if on:
        PORTAL.parent.mkdir(parents=True, exist_ok=True)
        SERVICE.parent.mkdir(parents=True, exist_ok=True)
        PORTAL.write_text(f"[portal]\nDBusName={NAME}\nInterfaces={IFACE}\nUseIn=Hyprland\n")
        SERVICE.write_text(f"[D-BUS Service]\nName={NAME}\nExec={Path(__file__).resolve()} serve\n")
        CHOICE.parent.mkdir(parents=True, exist_ok=True)
        old = CHOICE.read_text() if CHOICE.exists() else ""
        CHOICE.write_text(choose(old, True))                        # through a link, if it is one
    else:
        PORTAL.unlink(missing_ok=True)
        SERVICE.unlink(missing_ok=True)
        if CHOICE.exists():
            CHOICE.write_text(choose(CHOICE.read_text(), False))
    subprocess.run(["busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ReloadConfig"], capture_output=True)
    subprocess.run(["systemctl", "--user", "try-restart", "xdg-desktop-portal.service"], capture_output=True)
    # KDE Connect doesn't notice the portal restarting and would keep talking to a session
    # that's gone: close it, and D-Bus starts it afresh for the next question
    if subprocess.run(["busctl", "--user", "call", "--auto-start=no", "org.kde.kdeconnect", "/MainApplication", "org.qtproject.Qt.QCoreApplication", "quit"], capture_output=True).returncode == 0:
        time.sleep(1)
        subprocess.run(["timeout", "15", "kdeconnect-cli", "--refresh"], capture_output=True)


def status():
    if not os.access("/dev/uinput", os.W_OK):
        return "nouinput"
    return "ready" if PORTAL.exists() and SERVICE.exists() and CHOICE.exists() and LINE in CHOICE.read_text() else "off"


if __name__ == "__main__":
    import warnings
    warnings.simplefilter("ignore", DeprecationWarning)
    what = sys.argv[1:]
    if what == ["serve"]:
        serve()
    elif what in (["setup"], ["remove"]):
        setup(what == ["setup"])
        print(status())
    elif what == ["status"]:
        print(status())
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)

#!/usr/bin/env python3
"""pointer-gestures.py — gestures made with the pointer itself (mouse or touchpad).

  wiggle   shake the pointer quickly, side to side or up and down → {"gesture": "wiggle"}
           Never while a button is held (dragging, selecting, drawing) or with two
           or more fingers on the touchpad (scrolling, gestures).
           (the shell makes the pointer big for a moment)

Reads pointer devices only (their Handlers have "mouse" and not "kbd" — never a
keyboard), read-only and without grabbing them, so they work exactly as before.
You're in the `input` group. Devices plugged in later are picked up.

  pointer-gestures.py run [gentle|normal|firm]   (the shell runs it while Settings → Mouse → Shake to find it is on)
  pointer-gestures.py devices  which devices it would read
"""
import json, os, re, select, struct, sys, time

EV_REL, EV_ABS, EV_KEY, EV_SYN = 0x02, 0x03, 0x01, 0x00
REL_X, REL_Y, ABS_X, ABS_Y, BTN_TOUCH = 0x00, 0x01, 0x00, 0x01, 0x14a
BUTTONS = range(0x110, 0x118)           # BTN_LEFT … BTN_TASK: held = a drag, never a shake
FMT = "llHHi"
SIZE = struct.calcsize(FMT)
# A shake is deliberate, and unlike ordinary quick movement it goes nowhere:
#   SWINGS there-and-back swings in WINDOW s, each within GAP s of the last,
#   each a real one (`travel`: about 3 cm of finger on a touchpad, 1.5 cm of a
#   ~1000 DPI mouse),
#   all about as long (the shortest at least EVEN of the longest),
#   along one line (the other axis moves at most ACROSS as much: no circles),
#   ending near where it began (within DRIFT of the longest swing).
# Not within CLICK s of a button, nor again within COOLDOWN s.
SWINGS, WINDOW, GAP, COOLDOWN = 9, 1.7, 0.25, 2.0
PAD_MM, MOUSE = (32, 24), 600           # travel: touchpad across / up and down; mouse counts
EVEN, ACROSS, DRIFT, CLICK = 0.45, 0.5, 1.2, 0.6
BTN_TOOL_DOUBLETAP, BTN_TOOL_TRIPLETAP, BTN_TOOL_QUADTAP, BTN_TOOL_QUINTTAP = 0x14d, 0x14e, 0x14f, 0x148
# Settings → Mouse → Shake to find it: how hard you have to shake (travel ×)
SENS = {"gentle": 0.6, "normal": 1.0, "firm": 1.35}


def devices():
    out = []
    for b in open("/proc/bus/input/devices").read().split("\n\n"):
        h = re.search(r"^H: Handlers=(.*)$", b, re.M)
        n = re.search(r'^N: Name="(.*)"$', b, re.M)
        if not h or "mouse" not in h.group(1) or "kbd" in h.group(1):
            continue
        ev = re.search(r"\bevent(\d+)\b", h.group(1))
        if ev:
            out.append(("/dev/input/event" + ev.group(1), n.group(1) if n else "", "touchpad" in (n.group(1).lower() if n else "")))
    return out


def pad_travel(axis, lo, hi, per_mm):
    """how far a swing must go on a touchpad, in its own units"""
    size = max(1, hi - lo)
    # real millimetres when the pad knows them, but never more than half of it
    return min(PAD_MM[axis] * per_mm, size * 0.5) if per_mm > 0 else size * 0.32


def travel(fd, axis, touchpad):
    if not touchpad:
        return MOUSE
    import fcntl
    buf = bytearray(24)
    try:
        fcntl.ioctl(fd, 0x80184540 + (ABS_X, ABS_Y)[axis], buf)
        _, lo, hi, _, _, per_mm = struct.unpack("6i", bytes(buf))
    except OSError:
        lo, hi, per_mm = 0, 1000, 0
    return pad_travel(axis, lo, hi, per_mm)


class Shake:
    """Watches one axis for a shake (see the constants above)."""
    def __init__(self, travel):
        self.travel, self.last = travel, -1e9
        self.reset()

    def reset(self):
        self.dir, self.run, self.across, self.swings = 0, 0, 0, []     # swings: (time, signed length, other axis)

    def feed(self, d_along, d_across, now):
        self.across += abs(d_across)
        if d_along == 0:
            return False
        d = 1 if d_along > 0 else -1
        if d == self.dir:
            self.run += abs(d_along)
            return False
        # a turn ends a swing; a small or late one starts the count over
        if self.run < self.travel:
            self.swings = []
        else:
            if self.swings and now - self.swings[-1][0] > GAP:
                self.swings = []
            self.swings = (self.swings + [(now, self.dir * self.run, self.across)])[-SWINGS:]
        self.dir, self.run, self.across = d, abs(d_along), 0
        if len(self.swings) < SWINGS or now - self.last <= COOLDOWN or now - self.swings[0][0] > WINDOW:
            return False
        lengths = [abs(s[1]) for s in self.swings]
        if (min(lengths) < EVEN * max(lengths) or sum(s[2] for s in self.swings) > ACROSS * sum(lengths)
                or abs(sum(s[1] for s in self.swings)) > DRIFT * max(lengths)):
            return False
        self.swings, self.last = [], now
        return True


def run(sens=1.0):
    fds = {}          # fd → (path, (shake_x, shake_y), is_touchpad, state)
    rescan_at = 0.0

    def rescan():
        known = {v[0] for v in fds.values()}
        for path, _, tp in devices():
            if path in known:
                continue
            try:
                fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
            except OSError:
                continue
            fds[fd] = (path, tuple(Shake(travel(fd, a, tp) * sens) for a in (0, 1)), tp, {"x": None, "y": None, "touch": False, "held": 0, "multi": 0, "click": -1e9})

    rescan()
    if not fds:
        print(json.dumps({"error": "No mouse or touchpad found."}), flush=True)
    while True:
        now = time.monotonic()
        if now > rescan_at:
            rescan(); rescan_at = now + 10
        r, _, _ = select.select(list(fds), [], [], 2)
        for fd in r:
            path, shake, tp, st = fds[fd]
            try:
                data = os.read(fd, SIZE * 128)
            except OSError:              # unplugged
                os.close(fd); del fds[fd]; continue
            dx = dy = 0
            for i in range(0, len(data) - SIZE + 1, SIZE):
                _, _, typ, code, val = struct.unpack(FMT, data[i:i + SIZE])
                if tp and typ == EV_KEY and code in (BTN_TOOL_DOUBLETAP, BTN_TOOL_TRIPLETAP, BTN_TOOL_QUADTAP, BTN_TOOL_QUINTTAP):
                    st["multi"] = max(0, st["multi"] + (1 if val else -1))     # two fingers or more: scrolling, a gesture
                elif typ == EV_KEY and code in BUTTONS:
                    st["held"] = max(0, st["held"] + (1 if val else -1)); st["click"] = time.monotonic()
                elif not tp and typ == EV_REL and code == REL_X:
                    dx += val
                elif not tp and typ == EV_REL and code == REL_Y:
                    dy += val
                elif tp and typ == EV_KEY and code == BTN_TOUCH:
                    st["touch"] = bool(val); st["x"] = st["y"] = None
                    shake[0].reset(); shake[1].reset()             # lifted: strokes, not a shake
                elif tp and typ == EV_ABS and code in (ABS_X, ABS_Y) and st["touch"]:
                    k = "x" if code == ABS_X else "y"
                    if st[k] is not None:
                        if k == "x": dx += val - st[k]
                        else: dy += val - st[k]
                    st[k] = val
            now = time.monotonic()
            if st["held"] or st["multi"] or now - st["click"] < CLICK:
                shake[0].reset(); shake[1].reset()            # a drag, a click: start over after it
                continue
            hits = [shake[0].feed(dx, dy, now), shake[1].feed(dy, dx, now)]
            if any(hits):
                shake[0].last = shake[1].last = now; shake[0].reset(); shake[1].reset()
                print(json.dumps({"gesture": "wiggle"}), flush=True)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["devices"]:
        for d in devices():
            print("%s  %s%s" % (d[0], d[1], "  (touchpad)" if d[2] else ""))
    elif a[:1] == ["run"]:
        try:
            run(SENS.get(a[1] if len(a) > 1 else "normal", 1.0))
        except KeyboardInterrupt:
            pass
    else:
        print(__doc__); sys.exit(2)

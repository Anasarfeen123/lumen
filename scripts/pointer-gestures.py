#!/usr/bin/env python3
"""pointer-gestures.py — gestures made with the pointer itself (mouse or touchpad).

  wiggle   shake the pointer quickly, side to side or up and down → {"gesture": "wiggle"}
           Never while a button is held (dragging, selecting, drawing) or with two
           or more fingers on the touchpad (scrolling, gestures).
           (the shell makes the pointer big for a moment)

Reads pointer devices only (their Handlers have "mouse" and not "kbd" — never a
keyboard), read-only and without grabbing them, so they work exactly as before.
You're in the `input` group. Devices plugged in later are picked up.

  pointer-gestures.py run [easy|normal|hard | <factor> <swings>]   (the shell runs it while Settings → Mouse → Shake to find it is on)
  pointer-gestures.py learn    shake once: prints {"swings": n} as you go, then {"fit", "count"} for `run`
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
#   each a real one (`travel`: about 2 cm of finger on a touchpad, 1 cm of a
#   ~1000 DPI mouse), all about as long (the shortest at least EVEN of the longest),
#   roughly along one line (the other axis moves at most ACROSS as much: no circles),
#   ending near where it began (within DRIFT of the longest swing).
# Not within CLICK s of a button, nor again within COOLDOWN s.
# A turn counts once the pointer has come back SLACK of the travel: a finger slowing
# down to turn trembles by a hair, and that must not end the swing.
SWINGS, WINDOW, GAP, COOLDOWN = 6, 1.6, 0.3, 2.0
PAD_MM, MOUSE = (20, 16), 450           # travel: touchpad across / up and down; mouse counts
EVEN, ACROSS, DRIFT, CLICK, SLACK = 0.55, 0.7, 1.3, 0.6, 0.12
BTN_TOOL_DOUBLETAP, BTN_TOOL_TRIPLETAP, BTN_TOOL_QUADTAP, BTN_TOOL_QUINTTAP = 0x14d, 0x14e, 0x14f, 0x148
# Settings → Mouse → Shake to find it: how hard you have to shake (travel ×)
SENS = {"easy": 0.65, "normal": 1.0, "hard": 1.4}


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


class Turns:
    """Cuts movement along one axis into swings: (when it turned, signed length, other axis)."""
    def __init__(self, slack):
        self.slack = max(1, slack)
        self.reset()

    def reset(self):
        self.pos = self.start = self.far = 0
        self.dir, self.far_at, self.across = 0, 0, 0

    def feed(self, d_along, d_across, now):
        self.across += abs(d_across)
        self.pos += d_along
        if self.dir == 0:
            if abs(self.pos) >= self.slack:
                self.dir, self.far, self.far_at = (1 if self.pos > 0 else -1), self.pos, now
            return None
        if (self.pos - self.far) * self.dir >= 0:
            if self.pos != self.far:
                self.far, self.far_at = self.pos, now
            return None
        if abs(self.pos - self.far) < self.slack:
            return None
        swing = (self.far_at, self.far - self.start, self.across)
        self.start, self.dir, self.across = self.far, -self.dir, 0
        self.far, self.far_at = self.pos, now
        return swing


class Shake:
    """Watches one axis for a shake (see the constants above)."""
    def __init__(self, travel, count=SWINGS):
        self.travel, self.count, self.last = travel, count, -1e9
        self.turns = Turns(travel * SLACK)
        self.swings = []

    def reset(self):
        self.turns.reset(); self.swings = []

    def feed(self, d_along, d_across, now):
        s = self.turns.feed(d_along, d_across, now)
        if not s:
            return False
        if abs(s[1]) < self.travel:                                   # a small one starts the count over
            self.swings = []
            return False
        if self.swings and s[0] - self.swings[-1][0] > GAP:
            self.swings = []
        self.swings = (self.swings + [s])[-self.count:]
        if len(self.swings) < self.count or now - self.last <= COOLDOWN or now - self.swings[0][0] > WINDOW:
            return False
        lengths = [abs(s[1]) for s in self.swings]
        if (min(lengths) < EVEN * max(lengths) or sum(s[2] for s in self.swings) > ACROSS * sum(lengths)
                or abs(sum(s[1] for s in self.swings)) > DRIFT * max(lengths)):
            return False
        self.swings, self.last = [], now
        return True


class Learn:
    """Your own shake, once (Settings → Mouse → Teach it): how long your swings are, and how many."""
    def __init__(self, travels):
        self.travels = travels
        self.turns = [Turns(t * 0.08) for t in travels]
        self.swings = ([], [])

    def feed(self, dx, dy, now):
        for a, (d, o) in enumerate(((dx, dy), (dy, dx))):
            s = self.turns[a].feed(d, o, now)
            if s and abs(s[1]) >= 0.25 * self.travels[a]:
                self.swings[a].append(s)
        return self.count()

    def count(self):
        return max(map(len, self.swings))

    def done(self, now):
        n = self.count()
        return n >= 4 and now - max(s[-1][0] for s in self.swings if s) > 0.9

    def result(self):
        a = 0 if len(self.swings[0]) >= len(self.swings[1]) else 1
        got = sorted(abs(s[1]) for s in self.swings[a])
        if len(got) < 4:
            return None
        # a little under what you did, so it works on a lazier day too
        return {"fit": round(max(0.3, min(1.8, 0.65 * got[len(got) // 2] / self.travels[a])), 2),
                "count": max(4, min(8, round(len(got) * 0.7)))}


def run(sens=1.0, count=SWINGS, learn=False):
    learner, began, shown = None, time.monotonic(), 0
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
            fds[fd] = (path, tuple(Shake(travel(fd, a, tp) * sens, count) for a in (0, 1)), tp, {"x": None, "y": None, "touch": False, "held": 0, "multi": 0, "click": -1e9})

    rescan()
    if not fds:
        print(json.dumps({"error": "No mouse or touchpad found."}), flush=True)
    while True:
        now = time.monotonic()
        if now > rescan_at:
            rescan(); rescan_at = now + 10
        if learn:
            if learner and learner.done(now):
                print(json.dumps(learner.result()), flush=True); return
            if now - began > 12:
                print(json.dumps((learner and learner.result()) or {"error": "No shake seen"}), flush=True); return
        r, _, _ = select.select(list(fds), [], [], 0.2 if learn else 2)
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
            if learn:
                # the first device that moves is the one being taught
                learner = learner or Learn((shake[0].travel, shake[1].travel))
                n = learner.feed(dx, dy, now)
                if n != shown:
                    shown = n; print(json.dumps({"swings": n}), flush=True)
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
            try:
                sens = SENS.get(a[1]) or max(0.2, min(3.0, float(a[1])))
            except (IndexError, ValueError):          # also the names used before: gentle, firm
                sens = 1.0
            run(sens, max(3, min(10, int(a[2]))) if len(a) > 2 and a[2].isdigit() else SWINGS)
        except KeyboardInterrupt:
            pass
    elif a[:1] == ["learn"]:
        try:
            run(learn=True)
        except KeyboardInterrupt:
            pass
    else:
        print(__doc__); sys.exit(2)

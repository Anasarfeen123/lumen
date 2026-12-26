#!/usr/bin/env python3
"""snapshot-restore.py <file>: put a saved window layout back (scripts/snapshot.sh restore).

What's already open is moved into place, the rest is started one at a time, then the
tiled windows are put in their old order and sizes. Nothing is ever closed, and windows
that aren't part of the layout stay where they are.
"""
import json
import os
import shlex
import subprocess
import sys
import time


def hypr(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True, timeout=10).stdout


def clients():
    return [c for c in json.loads(hypr("-j", "clients") or "[]") if c.get("mapped", True)]


def lua(text):
    return json.dumps(str(text), ensure_ascii=False)


def do(expr):
    hypr("dispatch", expr)


def by_place(w):
    return (w["workspace"], w["at"][0], w["at"][1])


def claim(wanted, have):
    """Pair saved windows with open ones: same app on the same workspace first, then anywhere.
    Returns {index in wanted: client}."""
    free, out = list(have), {}
    for same_place in (True, False):
        for i, w in enumerate(wanted):
            if i in out:
                continue
            hit = next((c for c in free if c["class"] == w["class"] and (not same_place or c["workspace"]["id"] == w["workspace"])), None)
            if hit:
                free.remove(hit)
                out[i] = hit
    return out


def command(w):
    project = next((a for a in w.get("cmd") or [] if a.endswith(".kitty-session") and "/lumen/work/" in a), "")
    if project and os.path.isfile(project):         # a project's window (scripts/work.sh): all of it comes back
        with open(project) as f:
            folder = f.readline().removeprefix("# ").strip()
        return shlex.join([os.path.join(os.path.dirname(os.path.abspath(__file__)), "work.sh"), "again", folder])
    if w.get("cwd") and w["class"] == "kitty":
        return "kitty --directory " + shlex.quote(w["cwd"])
    if w.get("desktop"):
        return "gtk-launch " + shlex.quote(w["desktop"])
    return shlex.join(w.get("cmd") or [])


def start(w, known, wait=10):
    """Start one app and return its window, or None if it doesn't come up in time."""
    cmd = command(w)
    if not cmd:
        return None
    do(f'hl.dsp.exec_cmd({lua(cmd)}, {{ workspace = {lua(str(w["workspace"]) + " silent")} }})')
    end = time.monotonic() + wait
    while time.monotonic() < end:
        time.sleep(0.15)
        new = next((c for c in clients() if c["address"] not in known and c["class"] == w["class"]), None)
        if new:
            return new
    return None


def swaps(order, want):
    """The swaps that turn `order` into `want` (both lists of the same addresses)."""
    order, out = list(order), []
    for i, a in enumerate(want):
        if order[i] != a:
            j = order.index(a)
            out.append((a, order[i]))
            order[i], order[j] = order[j], order[i]
    return out


def place(pairs):
    mons = {m["id"]: m for m in json.loads(hypr("-j", "monitors") or "[]")}
    now = {c["address"]: c for c in clients()}
    pairs = [(w, now[a]) for w, a in pairs if a in now]
    for w, c in pairs:
        win = lua("address:" + c["address"])
        if c["workspace"]["id"] != w["workspace"]:
            do(f'hl.dsp.window.move({{ workspace = {w["workspace"]}, follow = false, window = {win} }})')
        if bool(c.get("floating")) != bool(w.get("floating")):
            do(f'hl.dsp.window.float({{ action = "{"enable" if w.get("floating") else "disable"}", window = {win} }})')
    time.sleep(0.3)
    now = {c["address"]: c for c in clients()}
    for ws in sorted({w["workspace"] for w, _ in pairs}):
        tiled = [(w, c["address"]) for w, c in pairs if w["workspace"] == ws and not w.get("floating")]
        tiled = sorted((t for t in tiled if t[1] in now), key=lambda t: by_place(t[0]))
        order = sorted((a for _, a in tiled), key=lambda a: tuple(now[a]["at"]))
        for a, b in swaps(order, [a for _, a in tiled]):
            do(f'hl.dsp.window.swap({{ target = {lua("address:" + b)}, window = {lua("address:" + a)} }})')
            time.sleep(0.12)
        for w, a in tiled[:-1]:                 # the last one takes what's left
            do(f'hl.dsp.window.resize({{ x = {w["size"][0]}, y = {w["size"][1]}, relative = false, window = {lua("address:" + a)} }})')
    for w, c in pairs:
        if w.get("floating"):
            m = mons.get(c.get("monitor"), {})
            win = lua("address:" + c["address"])
            do(f'hl.dsp.window.resize({{ x = {w["size"][0]}, y = {w["size"][1]}, relative = false, window = {win} }})')
            do(f'hl.dsp.window.move({{ x = {w["at"][0] + m.get("x", 0)}, y = {w["at"][1] + m.get("y", 0)}, relative = false, window = {win} }})')


def main(path):
    with open(path) as f:
        wanted = sorted(json.load(f)["windows"], key=by_place)
    have = clients()
    known = {c["address"] for c in have}
    got, missing = claim(wanted, have), 0
    pairs = []
    for i, w in enumerate(wanted):
        c = got.get(i) or start(w, known)
        if not c:
            missing += 1
            continue
        known.add(c["address"])
        pairs.append((w, c["address"]))
    place(pairs)
    print(json.dumps({"placed": len(pairs), "missing": missing}))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])

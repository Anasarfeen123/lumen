#!/usr/bin/env python3
"""Give an action other keys (Settings → Keyboard; hypr/keys.lua applies them).

  shortcuts.py set "Apps: Terminal" "SUPER + X" [--take]   --take: also when something else has them
  shortcuts.py clear "Apps: Terminal"                      no shortcut
  shortcuts.py reset "Apps: Terminal"                      back to Lumen's own
  shortcuts.py resetall

Answers {"ok": true}, {"holder": "Halo"} (taken; nothing changed) or {"error": "…"}.
"""
import json, os, re, subprocess, sys
from pathlib import Path

STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "lumen/shortcuts.tsv"
LIVE = Path(os.environ.get("XDG_RUNTIME_DIR", "/nowhere")) / f"lumen-shortcuts-{os.environ.get('HYPRLAND_INSTANCE_SIGNATURE', '')}.tsv"
MODS = ("SUPER", "CTRL", "ALT", "SHIFT")


def split(keys):
    parts = [p.strip() for p in keys.split("+") if p.strip()]
    mods = {p.upper() for p in parts if p.upper() in MODS}
    rest = [p for p in parts if p.upper() not in MODS]
    return mods, rest


def canon(keys):
    mods, rest = split(keys)
    return tuple(m for m in MODS if m in mods), (rest[-1].lower() if rest else "")


def unfit(keys):
    """Why these keys can't be a shortcut, or ''."""
    mods, rest = split(keys)
    if len(rest) != 1 or not re.fullmatch(r"[A-Za-z0-9_]{1,24}", rest[0]):
        return "Press one key together with Super, Ctrl or Alt"
    key = rest[0].lower()
    if "SUPER" in mods or {"CTRL", "ALT"} <= mods or key == "print" or re.fullmatch(r"f\d+", key):
        return ""
    return "Add Super, or Ctrl and Alt: apps use these keys themselves"


def rows(path):
    try:
        return [l.split("\t") for l in path.read_text().splitlines() if "\t" in l]
    except OSError:
        return []


def save(mine):
    STATE.parent.mkdir(parents=True, exist_ok=True)
    new = STATE.with_suffix(".new")
    new.write_text("".join(f"{i}\t{k}\n" for i, k in mine.items()))
    new.replace(STATE)


def apply():
    r = subprocess.run(["hyprctl", "eval", "LumenKeys.apply()"], capture_output=True, text=True)
    if r.returncode or r.stdout.strip() != "ok":
        subprocess.run(["hyprctl", "reload"], capture_output=True)


def main(argv):
    take = "--take" in argv
    verb, *args = [a for a in argv if a != "--take"] or [""]
    if (verb, len(args)) not in (("set", 2), ("clear", 1), ("reset", 1), ("resetall", 0)):
        return {"error": "usage"}
    mine = {r[0]: r[1] for r in rows(STATE)}
    if verb == "resetall":
        mine = {}
    else:
        me = args[0]
        live = [dict(zip(("kind", "id", "now", "def", "fixed"), r)) for r in rows(LIVE) if len(r) == 5]
        own = next((a for a in live if a["id"] == me and a["kind"] == "main" and a["fixed"] == "0"), None)
        if not own:
            return {"error": "This one can't be changed"}
        if verb == "clear":
            mine[me] = ""
        else:
            keys = own["def"] if verb == "reset" else args[1]
            if verb == "set" and unfit(keys):
                return {"error": unfit(keys)}
            on = [a for a in live if a["now"] and canon(a["now"]) == canon(keys) and not (a["kind"] == "main" and a["id"] == me)]
            # its own second way of doing it isn't in anyone's way
            others = [a for a in on if a["id"] != me]
            name = others[0]["id"].split(": ", 1)[-1] if others else ""
            name = re.sub(r"\s*(1…0|← → ↑ ↓)", "", name)
            if any(a["fixed"] == "1" for a in others):
                return {"error": f"“{name}” always keeps these keys"}
            if others and not take:
                return {"holder": name}
            for a in others:
                if a["kind"] == "main" and a["id"] in mine:
                    mine[a["id"]] = ""
            if canon(keys) == canon(own["def"]):
                mine.pop(me, None)
            else:
                mine[me] = keys
    save(mine)
    apply()
    return {"ok": True}


if __name__ == "__main__":
    print(json.dumps(main(sys.argv[1:]), ensure_ascii=False))

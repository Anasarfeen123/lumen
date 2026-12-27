#!/usr/bin/env python3
"""games.py: the games installed here, for search and Halo (services/Games.qml).

  games.py list                    JSON: [{id, store, name, icon, cover, hero, minutes, cmd, last}], most
                                   recent first (cover and hero: pictures the store already keeps here)
  games.py watch <store> <id> <name>
                                   prints "started" once the game runs and "ended" when it's over
                                   (gives up after five minutes: an update, a login…)
  games.py room                    a game is starting: takes Halo's local models out of memory
                                   (Ollama loads them again when asked) and prints
                                   {"free": MB, "app": the program holding most, "mb": how much}
Reads what Steam, Heroic (Epic, GOG, Amazon, added by hand) and Lutris keep on this
computer. Nothing is sent anywhere, and nothing is changed.
"""
import glob
import hashlib
import json
import os
import re
import sqlite3
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

HOME = Path(os.environ.get("LUMEN_GAMES_HOME") or Path.home())
NOT_GAMES = re.compile(r"^(Proton\b|Steam Linux Runtime|Steamworks Common|SteamVR$|Steam Controller)", re.I)


def read_json(path, fallback):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, ValueError):
        return fallback


def vdf(text, key):
    return re.findall(r'"%s"\s+"((?:[^"\\]|\\.)*)"' % key, text)


def steam_icon(root, appid):
    icons = glob.glob(str(HOME / f".local/share/icons/hicolor/*/apps/steam_icon_{appid}.png"))
    if icons:
        return max(icons, key=lambda p: int(re.search(r"hicolor/(\d+)", p)[1]) if re.search(r"hicolor/(\d+)", p) else 0)
    cache = root / "appcache/librarycache" / appid
    small = [p for p in cache.glob("*.jpg") if re.fullmatch(r"[0-9a-f]{40}", p.stem)]
    return str(small[0]) if small else ""


def first(*paths):
    return next((str(p) for p in paths if p and Path(p).is_file()), "")


def steam_minutes(root):
    """{appid: minutes played}, as Steam counts them on this computer"""
    out = {}
    for f in glob.glob(str(root / "userdata/*/config/localconfig.vdf")):
        try:
            t = Path(f).read_text(errors="replace")
        except OSError:
            continue
        for appid, body in re.findall(r'"(\d+)"\s*\{([^{}]*)', t):
            m = vdf(body, "Playtime")
            if m and m[0].isdigit():
                out[appid] = max(out.get(appid, 0), int(m[0]))
    return out


def heroic_art(root, app):
    """Heroic keeps pictures under a hash of their address: (cover, hero)"""
    for f in ("legendary_library", "gog_library", "nile_library", "sideload_library"):
        data = read_json(root / f"store_cache/{f}.json", {})
        for g in next((v for v in data.values() if isinstance(v, list)), []) if isinstance(data, dict) else []:
            if g.get("app_name") == app:
                at = lambda u: root / "images-cache" / hashlib.sha256(u.encode()).hexdigest() if u and not u.startswith("/") else u
                return first(at(g.get("art_square"))), first(at(g.get("art_cover")), at(g.get("art_background")))
    return "", ""


def steam():
    seen, out = set(), []
    for root in (HOME / ".local/share/Steam", HOME / ".steam/steam", HOME / ".var/app/com.valvesoftware.Steam/.local/share/Steam"):
        try:
            libs = vdf((root / "steamapps/libraryfolders.vdf").read_text(errors="replace"), "path")
        except OSError:
            continue
        flatpak, minutes = ".var/app" in str(root), steam_minutes(root)
        for lib in dict.fromkeys([str(root)] + libs):
            for manifest in sorted(Path(lib, "steamapps").glob("appmanifest_*.acf")):
                try:
                    t = manifest.read_text(errors="replace")
                except OSError:
                    continue
                appid, name = (vdf(t, "appid") or [""])[0], (vdf(t, "name") or [""])[0]
                installed = int((vdf(t, "StateFlags") or ["0"])[0]) & 4
                if not appid or not name or appid in seen or not installed or NOT_GAMES.match(name):
                    continue
                seen.add(appid)
                url, art = "steam://rungameid/" + appid, root / "appcache/librarycache" / appid
                pick = lambda n: first(art / n, *sorted(art.glob("*/" + n)))         # newer Steams put each in its own folder
                out.append(dict(id=appid, store="Steam", name=name, icon=steam_icon(root, appid), minutes=minutes.get(appid, 0),
                                cover=pick("library_600x900.jpg") or pick("library_capsule.jpg"), hero=pick("library_hero.jpg") or pick("header.jpg"),
                                last=int((vdf(t, "LastPlayed") or ["0"])[0]),
                                cmd=["flatpak", "run", "com.valvesoftware.Steam", url] if flatpak else ["steam", url]))
    return out


def heroic():
    out = []
    for root in (HOME / ".var/app/com.heroicgameslauncher.hgl/config/heroic", HOME / ".config/heroic"):
        if not root.is_dir():
            continue
        times = read_json(root / "store/timestamp.json", {})

        def add(runner, app, title):
            if not app or not title:
                return
            played = (times.get(app) or {}).get("lastPlayed", "") if isinstance(times, dict) else ""
            try:
                last = int(time.mktime(time.strptime(played[:19], "%Y-%m-%dT%H:%M:%S"))) if played else 0
            except ValueError:
                last = 0
            icon = next((str(p) for e in ("png", "jpg") for p in [root / "icons" / f"{app}.{e}"] if p.is_file()), "")
            cover, hero = heroic_art(root, app)
            minutes = (times.get(app) or {}).get("totalPlayed", 0) if isinstance(times, dict) else 0
            out.append(dict(id=app, store="Heroic", name=title, icon=icon, last=last, cover=cover, hero=hero, minutes=int(minutes or 0),
                            cmd=["xdg-open", f"heroic://launch/{runner}/{app}"]))

        epic = read_json(root / "legendaryConfig/legendary/installed.json", {})
        for app, g in (epic.items() if isinstance(epic, dict) else ()):
            if not g.get("is_dlc"):
                add("legendary", app, g.get("title"))
        for runner, installed, library, key in (("gog", "gog_store/installed.json", "store_cache/gog_library.json", "games"),
                                                ("nile", "nile_config/nile/installed.json", "store_cache/nile_library.json", "library")):
            have = read_json(root / installed, [])
            have = have.get("installed", []) if isinstance(have, dict) else have
            titles = {g.get("app_name"): g.get("title") for g in read_json(root / library, {}).get(key, [])}
            for g in have:
                app = g.get("appName") or g.get("id")
                if not g.get("is_dlc"):
                    add(runner, app, titles.get(app))
        for g in read_json(root / "sideload_apps/library.json", {}).get("games", []):
            if g.get("is_installed", True):
                add("sideload", g.get("app_name"), g.get("title"))
    return out


def lutris():
    db = HOME / ".local/share/lutris/pga.db"
    if not db.is_file():
        return []
    try:
        con = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
        rows = con.execute("select id, slug, name, lastplayed, coalesce(playtime, 0) * 60 from games where installed = 1 and name is not null").fetchall()
        con.close()
    except sqlite3.Error:
        return []
    icons = HOME / ".local/share/icons/hicolor/128x128/apps"
    art = [HOME / ".local/share/lutris", HOME / ".cache/lutris"]
    return [dict(id=str(i), store="Lutris", name=n, minutes=int(m), cover=first(*(a / f"coverart/{s}.jpg" for a in art)), hero=first(*(a / f"banners/{s}.jpg" for a in art)), last=int(p or 0), cmd=["lutris", f"lutris:rungameid/{i}"],
                 icon=str(icons / f"lutris_{s}.png") if (icons / f"lutris_{s}.png").is_file() else "") for i, s, n, p, m in rows]


def library():
    out, names = [], set()
    for g in steam() + heroic() + lutris():
        key = re.sub(r"\W+", "", g["name"].lower())
        if key not in names:                 # the same game in two places: the first one
            names.add(key)
            out.append(g)
    return sorted(out, key=lambda g: (-g["last"], g["name"].lower()))


def running(store, gid, name):
    if store == "Steam":                     # Steam's own wrapper lives exactly as long as the game
        return subprocess.run(["pgrep", "-f", rf"SteamLaunch AppId={re.escape(gid)}( |$)"], stdout=subprocess.DEVNULL).returncode == 0
    try:
        wins = json.loads(subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, text=True, timeout=5).stdout or "[]")
    except (ValueError, OSError, subprocess.SubprocessError):
        return False
    squash = lambda s: re.sub(r"\W+", "", s.lower())
    for w in wins:
        cls, title = w.get("class", ""), w.get("title", "")
        if re.search(r"heroic|lutris|^steam$", cls, re.I):
            continue
        if re.search(r"\.exe$|^steam_app_|^gamescope$", cls, re.I) or squash(name) and squash(name) in squash(title):
            return True
    return False


def watch(store, gid, name, wait=300, step=3):
    began = time.monotonic()
    while not running(store, gid, name):
        if time.monotonic() - began > wait:
            return
        time.sleep(step)
    print("started", flush=True)
    misses = 0
    while misses < 3:                        # a launcher handing over to the game isn't the end
        time.sleep(step)
        misses = 0 if running(store, gid, name) else misses + 1
    print("ended", flush=True)


def holders(proc=Path("/proc"), uid=None):
    """Programs by the memory they hold, most first, all processes of one together, what's swapped out included: [{app, mb, pids}]"""
    uid, held, pids = os.getuid() if uid is None else uid, {}, {}
    for p in proc.iterdir():
        if not p.name.isdigit():
            continue
        try:
            if p.stat().st_uid != uid:
                continue
            exe = os.path.basename(os.readlink(p / "exe")).removesuffix(" (deleted)")
            kb = sum(int(n) for n in re.findall(r"^(?:RssAnon|VmSwap):\s+(\d+)", (p / "status").read_text(), re.M))
        except OSError:
            continue
        held[exe] = held.get(exe, 0) + kb
        pids.setdefault(exe, []).append(int(p.name))
    # not the desktop itself, nor what runs the game
    held = {k: v for k, v in held.items() if not re.match(r"(qs|quickshell|hyprland|steam|wine|pressure-vessel|pv-|python|reaper)", k, re.I)}
    return [dict(app=k, mb=held[k] // 1024, pids=pids[k]) for k in sorted(held, key=held.get, reverse=True)]


def room(ollama="http://127.0.0.1:11434"):
    def ask(path, body=None):
        req = urllib.request.Request(ollama + path, json.dumps(body).encode() if body else None, {"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=3) as r:
            return json.load(r)
    try:
        for m in ask("/api/ps").get("models", []):
            ask("/api/generate", {"model": m["name"], "keep_alive": 0})
    except (OSError, ValueError, KeyError):
        pass
    free = int(re.search(r"^MemAvailable:\s+(\d+)", Path("/proc/meminfo").read_text(), re.M)[1]) // 1024
    return dict(free=free, apps=holders()[:8])


if __name__ == "__main__":
    if sys.argv[1:] == ["room"]:
        print(json.dumps(room()))
    elif sys.argv[1:2] == ["list"]:
        print(json.dumps(library()))
    elif sys.argv[1:2] == ["watch"] and len(sys.argv) == 5:
        watch(*sys.argv[2:5])
    else:
        sys.exit(__doc__)

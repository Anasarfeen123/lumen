#!/usr/bin/env python3
"""updates-more.py: updates for what neither the system's packages nor Flatpak look after.

  updates-more.py check              JSON: [{id, name, from, to, how}]; how is "" for what Lumen can
                                     update, or the command to run yourself (it needs root)
  updates-more.py install [id…]      update them (all that Lumen can, without ids), one after another
Looks for: Claude Code, Codex, npm's global packages, uv's tools, programs from crates.io, Neovim
from bob, Aeri; and, only to tell you, Ollama and the computer's firmware. Each is updated by its own
updater, for you only, never as root. Asking for the newest version sends nothing but the program's name.
"""
import concurrent.futures
import filecmp
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
from pathlib import Path

HOME = Path.home()
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
AERI = HOME / ".local/lib/ytm-rs"           # Aeri was ytm-rs, and its files still are


def run(*cmd, wait=40):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=wait, stdin=subprocess.DEVNULL)
        return r.stdout + r.stderr
    except (OSError, subprocess.TimeoutExpired):
        return ""


def web(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "lumen-updates"}), timeout=15) as r:
        return r.read().decode()


def number(text):
    m = re.search(r"\d+(?:\.\d+)+", text or "")
    return m[0] if m else ""


def newer(a, b):
    """Is a a later version than b?"""
    key = lambda v: [int(n) for n in re.findall(r"\d+", v)]
    return bool(a and b) and key(a) > key(b)


def item(id, name, now, new, how=""):
    return [dict(id=id, name=name, to=new, how=how, **{"from": now})] if newer(new, now) else []


# ── each source: what's newer ──
def claude():
    if not shutil.which("claude"):
        return []
    return item("claude", "Claude Code", number(run("claude", "--version")), json.loads(web("https://registry.npmjs.org/@anthropic-ai/claude-code/latest"))["version"])


def codex():
    if not shutil.which("codex"):
        return []
    return item("codex", "Codex", number(run("codex", "--version")), json.loads(web("https://registry.npmjs.org/@openai/codex/latest"))["version"])


def npm():
    if not shutil.which("npm"):
        return []
    prefix = Path(run("npm", "config", "get", "prefix").strip() or "/")
    if not os.access(prefix, os.W_OK):       # the system's own: its package manager sees to those
        return []
    out = run("npm", "outdated", "-g", "--json")
    found = json.loads(out[out.index("{"):out.rindex("}") + 1]) if "{" in out else {}
    return [i for n, p in found.items() if isinstance(p, dict) and n not in ("@anthropic-ai/claude-code", "@openai/codex")
            for i in item("npm:" + n, n, p.get("current", ""), p.get("latest", ""))]


def uv():
    if not shutil.which("uv"):
        return []
    return [i for n, a, b in re.findall(r"^(\S+) v(\S+) \[latest: (\S+?)\]", run("uv", "tool", "list", "--outdated"), re.M) for i in item("uv:" + n, n, a, b)]


def crates():
    try:
        have = re.findall(r'^"(\S+) (\S+) \(registry\+', (HOME / ".cargo/.crates.toml").read_text(), re.M)
    except OSError:
        return []
    if not shutil.which("cargo"):
        return []
    out = []
    for n, v in have:
        path = {1: "1/", 2: "2/", 3: f"3/{n[0]}/"}.get(len(n), f"{n[:2]}/{n[2:4]}/") + n
        rows = [json.loads(line) for line in web("https://index.crates.io/" + path.lower()).splitlines()]
        good = [r["vers"] for r in rows if not r["yanked"] and "-" not in r["vers"]]
        out += item("crate:" + n, n, v, max(good, key=lambda s: [int(x) for x in re.findall(r"\d+", s)], default=""))
    return out


def bob_bin():
    return shutil.which("bob") or shutil.which(str(HOME / ".cargo/bin/bob"))


def neovim():
    if not bob_bin() or "bob" not in os.path.realpath(shutil.which("nvim") or ""):
        return []
    have = run("nvim", "--version").splitlines()[:1]
    dev = re.search(r"v(\S+)-dev-(\d+)\+g([0-9a-f]+)", have[0] if have else "")
    if not dev:
        return item("nvim:stable", "Neovim", number(have[0] if have else ""), number(json.loads(web("https://api.github.com/repos/neovim/neovim/releases/tags/stable"))["body"]))
    there = re.search(r"v(\S+)-dev-(\d+)\+g([0-9a-f]+)", json.loads(web("https://api.github.com/repos/neovim/neovim/releases/tags/nightly"))["body"])
    return item("nvim:nightly", "Neovim nightly", f"{dev[1]}-{dev[2]}", f"{there[1]}-{there[2]}") if there else []


def aeri_ready():
    """What Aeri downloaded for itself and puts in place when it's closed for good, which a player in the tray rarely is."""
    for tar in sorted((DATA / "ytm-rs/updates").glob("*-linux-*.tar.gz"), key=lambda p: p.stat().st_mtime, reverse=True):
        inside = next((DATA / "ytm-rs/updates").glob(f"ytm-rs-{number(tar.name)}/*/ytm-rs"), None)
        if inside and (AERI / "ytm-rs").is_file() and not filecmp.cmp(inside, AERI / "ytm-rs", shallow=False):
            return tar
    return None


def aeri():
    tar = aeri_ready()
    return [dict(id="aeri", name="Aeri", to=number(tar.name), how="", **{"from": ""})] if tar else []


def ollama():
    if not shutil.which("ollama"):
        return []
    return item("ollama", "Ollama", number(run("ollama", "--version")), number(json.loads(web("https://api.github.com/repos/ollama/ollama/releases/latest"))["tag_name"]),
                "curl -fsSL https://ollama.com/install.sh | sh")


def firmware():
    if not shutil.which("fwupdmgr"):
        return []
    out = run("fwupdmgr", "get-updates", "--json")
    found = json.loads(out[out.index("{"):out.rindex("}") + 1]) if "{" in out else {}
    return [dict(id="firmware", name=d.get("Name", "Firmware"), to=d["Releases"][0].get("Version", ""), how="fwupdmgr update", **{"from": d.get("Version", "")})
            for d in found.get("Devices", []) if d.get("Releases")]


SOURCES = [claude, codex, npm, uv, crates, neovim, aeri, ollama, firmware]


def check():
    def ask(source):
        try:
            return source()
        except Exception as e:                  # offline, or one of them changed its ways: the others still count
            print(f"{source.__name__}: {e}", file=sys.stderr)
            return []
    with concurrent.futures.ThreadPoolExecutor(len(SOURCES)) as pool:
        return [i for found in pool.map(ask, SOURCES) for i in found]


# ── installing ──
def put_aeri():
    """Its own installer, out of its own download, once GitHub confirms it's the file it published."""
    tar = aeri_ready()
    if not tar:
        return True
    version = number(tar.name)
    assets = json.loads(web(f"https://api.github.com/repos/grapedjuice/aeri/releases/tags/v{version}"))["assets"]
    if f"sha256:{hashlib.sha256(tar.read_bytes()).hexdigest()}" not in [a.get("digest") for a in assets]:
        print("Aeri's download isn't the one on GitHub: left alone")
        return False
    entry = DATA / "applications/ytm-rs.desktop"
    icon = re.search(r"^Icon=(/.*)$", entry.read_text(), re.M) if entry.is_file() else None       # the one you picked in the app
    with tempfile.TemporaryDirectory() as t:
        with tarfile.open(tar) as f:
            f.extractall(t, filter="data")
        ok = subprocess.run(["sh", str(next(Path(t).glob("*/install.sh")))], stdin=subprocess.DEVNULL).returncode == 0
    if icon and entry.is_file():
        entry.write_text(re.sub(r"^Icon=.*$", lambda m: icon[0], entry.read_text(), flags=re.M))
    return ok


def command(id):
    kind, _, name = id.partition(":")
    return {"claude": ["claude", "update"], "codex": ["codex", "update"], "npm": ["npm", "install", "-g", name + "@latest"],
            "uv": ["uv", "tool", "upgrade", name], "crate": ["nice", "cargo", "install", "--locked", name],
            "nvim": [bob_bin() or "bob", "update", name]}.get(kind)


def install(ids):
    found = [i for i in check() if not i["how"] and (not ids or i["id"] in ids)]
    failed = []
    for i in found:
        print(f"{i['name']} {i['to']}", flush=True)
        try:
            ok = put_aeri() if i["id"] == "aeri" else subprocess.run(command(i["id"]), stdin=subprocess.DEVNULL, timeout=1800).returncode == 0
        except Exception as e:
            print(e)
            ok = False
        if not ok:
            failed.append(i["name"])
    if failed:
        print("Not updated: " + ", ".join(failed), flush=True)
    return 1 if failed else 0


if __name__ == "__main__":
    if sys.argv[1:] == ["check"]:
        print(json.dumps(check()))
    elif sys.argv[1:2] == ["install"]:
        sys.exit(install(sys.argv[2:]))
    else:
        sys.exit(__doc__)

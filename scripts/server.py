#!/usr/bin/env python3
"""server.py — your own server, next to this computer (Settings → Server).

Everything goes over ssh with your key (never a password), ideally on your
Tailscale network. Nothing needs root on either side.

  server.py status                JSON: state, disk, memory, containers, trouble, backup, sync
                                  state: none | ok | away | offline (this computer is) | login (it
                                  refuses your key) | locked (your key wants its passphrase first)
  server.py peers                 computers on your Tailscale network, to pick from
  server.py set <name@address>    use this server (logs in once to check)
  server.py unlock                ask for your key's passphrase, once per login
  server.py forget                stop using it (nothing on the server is touched)
  server.py backup [--auto]       copy your folders there now; --auto: only if it's due
  server.py start                 the same, detached from the caller
  server.py auto on|off           once a day by itself
  server.py restore <snapshot> <folder>   into ~/Restored/<snapshot>/, never over your files
  server.py sync                  one shared folder (~/Shared), and Notes, here and on the server

Backups are browsable copies in ~/lumen-backups/<this computer>/<date>/ on the server; a file
that didn't change is a hard link to the last copy. The folders and what to leave out are
those of Settings → Backup (backup.json). State: ~/.local/state/lumen/server.json
"""
import fcntl
import importlib.util
import json
import os
import re
import shlex
import shutil
import socket
import subprocess
import sys
import time
import urllib.error
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HOME = Path.home()
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "lumen"
CONF, LOCK, LOG = STATE / "server.json", STATE / "server-backup.lock", STATE / "server-backup.log"
KEEP = 14
SNAP = r"20\d\d-\d\d-\d\d_\d{4}"
# Remade by a build or an install, on top of backup.json's own list
REMADE = ["venv", ".venv*", ".next", ".turbo", ".gradle", ".wrangler", ".pytest_cache"]
SSH = ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=4"]

PROBE = r"""
. /etc/os-release 2>/dev/null; echo "os=$PRETTY_NAME"
echo "name=$(hostname)"; echo "home=$HOME"
echo "up=$(cut -d. -f1 /proc/uptime)"
echo "cores=$(nproc)"; echo "load=$(cut -d' ' -f1 /proc/loadavg)"
awk '/^MemTotal/{print "mem=" $2} /^MemAvailable/{print "memfree=" $2}' /proc/meminfo
df -Pk "$HOME" | awk 'NR==2{print "disk=" $2; print "diskfree=" $4}'
[ -f /var/run/reboot-required ] && echo "restart=1"
systemctl --failed --no-legend --plain 2>/dev/null | awk '{print "failed=" $1}'
if command -v docker >/dev/null && ids=$(docker ps -aq 2>/dev/null) && [ -n "$ids" ]; then
  docker inspect -f 'box={{.Name}}|{{.State.Status}}|{{if .State.Health}}{{.State.Health.Status}}{{end}}|{{.HostConfig.RestartPolicy.Name}}' $ids 2>/dev/null
fi
exit 0
"""


def load(path, other):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return other


def save(change):
    """Read again first: a backup and Settings may both be writing."""
    STATE.mkdir(parents=True, exist_ok=True)
    with open(STATE / "server.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        conf = load(CONF, {})
        change(conf)
        new = CONF.with_suffix(".new")
        new.write_text(json.dumps(conf, indent=1))
        new.replace(CONF)


def valid_host(h):
    return re.fullmatch(r"[a-z_][a-z0-9_-]{0,31}@[A-Za-z0-9]([A-Za-z0-9.:-]{0,253})", h or "") is not None


def ssh(host, script, timeout=25):
    return subprocess.run(SSH + [host, "sh -s"], input=script, capture_output=True, text=True, timeout=timeout)


def tailnet():
    try:
        r = subprocess.run(["tailscale", "status", "--json"], capture_output=True, text=True, timeout=6)
        return json.loads(r.stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return {}


def here_offline(host):
    """Is it this computer that has no way out?"""
    addr = host.split("@")[-1]
    if re.match(r"100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.", addr):
        t = tailnet()
        return t.get("BackendState") != "Running" or not (t.get("Self") or {}).get("Online")
    r = subprocess.run(["ip", "route", "show", "default"], capture_output=True, text=True)
    return not r.stdout.strip()


def parse(text):
    d, boxes, failed = {}, [], []
    for line in text.splitlines():
        k, _, v = line.partition("=")
        if k == "box":
            name, state, health, policy = (v.split("|") + [""] * 4)[:4]
            if state == "running" or policy not in ("", "no"):
                boxes.append({"name": name.lstrip("/"), "ok": state == "running" and health != "unhealthy",
                              "state": health if state == "running" and health else state})
        elif k == "failed":
            failed.append(v)
        else:
            d[k] = v

    def n(k):
        try:
            return float(d.get(k, 0))
        except ValueError:
            return 0
    out = {"name": d.get("name", ""), "home": d.get("home", ""), "os": d.get("os", ""), "up": int(n("up")), "cores": int(n("cores")), "load": n("load"),
           "mem": int(n("mem") * 1024), "memFree": int(n("memfree") * 1024),
           "disk": int(n("disk") * 1024), "diskFree": int(n("diskfree") * 1024),
           "restart": d.get("restart") == "1", "boxes": sorted(boxes, key=lambda b: (b["ok"], b["name"])), "failed": failed}
    trouble = [f"{b['name']} is {b['state']}" for b in out["boxes"] if not b["ok"]] + [f"{f} failed" for f in failed]
    if out["disk"] and out["diskFree"] < max(out["disk"] * 0.08, 3e9):
        trouble.append(f"{out['diskFree'] / 1e9:.0f} GB of disk left")
    out["trouble"] = trouble
    return out


def locked(host):
    """Your key has a passphrase, and no agent holds it open yet (after a login)."""
    try:
        g = subprocess.run(["ssh", "-G", host], capture_output=True, text=True, timeout=5).stdout
        opt = [line.split(" ", 1) for line in g.splitlines() if " " in line]
        agent = os.path.expandvars(next((v for k, v in opt if k == "identityagent"), "") or "")
        env = dict(os.environ, **({"SSH_AUTH_SOCK": agent} if agent.startswith("/") else {}))
        if subprocess.run(["ssh-add", "-l"], env=env, capture_output=True, timeout=5).returncode == 0:
            return False
        keys = [Path(v).expanduser() for k, v in opt if k == "identityfile"]
        return any(k.is_file() and subprocess.run(["ssh-keygen", "-y", "-P", "", "-f", str(k)], capture_output=True, timeout=5).returncode
                   for k in keys)
    except (OSError, subprocess.TimeoutExpired):
        return False


def look(host):
    try:
        r = ssh(host, PROBE)
    except subprocess.TimeoutExpired:
        return {"state": "offline" if here_offline(host) else "away"}
    if r.returncode == 0:
        return {"state": "ok", **parse(r.stdout)}
    if re.search(r"Permission denied|Host key verification failed|REMOTE HOST IDENTIFICATION", r.stderr):
        return {"state": "locked" if locked(host) else "login"}
    return {"state": "offline" if here_offline(host) else "away"}


def running():
    try:
        with open(LOCK, "w") as f:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return False
    except BlockingIOError:
        return True
    except OSError:
        return False


# ── Syncthing ───────────────────────────────────────────────────────────────
def syncthing():
    spec = importlib.util.spec_from_file_location("notes_sync", ROOT / "scripts/notes-sync.py")
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def sync_state(conf):
    sid = conf.get("syncId")
    if not sid:
        return {"on": False}
    ns = syncthing()
    api = ns.api()
    if not api:
        return {"on": True, "running": False}
    try:
        con = (api.call("GET", "/rest/system/connections") or {}).get("connections", {}).get(sid, {})
        c = api.call("GET", f"/rest/db/completion?folder={ns.SHARED_ID}&device={sid}") if con.get("connected") else {}
        s = api.call("GET", f"/rest/db/status?folder={ns.SHARED_ID}") or {}
        return {"on": True, "running": True, "connected": bool(con.get("connected")), "done": round(c.get("completion", 0)),
                "files": s.get("globalFiles", 0), "bytes": s.get("globalBytes", 0), "errors": s.get("errors", 0)}
    except (urllib.error.URLError, OSError, ValueError):
        return {"on": True, "running": False}


def cmd_status():
    conf = load(CONF, {})
    host = conf.get("host", "")
    b = dict(conf.get("backup") or {})
    b["running"] = running()
    b["interrupted"] = not b["running"] and b.get("started", 0) > max(b.get("time", 0), b.get("failed", 0))
    base = {"host": host, "backup": b, "auto": conf.get("auto", False), "sync": sync_state(conf)}
    return {**base, **(look(host) if host else {"state": "none"})}


def cmd_peers():
    t = tailnet()
    me = (t.get("Self") or {}).get("UserID")
    return [{"name": p.get("HostName", ""), "address": (p.get("TailscaleIPs") or [""])[0], "online": bool(p.get("Online"))}
            for p in (t.get("Peer") or {}).values() if p.get("UserID") == me and p.get("OS") in ("linux", "freebsd", "macOS")]


def cmd_set(host):
    host = host.strip()
    if not valid_host(host):
        return {"error": "Type it as name@address"}
    r = look(host)
    if r["state"] != "ok":
        return {"error": {"locked": "Your ssh key needs its passphrase first. In a terminal, run: ssh " + host, "login": f"It won't let you in. In a terminal, run: ssh-copy-id {host}",
                          "offline": "This computer isn't connected"}.get(r["state"], "It didn't answer")}
    old = load(CONF, {}).get("host")
    save(lambda c: (c.clear() if old != host else None, c.update(host=host)))
    return {"ok": True}


def cmd_unlock():
    """ssh asks for the passphrase itself (its own window), and gives the key to your agent."""
    host = load(CONF, {}).get("host")
    if not host:
        return {"error": "No server chosen"}
    env = dict(os.environ, SSH_ASKPASS_REQUIRE="force")
    if not env.get("SSH_ASKPASS"):
        env["SSH_ASKPASS"] = next((p for p in map(shutil.which, ("ksshaskpass", "lxqt-openssh-askpass", "ssh-askpass")) if p), "")
    if not env["SSH_ASKPASS"]:
        subprocess.Popen(["kitty", "ssh", "-o", "AddKeysToAgent=yes", host], start_new_session=True)
        return {"ok": True}
    r = subprocess.run(["ssh", "-o", "AddKeysToAgent=yes", "-o", "ConnectTimeout=10", host, "true"], env=env,
                       stdin=subprocess.DEVNULL, capture_output=True, text=True)
    return {"ok": True} if r.returncode == 0 else {"error": "Still locked"}


def cmd_forget():
    CONF.unlink(missing_ok=True)
    return {"ok": True}


def cmd_auto(on):
    save(lambda c: c.update(auto=on == "on"))
    return {"ok": True}


# ── backups ─────────────────────────────────────────────────────────────────
def on_mains():
    for p in Path("/sys/class/power_supply").glob("*/online"):
        try:
            if p.read_text().strip() == "1":
                return True
        except OSError:
            pass
    return not list(Path("/sys/class/power_supply").glob("BAT*"))


def metered():
    r = subprocess.run(["busctl", "get-property", "org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager",
                        "org.freedesktop.NetworkManager", "Metered"], capture_output=True, text=True)
    return r.stdout.split()[-1:] in (["1"], ["3"])       # yes, or probably (a phone's hotspot)


def due(conf, now):
    b = conf.get("backup") or {}
    return bool(conf.get("auto")) and now - b.get("time", 0) > 20 * 3600 and now - b.get("failed", 0) > 3 * 3600


def island(*a):
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run([str(ROOT / "bin/lumen-shell-ipc"), "island", *a], capture_output=True)


def sources():
    c = load(STATE / "backup.json", None)
    if c is None:
        subprocess.run([str(ROOT / "scripts/backup.sh"), "init"], capture_output=True)
        c = load(STATE / "backup.json", {})
    rel = []
    for f in c.get("folders", []):
        p = Path(f)
        if p.is_dir() and HOME in p.parents:
            rel.append(str(p.relative_to(HOME)))
    leave = list(dict.fromkeys(c.get("exclude", []) + REMADE))
    if HOME in STATE.parents:
        rel.append(str(STATE.relative_to(HOME)))
        leave += ["/" + str(STATE.relative_to(HOME)) + "/ai/*.key"]      # keys stay on this computer
    return rel, leave


def rsync_args(host, folder, part, prev, rel, leave):
    a = ["nice", "-n", "10", "rsync", "-aHR", "--delete", "--partial", "--numeric-ids", "--info=progress2", "--no-inc-recursive",
         "-e", shlex.join(SSH)]
    if prev:
        a.append(f"--link-dest=../{prev}")
    return a + [f"--exclude={x}" for x in leave] + [f"{HOME}/./{r}" for r in rel] + [f"{host}:{folder}/{part}/"]


def cmd_backup(auto=False):
    conf = load(CONF, {})
    host, now = conf.get("host"), int(time.time())
    if not host:
        return {"error": "No server chosen"}
    if auto and not (due(conf, now) and on_mains() and not metered()):
        return {"ok": True, "due": False}
    STATE.mkdir(parents=True, exist_ok=True)
    lock = open(LOCK, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return {"error": "A backup is already running"}

    def note(**k):
        save(lambda c: c.setdefault("backup", {}).update(k))

    def fail(why):
        note(failed=int(time.time()), why=why, p=-1)
        if not auto or not conf.get("backup", {}).get("failed", 0) > conf.get("backup", {}).get("time", 0):
            island("progressDone", "server", "Backup to the server failed", "false", why)
        return {"error": why}

    note(started=now, p=-1, why="")
    me = re.sub(r"[^A-Za-z0-9_-]", "-", socket.gethostname().split(".")[0]) or "computer"
    folder, stamp = f"lumen-backups/{me}", time.strftime("%Y-%m-%d_%H%M")
    try:
        r = ssh(host, f"""umask 077; mkdir -p "$HOME/{folder}" && cd "$HOME/{folder}" || exit 1
command -v rsync >/dev/null || {{ echo norsync; exit 0; }}
df -Pk . | awk 'NR==2{{print "free=" $4; print "size=" $2}}'; ls -1 | grep -Ex '{SNAP.replace(chr(92) + "d", "[0-9]")}' | sort | tail -n 1 | sed 's/^/prev=/'""")
    except subprocess.TimeoutExpired:
        return fail("It didn't answer")
    if r.returncode:
        if r.returncode == 255 and "Permission denied" in r.stderr:
            return fail("Your ssh key is locked" if locked(host) else "It doesn't accept this computer's key")
        return fail("It didn't answer" if r.returncode == 255 else "Couldn't make the backup folder there")
    if "norsync" in r.stdout:
        return fail("rsync isn't installed on the server")
    got = dict(l.split("=", 1) for l in r.stdout.splitlines() if "=" in l)
    free, prev = int(got.get("free", 0)) * 1024, got.get("prev", "")
    if prev == stamp:
        return {"error": "There's one from this minute already"}
    rel, leave = sources()
    if not rel:
        return fail("No folders to back up")
    # What has to be sent; the server must keep room for its own work
    args = rsync_args(host, folder, ".part", prev, rel, leave)
    dry = subprocess.run([*args[:3], "rsync", "-n", "--stats", *[x for x in args[4:] if not x.startswith("--info")]], capture_output=True, text=True)
    m = re.search(r"Total transferred file size: ([\d,.]+)", dry.stdout)
    need = int(re.sub(r"\D", "", m[1])) if m else 0
    if free - need < max(1e9, int(got.get("size", 0)) * 1024 * 0.05):
        return fail(f"Not enough room there: needs {need / 1e9:.1f} GB, {free / 1e9:.0f} GB free")
    if not auto:
        island("progress", "server", "backup", "Backing up to the server", "0", "")
    last, buf = -1, ""
    with open(LOG, "w") as log:
        p = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=log, text=True)
        while chunk := p.stdout.read(200):
            buf = (buf + chunk)[-400:]
            hits = re.findall(r"(\d+)%", buf)
            if hits and int(hits[-1]) != last:
                last = int(hits[-1])
                note(p=last)
                if not auto:
                    island("progress", "server", "backup", "Backing up to the server", str(last), "")
        rc = p.wait()
    if rc not in (0, 24):            # 24: a file went away while copying, normal on a computer in use
        return fail("The connection dropped. The next one carries on from there" if rc in (12, 30, 255)
                    else "Some files couldn't be copied. See ~/.local/state/lumen/server-backup.log")
    # The new copy takes its name only once it's whole; then the oldest go
    r = ssh(host, f"""cd "$HOME/{folder}" && mv .part {stamp} && ln -sfn {stamp} latest || exit 1
ls -1 | grep -Ex '{SNAP.replace(chr(92) + "d", "[0-9]")}' | sort | head -n -{KEEP} | while read -r old; do rm -rf -- "./$old"; done
ls -1 | grep -Exc '{SNAP.replace(chr(92) + "d", "[0-9]")}'""", timeout=900)
    if r.returncode:
        return fail("Couldn't finish the copy on the server")
    note(time=int(time.time()), snapshot=stamp, sent=need, copies=int(r.stdout.strip() or 0), took=int(time.time()) - now, why="", p=100, folder=folder)
    if not auto:
        island("progressDone", "server", "Backed up to the server", "true", "")
    return {"ok": True, "snapshot": stamp}


def cmd_start():
    if running():
        return {"error": "A backup is already running"}
    subprocess.Popen([sys.executable, __file__, "backup"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)
    return {"ok": True}


def cmd_restore(snap, rel):
    conf = load(CONF, {})
    folder = (conf.get("backup") or {}).get("folder", "")
    rel = rel.replace(str(HOME) + "/", "", 1).strip("/")
    if not re.fullmatch(SNAP, snap) or not rel or ".." in rel.split("/") or not folder:
        return {"error": "Not a backup"}
    to = HOME / "Restored" / snap
    to.mkdir(parents=True, exist_ok=True)
    r = subprocess.run(["rsync", "-aHR", "--ignore-existing", "-e", shlex.join(SSH), f"{conf['host']}:{folder}/{snap}/./{rel}", f"{to}/"],
                       capture_output=True, text=True)
    return {"ok": True, "path": str(to / rel)} if r.returncode == 0 else {"error": "That isn't in this backup"}


# ── the shared folder ───────────────────────────────────────────────────────
BOX = "lumen-syncthing"


def cmd_sync():
    """Syncthing on the server as a container of yours (no root), listening on its
    Tailscale address only; no relays, no public discovery. Its control page has no password, so
    it's a socket in a folder only you can open: other people may have a login there."""
    conf = load(CONF, {})
    host = conf.get("host")
    if not host:
        return {"error": "No server chosen"}
    ns = syncthing()
    addr = host.split("@")[1]
    net = tailnet()
    if not re.match(r"100\.", addr) or not (net.get("Self") or {}).get("TailscaleIPs"):
        return {"error": "Both need to be on Tailscale for this"}
    if not shutil.which("syncthing"):
        return {"error": "Syncthing isn't installed here (sudo dnf install syncthing)"}
    ns.systemctl("enable", "--now", "syncthing.service")
    here = ns.api(wait=30)
    if not here:
        return {"error": "Syncthing didn't start here"}
    try:
        r = ssh(host, f"""command -v docker >/dev/null && docker info >/dev/null 2>&1 || {{ echo nodocker; exit 0; }}
D="$HOME/.local/share/{BOX}"; mkdir -p "$HOME/Shared" "$HOME/Notes" "$D" && chmod 700 "$D" "$HOME/Shared" "$HOME/Notes" || exit 1
docker inspect {BOX} >/dev/null 2>&1 || docker run -d --name {BOX} --restart unless-stopped --network host --no-healthcheck \
  -e PUID="$(id -u)" -e PGID="$(id -g)" -e STGUIADDRESS=unix:///var/syncthing/gui.sock \
  -v "$D":/var/syncthing -v "$HOME/Shared":/data/Shared -v "$HOME/Notes":/data/Notes syncthing/syncthing:2 >/dev/null || exit 1
docker start {BOX} >/dev/null; echo "dir=$D"
for i in $(seq 40); do [ -s "$D/config/config.xml" ] && break; sleep 1; done
sed -n 's:.*<apikey>\\(.*\\)</apikey>.*:key=\\1:p' "$D/config/config.xml" """, timeout=300)
    except subprocess.TimeoutExpired:
        return {"error": "The server took too long"}
    if "nodocker" in r.stdout:
        return {"error": "Docker isn't available to you on the server"}
    key = re.search(r"^key=(\S+)", r.stdout, re.M)
    where = re.search(r"^dir=(/\S+)", r.stdout, re.M)
    if r.returncode or not key or not where:
        return {"error": "Syncthing didn't start on the server"}
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    tunnel = subprocess.Popen(SSH + ["-o", "ExitOnForwardFailure=yes", "-N", "-L", f"127.0.0.1:{port}:{where[1]}/gui.sock", host])
    try:
        there = ns.Api(key[1], f"http://127.0.0.1:{port}")
        for i in range(40):
            try:
                sid = there.call("GET", "/rest/system/status")["myID"]
                break
            except (urllib.error.URLError, OSError, ValueError):
                time.sleep(1)
        else:
            return {"error": "Syncthing on the server didn't answer"}
        my = here.call("GET", "/rest/system/status")["myID"]
        there.call("PATCH", "/rest/config/options", {
            "listenAddresses": [f"tcp4://{addr}:22000"], "globalAnnounceEnabled": False, "localAnnounceEnabled": False,
            "relaysEnabled": False, "natEnabled": False, "urAccepted": -1, "crashReportingEnabled": False})
        ns.know(here, sid, "Server", [f"tcp4://{addr}:22000"])
        ns.know(there, my, socket.gethostname(), ["dynamic"])      # this computer moves about: it calls the server
        # Phones you already sync with here, at their Tailscale address
        phones = [d for d in here.call("GET", "/rest/config/devices") or [] if d["deviceID"] not in (my, sid)]
        reach = [p["TailscaleIPs"][0] for p in (net.get("Peer") or {}).values()
                 if p.get("OS") in ("android", "iOS") and p.get("TailscaleIPs")]
        for d in phones:
            ns.know(there, d["deviceID"], d.get("name") or "Phone", [f"tcp4://{a}:22000" for a in reach] + ["dynamic"])
        others = [d["deviceID"] for d in phones]
        ns.share(here, ns.SHARED_ID, "Shared", str(HOME / "Shared"), [sid] + others)
        ns.share(there, ns.SHARED_ID, "Shared", "/data/Shared", [my] + others)
        notes = next((f for f in here.call("GET", "/rest/config/folders") or [] if f["id"] == ns.FOLDER_ID), None)
        if notes:
            ns.share(here, ns.FOLDER_ID, "Notes", notes["path"], [sid])
            ns.share(there, ns.FOLDER_ID, "Notes", "/data/Notes", [my] + others)
        save(lambda c: c.update(syncId=sid))
        return {"ok": True}
    except (urllib.error.URLError, OSError, ValueError, KeyError) as e:
        return {"error": f"Setting it up stopped halfway: {e}"}
    finally:
        tunnel.terminate()


def main(argv):
    verb, *a = argv or [""]
    todo = {"status": (cmd_status, 0), "peers": (cmd_peers, 0), "set": (cmd_set, 1), "forget": (cmd_forget, 0), "unlock": (cmd_unlock, 0), "auto": (cmd_auto, 1),
            "start": (cmd_start, 0), "restore": (cmd_restore, 2), "sync": (cmd_sync, 0)}
    if verb == "backup":
        return cmd_backup("--auto" in a)
    if verb not in todo or len(a) != todo[verb][1]:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    return todo[verb][0](*a)


if __name__ == "__main__":
    print(json.dumps(main(sys.argv[1:]), ensure_ascii=False))

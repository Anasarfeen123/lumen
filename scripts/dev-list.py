#!/usr/bin/python3
"""Your dev servers and containers, as JSON.

For search: `ports` (your programs that are listening) or `containers` (podman, else docker).
For Tools → Dev:
  overview                 {servers: [{pid, born, name, dir, ports, mb, since, unit}], groups: [{name, tool, running, total, ports, mb}]}
  stop PID BORN [force]    a server and what it started (a user service through systemd)
  group stop|start TOOL NAME    a compose project, or a container of its own
"""
import json
import os
import pwd
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path


def run(*argv):
    try:
        return subprocess.run(argv, capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def ports(text, cwd=lambda pid: os.readlink(f"/proc/{pid}/cwd")):
    """`ss -Hltnp` lines → one entry per port and program. Lines without a program aren't yours."""
    out = {}
    for line in text.splitlines():
        f = line.split(None, 5)
        m = re.search(r'\(\("([^"]+)",pid=(\d+)', line)
        if len(f) < 5 or not m:
            continue
        host, _, port = f[3].rpartition(":")
        if not port.isdigit():
            continue
        name, pid = m[1].split(" (")[0], int(m[2])      # "next-server (v1" is cut short by the kernel
        try:
            where = cwd(pid)
        except OSError:
            where = ""
        host = host.strip("[]").split("%")[0]
        e = out.setdefault((int(port), pid), {"port": int(port), "pid": pid, "name": name, "dir": where, "open": False})
        e["open"] = e["open"] or not (host.startswith("127.") or host == "::1")
    return [out[k] for k in sorted(out)]


def containers(text, tool):
    """`ps -a --format json`: podman prints one list, docker one object a line."""
    text = text.strip()
    if not text:
        return []
    rows = json.loads(text) if text.startswith("[") else [json.loads(x) for x in text.splitlines()]
    out = []
    for r in rows:
        if r.get("IsInfra"):
            continue
        names = r.get("Names") or []
        name = names.split(",")[0] if isinstance(names, str) else (names[0] if names else "")
        ident = r.get("Id") or r.get("ID") or ""
        out.append({"id": ident[:12], "name": name or ident[:12], "image": re.sub(r"^docker\.io/(library/)?", "", r.get("Image", "")),
                    "running": r.get("State") == "running", "status": r.get("Status", ""), "tool": tool})
    return sorted(out, key=lambda c: (not c["running"], c["name"]))


# ── Tools → Dev ──
RUNTIME = re.compile(r"(node|bun|deno|python|ruby|php|java|dotnet|beam)[\d.\-]*(\.smp)?$")
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "lumen/dev-stopped.json"


def processes(proc=Path("/proc"), uid=None):
    """{pid: {ppid, born, exe, args, mb}} of your own programs"""
    uid, out = os.getuid() if uid is None else uid, {}
    for p in proc.iterdir():
        if not p.name.isdigit():
            continue
        try:
            if p.stat().st_uid != uid:
                continue
            stat = (p / "stat").read_text().rsplit(")", 1)[1].split()
            kb = sum(int(n) for n in re.findall(r"^(?:RssAnon|VmSwap):\s+(\d+)", (p / "status").read_text(), re.M))
            out[int(p.name)] = dict(ppid=int(stat[1]), born=int(stat[19]), exe=os.readlink(p / "exe").removesuffix(" (deleted)"),
                                    args=(p / "cmdline").read_bytes().decode(errors="replace").split("\0"), mb=kb / 1024)
        except (OSError, IndexError):
            continue
    return out


def is_server(pid, ps, where):
    p = ps.get(pid)
    if not p or "/lumen/" in " ".join(p["args"]) + "/":
        return False
    # or a program built in the folder it runs in (Go, Rust), not an app started from your home folder
    inside = where.startswith(pwd.getpwuid(os.getuid()).pw_dir + "/")
    return bool(RUNTIME.match(os.path.basename(p["exe"]))) or inside and p["exe"].startswith(where + "/")


def top(pid, ps):
    """The command that was typed: npm → sh -c → node → the server"""
    while True:
        up = ps.get(ps[pid]["ppid"])
        if not up:
            return pid
        exe = os.path.basename(up["exe"])
        if not (RUNTIME.match(exe) or exe in ("sh", "bash", "dash", "zsh") and "-c" in up["args"][1:2]):
            return pid
        pid = ps[pid]["ppid"]


def tree(pid, ps):
    out, more = [], [pid]
    while more:
        one = more.pop()
        out.append(one)
        more += [k for k, v in ps.items() if v["ppid"] == one]
    return out


def unit(pid):
    """The user service it runs as, if any: killed, systemd would only start it again"""
    try:
        last = Path(f"/proc/{pid}/cgroup").read_text().strip().rsplit("/", 1)[-1]
    except OSError:
        return ""
    return last if last.endswith(".service") and not last.startswith(("app-", "dbus-", "user@")) else ""


def title(where):
    if "/.claude/jobs/" in where + "/":
        return "Left by a Claude session"
    p = Path(where or "/")
    for d in (p, *p.parents):
        if d == Path.home() or d == Path("/"):
            break
        if (d / "package.json").is_file() or (d / ".git").exists() or (d / "pyproject.toml").is_file():
            return d.name
    return p.name or "Server"


def servers(listening, ps, unit=unit):
    tick, up = os.sysconf("SC_CLK_TCK"), time.clock_gettime(time.CLOCK_BOOTTIME)
    out = {}
    for e in listening:
        if not is_server(e["pid"], ps, e["dir"]):
            continue
        root = top(e["pid"], ps)
        s = out.setdefault(root, dict(pid=root, born=ps[root]["born"], name=title(e["dir"]), dir=e["dir"], ports=[], open=False,
                                      mb=round(sum(ps[p]["mb"] for p in tree(root, ps))), since=int(time.time() - up + ps[root]["born"] / tick), unit=unit(root)))
        if e["port"] not in s["ports"]:
            s["ports"].append(e["port"])
        s["open"] = s["open"] or e["open"]
    return sorted(out.values(), key=lambda s: -s["mb"])


def held(tool, ident):
    """What a container holds, as `docker stats` counts it"""
    me = os.getuid()
    for d in (f"system.slice/docker-{ident}.scope", f"user.slice/user-{me}.slice/user@{me}.service/user.slice/libpod-{ident}.scope",
              f"user.slice/user-{me}.slice/user@{me}.service/user.slice/docker-{ident}.scope"):
        c = Path("/sys/fs/cgroup") / d
        try:
            idle = re.search(r"^inactive_file (\d+)", (c / "memory.stat").read_text(), re.M)
            return max(0, int((c / "memory.current").read_text()) - int(idle[1] if idle else 0)) / 1048576
        except OSError:
            continue
    return 0


def groups(text, tool, held=held):
    """`ps -a --no-trunc --format json`, one entry a compose project"""
    text = text.strip()
    if not text:
        return []
    out = {}
    for r in json.loads(text) if text.startswith("[") else [json.loads(x) for x in text.splitlines()]:
        if r.get("IsInfra"):
            continue
        labels = r.get("Labels") or {}
        if isinstance(labels, str):
            labels = dict(x.split("=", 1) for x in labels.split(",") if "=" in x)
        names = r.get("Names") or ""
        name = names.split(",")[0] if isinstance(names, str) else names[0]
        ident, runs = r.get("Id") or r.get("ID") or "", r.get("State") == "running"
        project = labels.get("com.docker.compose.project") or ""
        g = out.setdefault(project or name, dict(name=project or name, tool=tool, project=bool(project), running=0, total=0, ports=[], mb=0, ids=[], up=[]))
        g["total"] += 1
        g["ids"].append(ident)
        ports = r.get("Ports") or ""
        found = re.findall(r":(\d+)->", ports) if isinstance(ports, str) else [str(p.get("host_port", "")) for p in ports]
        if runs:
            g["ports"] = sorted(set(g["ports"]) | {int(p) for p in found if p})
            g["running"] += 1
            g["up"].append(ident)
            g["mb"] += held(tool, ident)
    for g in out.values():
        g["mb"] = round(g["mb"])
    return sorted(out.values(), key=lambda g: (not g["running"], -g["mb"], g["name"]))


def all_groups():
    out = []
    for tool in ("docker", "podman"):
        if shutil.which(tool):
            try:
                out += groups(run(tool, "ps", "-a", "--no-trunc", "--format", "json" if tool == "podman" else "{{json .}}"), tool)
            except ValueError:
                pass
    return out


def stop(pid, born, force=False):
    ps = processes()
    if pid not in ps or ps[pid]["born"] != born:
        return {"ok": True}                      # gone already; the number may be someone else's by now
    service = unit(pid)
    if service:
        r = subprocess.run(["systemctl", "--user", "stop", service], capture_output=True, text=True)
        return {"ok": True} if r.returncode == 0 else {"error": r.stderr.strip() or "It didn't stop"}
    mine = {p: ps[p]["born"] for p in tree(pid, ps)}
    for p in mine:
        try:
            os.kill(p, signal.SIGKILL if force else signal.SIGTERM)
        except OSError:
            pass
    for _ in range(25):
        time.sleep(0.2)
        now = processes()
        if not any(p in now and now[p]["born"] == b for p, b in mine.items()):
            return {"ok": True}
    return {"stuck": True}


def switch(what, tool, name):
    g = next((g for g in all_groups() if g["tool"] == tool and g["name"] == name), None)
    if not g:
        return {"error": f"{name} isn't there any more"}
    try:
        kept = json.loads(STATE.read_text())
    except (OSError, ValueError):
        kept = {}
    key = f"{tool}/{name}"
    if what == "stop":
        ids = kept[key] = g["up"]
        STATE.parent.mkdir(parents=True, exist_ok=True)
        STATE.write_text(json.dumps(kept))
    else:                                        # the ones that ran when you stopped it, not every one-off job in it
        ids = [i for i in kept.get(key, []) if i in g["ids"]] or g["ids"]
    if ids:
        r = subprocess.run([tool, what, *ids], capture_output=True, text=True)
        if r.returncode:
            return {"error": (r.stderr.strip().splitlines() or ["It didn't work"])[-1]}
    return {"ok": True}


def main():
    if sys.argv[1:] == ["ports"]:
        print(json.dumps(ports(run("ss", "-Hltnp"))))
    elif sys.argv[1:] == ["containers"]:
        tool = next((t for t in ("podman", "docker") if shutil.which(t)), "")
        fmt = "json" if tool == "podman" else "{{json .}}"
        print(json.dumps(containers(run(tool, "ps", "-a", "--format", fmt), tool) if tool else []))
    elif sys.argv[1:] == ["overview"]:
        print(json.dumps({"servers": servers(ports(run("ss", "-Hltnp")), processes()),
                          "groups": [{k: v for k, v in g.items() if k not in ("ids", "up")} for g in all_groups()]}))
    elif sys.argv[1:2] == ["stop"] and len(sys.argv) in (4, 5):
        print(json.dumps(stop(int(sys.argv[2]), int(sys.argv[3]), sys.argv[4:] == ["force"])))
    elif sys.argv[1:2] == ["group"] and len(sys.argv) == 5 and sys.argv[2] in ("stop", "start") and sys.argv[3] in ("docker", "podman"):
        print(json.dumps(switch(*sys.argv[2:])))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()

#!/usr/bin/python3
"""For search: `ports` (your programs that are listening) or `containers` (podman, else docker), as JSON."""
import json
import os
import re
import shutil
import subprocess
import sys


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


def main():
    if sys.argv[1:] == ["ports"]:
        print(json.dumps(ports(run("ss", "-Hltnp"))))
    elif sys.argv[1:] == ["containers"]:
        tool = next((t for t in ("podman", "docker") if shutil.which(t)), "")
        fmt = "json" if tool == "podman" else "{{json .}}"
        print(json.dumps(containers(run(tool, "ps", "-a", "--format", fmt), tool) if tool else []))
    else:
        sys.exit("usage: dev-list.py ports|containers")


if __name__ == "__main__":
    main()

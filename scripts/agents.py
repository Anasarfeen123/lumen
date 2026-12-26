#!/usr/bin/python3
"""The Claude Code and Codex sessions open in your terminals, as JSON, for the top bar.

  agents.py            [{key, kind, state, name, dir, since, pids, kitty, tab}]

state is working, waiting (it asked you something) or idle (your turn). Read from what the two
programs already keep on this computer: Claude's ~/.claude/sessions/<pid>.json, and for Codex the
last turn event in the session file it has open. Only names, folders and states are read out,
nothing from a conversation, and nothing is written.
"""
import json
import os
import re
from pathlib import Path

HOME = Path.home()
CLAUDE = Path(os.environ.get("CLAUDE_CONFIG_DIR") or HOME / ".claude") / "sessions"
CODEX = Path(os.environ.get("CODEX_HOME") or HOME / ".codex")
STATES = {"busy": "working", "shell": "working", "waiting": "waiting"}      # shell: a command of its own is still running
TAIL = 512 * 1024


def stat(pid):
    """(parent pid, start time) of a process."""
    f = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    return int(f[1]), f[19]


def variables(pid):
    try:
        raw = Path(f"/proc/{pid}/environ").read_bytes()
    except OSError:
        return {}
    return dict(x.split("=", 1) for x in raw.decode(errors="replace").split("\0") if x.startswith("KITTY_") and "=" in x)


def where(pid):
    """The processes above it (one of them owns the window), and its kitty window."""
    pids, kitty, tab = [], 0, 0
    while pid > 1 and len(pids) < 24:
        pids.append(pid)
        if not tab:
            v = variables(pid)
            if v.get("KITTY_WINDOW_ID", "").isdigit() and v.get("KITTY_PID", "").isdigit():
                kitty, tab = int(v["KITTY_PID"]), int(v["KITTY_WINDOW_ID"])
        try:
            pid = stat(pid)[0]
        except (OSError, IndexError, ValueError):
            break
    return {"pids": pids, "kitty": kitty, "tab": tab}


def claude():
    for f in sorted(CLAUDE.glob("*.json")):
        try:
            d = json.loads(f.read_text())
            pid = int(d["pid"])
            if d.get("kind", "interactive") != "interactive" or str(d.get("procStart") or stat(pid)[1]) != stat(pid)[1]:
                continue
        except (OSError, ValueError, KeyError, IndexError):
            continue
        folder = d.get("cwd") or ""
        yield {"key": f"claude:{pid}", "kind": "claude", "state": STATES.get(d.get("status"), "idle"),
               "name": d.get("name") or os.path.basename(folder), "dir": folder, "since": d.get("statusUpdatedAt") or 0, **where(pid)}


def turn(text):
    """working or idle, from the end of a Codex session file."""
    last = None
    for m in re.finditer(r'"type":"event_msg","payload":\{"type":"(task_started|task_complete|turn_aborted)"', text):
        last = m[1]
    return "idle" if last in ("task_complete", "turn_aborted") else "working" if last or len(text) >= TAIL // 2 else "idle"


def codex():
    titles = None
    for p in Path("/proc").iterdir():
        if not p.name.isdigit():
            continue
        try:
            if (p / "comm").read_text().strip() != "codex" or not os.readlink(p / "fd/0").startswith("/dev/pts/"):
                continue
            pid, folder = int(p.name), os.readlink(p / "cwd")
            files = [x for x in (os.readlink(fd) for fd in (p / "fd").iterdir()) if x.endswith(".jsonl") and "/rollout-" in x]
        except OSError:
            continue
        state, name, since = "idle", "", 0
        if files:
            newest = max(files, key=lambda x: os.stat(x).st_mtime if os.path.exists(x) else 0)
            try:
                with open(newest, "rb") as f:
                    f.seek(max(0, os.fstat(f.fileno()).st_size - TAIL))
                    state = turn(f.read().decode(errors="replace"))
                since = int(os.stat(newest).st_mtime * 1000)
            except OSError:
                pass
            if titles is None:
                titles = {}
                try:
                    for line in open(CODEX / "session_index.jsonl", encoding="utf-8"):
                        d = json.loads(line)
                        titles[d.get("id")] = d.get("thread_name")
                except (OSError, ValueError):
                    pass
            name = titles.get(newest[-42:-6]) or ""        # …-<session id>.jsonl
        yield {"key": f"codex:{pid}", "kind": "codex", "state": state, "name": name or os.path.basename(folder), "dir": folder, "since": since, **where(pid)}


if __name__ == "__main__":
    print(json.dumps([*claude(), *codex()], ensure_ascii=False))

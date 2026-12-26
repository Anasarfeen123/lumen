pragma Singleton
// The Claude Code and Codex sessions open in your terminals (scripts/agents.py): which are working,
// and which want you. One wants you when it asks something, or when it finished while you were
// looking elsewhere; going to its window settles that. For the bar's chip and for search ("agents").
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.components
import qs.theme

Singleton {
    id: root
    property var list: []               // [{ key, kind, state, name, dir, since, pids, kitty, tab }]
    property var unseen: ({})           // key → true: finished, and you haven't been there since
    property var before: ({})           // key → state at the last look
    readonly property var working: list.filter(a => a.state === "working")
    readonly property var wanting: list.filter(a => wants(a))
    readonly property int activePid: windowPid(Hyprland.activeToplevel)

    function windowPid(t) { return t?.lastIpcObject?.pid ?? 0; }
    function looking(a) { return activePid > 0 && a.pids.includes(activePid); }
    function wants(a) { return (a.state === "waiting" && !looking(a)) || unseen[a.key] === true; }
    function label(a) { return wants(a) ? (a.state === "waiting" ? "Asking you" : "Finished") : a.state === "working" ? "Working" : "Your turn"; }
    function kindName(a) { return a.kind === "codex" ? "Codex" : "Claude"; }

    function take(text) {
        let next = [];
        try { next = JSON.parse(text); } catch (e) { return; }
        const seen = {}, states = {};
        for (const a of next) {
            states[a.key] = a.state;
            if (a.state !== "idle" || looking(a)) continue;
            if (unseen[a.key] || (before[a.key] && before[a.key] !== "idle")) seen[a.key] = true;
        }
        before = states; unseen = seen;
        if (JSON.stringify(next) !== JSON.stringify(list)) list = next;
    }
    onActivePidChanged: {
        const left = {};
        for (const a of list) if (unseen[a.key] && !looking(a)) left[a.key] = true;
        if (Object.keys(left).length !== Object.keys(unseen).length) unseen = left;
    }

    // Its window, and in kitty its tab and split too
    function go(a) {
        const t = Hyprland.toplevels.values.find(t => a.pids.includes(windowPid(t)));
        if (t) Hypr.focusWindow("0x" + t.address);
        if (a.kitty && a.tab)
            Quickshell.execDetached(["kitten", "@", "--to", "unix:" + Quickshell.env("XDG_RUNTIME_DIR") + "/lumen-kitty-" + a.kitty, "focus-window", "--match", "id:" + a.tab]);
    }

    function refresh() { if (!lister.running) lister.running = true; }
    Process {
        id: lister
        running: true
        command: [Theme.lumenRoot + "/scripts/agents.py"]
        stdout: StdioCollector { onStreamFinished: root.take(text) }
    }
    // Both write a file when something changes; Codex only when a session starts, so it's asked
    // while one is open. A program that was killed says nothing: a slow look finds that.
    SupervisedProcess {
        wanted: true
        command: ["sh", "-c", 'set --; for d in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/sessions" "${CODEX_HOME:-$HOME/.codex}/sessions"; do [ -d "$d" ] && set -- "$@" "$d"; done; [ $# -gt 0 ] || exec sleep infinity; exec inotifywait -m -q -r -e create,close_write,moved_to,delete --format x "$@"']
        stdout: SplitParser { onRead: soon.restart() }
    }
    Timer { id: soon; interval: 200; onTriggered: root.refresh() }
    Timer {
        interval: root.list.some(a => a.kind === "codex") ? 3000 : 30000
        repeat: true; running: root.list.length > 0; onTriggered: root.refresh()
    }

    GlobalShortcut { appid: "lumen"; name: "nextAgent"; description: "Go to the agent that wants you"; onPressed: root.next() }
    IpcHandler {
        target: "agents"
        function state(): string { return JSON.stringify(root.list.map(a => ({ kind: a.kind, state: a.state, wants: root.wants(a), name: a.name }))); }
        function next(): void { root.next(); }
    }
    // The one that has wanted you longest, else the next one along
    function next() {
        const first = [...wanting].sort((a, b) => a.since - b.since)[0] ?? list[(list.findIndex(a => looking(a)) + 1) % Math.max(1, list.length)];
        if (first) go(first);
    }
}

pragma Singleton

// Your own server (scripts/server.py, over ssh): is it up, is there room, is
// what it runs healthy, and your backups to it. Settings → Server chooses it.
//   main shell   looks every 5 minutes and says something only when there's
//                trouble twice in a row (an update restarts things; that's not
//                news), and once when it's over. Starts the daily backup.
//   Settings     looks more often while its page is open
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property string script: Theme.lumenRoot + "/scripts/server.py"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lumen"

    // What server.py keeps (host, auto, backup progress), as it changes
    property var kept: ({})
    readonly property string host: kept.host ?? ""
    readonly property bool chosen: host !== ""
    readonly property var backup: kept.backup ?? ({})
    FileView {
        path: root.stateDir + "/server.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.kept = JSON.parse(text()); } catch (e) {} }
        onLoadFailed: root.kept = {}
    }

    // What it says when asked: { state: ok | away | login | locked | offline | none, … }
    property var now: ({ state: "" })
    readonly property bool up: now.state === "ok"
    readonly property string name: now.name || host.split("@").pop()
    property real seen: 0
    property bool watching: false
    function refresh() { if (chosen && !probe.running) probe.running = true; }
    onHostChanged: { now = { state: "" }; troubled = 0; told = ""; Qt.callLater(refresh); }
    Process {
        id: probe
        command: [root.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                let r; try { r = JSON.parse(text); } catch (e) { return; }
                // Out of reach: keep what was last known about it
                root.now = r.state === "ok" ? r : Object.assign({}, root.now, { state: r.state, trouble: [], backup: r.backup, sync: r.sync });
                if (r.state === "ok") root.seen = Date.now();
                root.judge(r);
            }
        }
    }
    Timer {
        interval: root.watching ? 20000 : root.troubled === 1 ? 60000 : 300000
        running: root.chosen && (root.watching || Persist.automates)
        repeat: true
        onTriggered: root.refresh()
    }

    // ── trouble ──
    property int troubled: 0
    property string told: ""
    property bool asked: false
    function judge(r) {
        if (!Persist.automates || r.state === "offline" || r.state === "login") return;
        if (r.state === "locked") {
            // After a login. Only worth asking if something waits for it
            if (asked || !(kept.auto ?? false)) return;
            asked = true;
            Island.device("server-key", { icon: "key", badge: "", title: "Unlock your server key", detail: "For today's backup",
                                          actions: [{ icon: "lock_open", label: "Unlock", cmd: [script, "unlock"] }] });
            return;
        }
        const what = r.state === "away" ? "It isn't answering" : (r.trouble ?? []).join(" · ");
        if (what === "") {
            if (told !== "") Island.system("dns", name + " is fine again", "");
            troubled = 0; told = "";
            return;
        }
        troubled++;
        if (troubled < 2 || what === told) return;
        told = what;
        Island.system("dns", name + (r.state === "away" ? " is out of reach" : " needs a look"), what, "warning");
    }

    // ── the daily backup (server.py decides if it's due: on the charger, not on a hotspot) ──
    Timer {
        interval: 1200000; repeat: true
        running: Persist.automates && root.chosen && (root.kept.auto ?? false)
        onTriggered: if (root.up && !daily.running) daily.running = true
    }
    // (detached from the shell's own life: a reload mustn't cut a copy off)
    Process { id: daily; command: ["setsid", "-f", root.script, "backup", "--auto"] }

    // ── doing things ──
    property bool busy: false
    property string error: ""
    function run(args, then) {
        if (busy) return;
        busy = true; error = "";
        act.then = then ?? null;
        act.command = [script].concat(args);
        act.running = true;
    }
    Process {
        id: act
        property var then: null
        stdout: StdioCollector {
            onStreamFinished: {
                let r = {}; try { r = JSON.parse(text); } catch (e) { r = { error: "Didn't work" }; }
                root.busy = false;
                root.error = r.error ?? "";
                if (!r.error && act.then) act.then(r);
                root.refresh();
            }
        }
        onExited: root.busy = false
    }
    function choose(h) { run(["set", h]); }
    function unlock() { run(["unlock"]); }
    function forget() { run(["forget"]); }
    function backUp() { run(["start"]); }
    function setAuto(on) { run(["auto", on ? "on" : "off"]); }
    function share() { run(["sync"]); }

    function terminal() { if (chosen) Quickshell.execDetached(["kitty", Theme.lumenRoot + "/scripts/term-run.sh", "ssh", "--", host]); }
    function files(path) {
        const at = path ? (now.home ?? "") + "/" + path : now.home ?? "";
        if (chosen) Quickshell.execDetached(["dolphin", "--new-window", "sftp://" + host + encodeURI(at || "/")]);
    }
    function openShared() { Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/Shared"]); }

    IpcHandler {
        target: "server"
        function state(): string { return JSON.stringify({ host: root.host !== "", now: root.now.state, trouble: root.now.trouble ?? [], told: root.told, backup: root.backup }); }
    }
}

pragma Singleton
// Update centre. The shell owns it (so closing Settings never interrupts an
// upgrade); Settings → Updates is a view of runtime state + IPC buttons.
//   check     scripts/updates.sh check (as you) — every 6 h in a real session
//   install   system packages via pkexec scripts/update-admin.sh (your
//             password, every time), then Flatpak apps, then the rest
//   the rest  scripts/updates-more.py: Claude Code, Codex, npm, uv, crates.io, Neovim, Aeri
//             (and what needs you: Ollama, firmware)
//   by itself "Update apps by themselves" (Persist.updatesAuto): apps and the rest, once a day,
//             plugged in and not in a game; system packages always wait for your password
// State for viewers: $XDG_RUNTIME_DIR/lumen-updates.json, and while it installs the small
// lumen-updates-now.json (how far, the last lines): the list of packages is too big to write each time
//
// Lumen itself (scripts/lumen-self-update.sh): checked once a day here, in the
// main shell, if "Check for Lumen updates daily" is on; the island says so
// once per new version. Settings → Updates runs check / apply itself and
// watches $XDG_RUNTIME_DIR/lumen-self-update.json.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    property var dnf: []
    property var flatpak: []
    property var more: []                  // { id, name, from, to, how }
    readonly property var mine: more.filter(m => !m.how)        // what Lumen can update
    property var unread: []                // package sources that couldn't be read
    property bool reboot: false
    property bool checking: false
    property bool installing: false
    property string phase: ""              // "", "system", "apps", "more", "done", "failed"
    property var lines: []
    // How far the system update is: dnf counts its downloads first, then its steps
    property int step: 0
    property int steps: 0
    property string stage: ""              // "", "download", "install"
    property string what: ""               // the package it is at
    readonly property real progress: steps > 0 ? step / steps : 0
    function follow(l) {
        const m = l.match(/^\s*\[\s*(\d+)\/(\d+)\]\s+(.*?)\s+\d+%/);
        if (!m) return;
        const own = m[3].match(/^(Upgrading|Installing|Reinstalling|Downgrading|Removing|Verify|Prepare)\b\s*(.*)$/);
        step = +m[1]; steps = +m[2];
        stage = own ? "install" : "download";
        what = (own ? own[2] : m[3]).replace(/-\d+:.*$/, "").replace(/-\d[^-]*(-[^-]*)?$/, "");
    }
    property real checkedAt: 0
    property string error: ""
    // Hyprland and Quickshell wait unless you say so (Settings → Updates): a new one can break the desktop
    readonly property bool holds: Persist.data.updatesHold ?? true
    readonly property var held: holds ? dnf.filter(p => /^(hypr|aquamarine|quickshell|xdg-desktop-portal-hyprland)/.test(p.name)) : []
    readonly property int count: dnf.length - held.length + flatpak.length + mine.length
    readonly property int security: dnf.filter(p => p.security).length
    property int announced: -1

    readonly property string stateFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-updates.json"
    function publish() {
        state.setText(JSON.stringify({ dnf, held: held.map(p => p.name), flatpak, more, unread, reboot, checking, installing, phase, lines: lines.slice(-14), checkedAt, error, count, security }));
    }
    FileView { id: state; path: root.stateFile; blockWrites: false; printErrors: false }
    function publishNow() { now.setText(JSON.stringify({ installing, phase, step, steps, stage, what, lines: lines.slice(-8) })); }
    FileView { id: now; path: root.stateFile.replace(/\.json$/, "-now.json"); blockWrites: false; printErrors: false }
    onInstallingChanged: publishNow()
    onPhaseChanged: { step = 0; steps = 0; stage = ""; what = ""; publishNow(); }

    function check(keep) {
        if (checking || installing) return;
        checking = true; if (!keep) error = ""; publish();
        checkProc.running = true;
    }
    Process {
        id: checkProc
        command: [Theme.lumenRoot + "/scripts/updates.sh", "check"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.error) root.error = d.error;
                    else { root.dnf = d.dnf; root.flatpak = d.flatpak; root.reboot = d.reboot; root.unread = d.unread ?? []; root.checkedAt = Date.now(); }
                } catch (e) { root.error = "Couldn't check for updates"; }
                moreCheck.running = true;
            }
        }
    }
    Process {
        id: moreCheck
        command: [Theme.lumenRoot + "/scripts/updates-more.py", "check"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.checking = false;
                try { root.more = JSON.parse(text); } catch (e) {}
                root.publish();
                if (root.appsByThemselves()) return;
                // Tell once per new batch (never while gaming or sleeping)
                if (Persist.automates && root.count > 0 && root.count !== root.announced && !["game", "sleep"].includes(Focus.mode)) {
                    root.announced = root.count;
                    Island.notice("system_update", root.count + (root.count === 1 ? " update" : " updates") + " available",
                                  root.security > 0 ? root.security + " security · Settings → Updates" : "Settings → Updates");
                }
            }
        }
    }
    // A check that never ends must not leave "Checking…" up and Check now disabled
    // until the shell restarts (updates.sh has its own limits; this is the backstop)
    Timer {
        interval: 12 * 60 * 1000
        running: root.checking
        onTriggered: { checkProc.running = false; moreCheck.running = false; root.checking = false; root.error = "Checking for updates took too long. Try again later."; root.publish(); }
    }
    Timer { interval: 6 * 3600 * 1000; running: Persist.automates; repeat: true; onTriggered: root.check() }
    Timer { interval: 90 * 1000; running: Persist.automates; onTriggered: root.check() }      // shortly after login

    function log(l) { if (l.trim()) { lines = lines.concat([l]).slice(-200); if (phase === "system") follow(l); if (!lineSoon.running) lineSoon.start(); } }
    Timer { id: lineSoon; interval: 500; onTriggered: root.publishNow() }     // a big upgrade prints thousands
    function install() {
        if (installing || count === 0) return;
        installing = true; lines = []; error = "";
        if (dnf.length > held.length) { phase = "system"; publish(); sysProc.running = true; }
        else startApps();
    }
    function startApps() {
        if (flatpak.length > 0) { phase = "apps"; publish(); appProc.running = true; }
        else startMore();
    }
    function startMore() {
        if (mine.length > 0) { phase = "more"; publish(); moreProc.running = true; }
        else finish(error === "");
    }
    // Apps and tools on their own, quietly. Says what it did only if it did something
    property bool quiet: false
    property real lastAuto: 0
    function appsByThemselves() {
        if (!Persist.automates || !(Persist.data.updatesAuto ?? false) || installing || flatpak.length + mine.length === 0) return false;
        if (GameMode.on || Meeting.live || (Battery.available && !Battery.pluggedIn) || Date.now() - lastAuto < 20 * 3600000) return false;
        lastAuto = Date.now();
        installing = true; quiet = true; lines = []; error = "";
        startApps();
        return true;
    }
    function finish(ok) {
        installing = false;
        const auto = quiet, did = flatpak.length + mine.length;
        quiet = false;
        phase = ok ? "done" : "failed";
        publish();
        if (auto) { if (ok) Island.system("task_alt", did + (did === 1 ? " app updated" : " apps updated"), dnf.length > held.length ? (dnf.length - held.length) + " system updates wait for you" : ""); }
        else Island.system(ok ? "task_alt" : "error", ok ? "Updates installed" : "Update stopped",
                      ok ? (reboot ? "Restart to finish" : "You're up to date") : "See Settings → Updates", ok ? "normal" : "error");
        check(!ok);
    }
    Process {
        id: sysProc
        command: ["pkexec", Theme.lumenRoot + "/scripts/update-admin.sh", root.holds ? "hold" : "upgrade"]
        stdout: SplitParser { onRead: l => root.log(l) }
        stderr: SplitParser { onRead: l => root.log(l) }
        onExited: code => {
            if (code === 0) root.startApps();
            else { root.error = code === 126 || code === 127 ? "Cancelled — no password given" : "System update failed (exit " + code + ")"; root.finish(false); }
        }
    }
    Process {
        id: appProc
        command: [Theme.lumenRoot + "/scripts/updates.sh", "flatpak"]
        stdout: SplitParser { onRead: l => root.log(l) }
        stderr: SplitParser { onRead: l => root.log(l) }
        onExited: code => { if (code !== 0) root.error = "Flatpak update failed (exit " + code + ")"; root.startMore(); }
    }
    Process {
        id: moreProc
        command: [Theme.lumenRoot + "/scripts/updates-more.py", "install"]
        stdout: SplitParser { onRead: l => root.log(l) }
        stderr: SplitParser { onRead: l => root.log(l) }
        onExited: code => { if (code !== 0) root.error = root.lines.slice().reverse().find(l => l.startsWith("Not updated")) ?? "Some tools couldn't be updated"; root.finish(root.error === ""); }
    }

    // ── Lumen itself ──
    // The checkout to update: this Lumen, or (LUMEN_DEV only) a test clone
    readonly property string lumenRepo: Quickshell.env("LUMEN_DEV") === "1" && Quickshell.env("LUMEN_UPDATE_ROOT") ? Quickshell.env("LUMEN_UPDATE_ROOT") : Theme.lumenRoot
    readonly property string selfUpdate: Theme.lumenRoot + "/scripts/lumen-self-update.sh"
    property var lumen: ({})                // the script's last report
    property var lumenPrefs: ({ daily: true, announced: "" })
    readonly property int lumenBehind: lumen.behind ?? 0
    function lumenRun(mode) { return { command: [selfUpdate, mode], environment: { LUMEN_ROOT: lumenRepo } }; }
    function checkLumen() {
        if (lumenCheck.running) return;
        lumenCheck.exec(lumenRun("check"));
    }
    Process {
        id: lumenPrefsProc
        running: Persist.automates
        command: [root.selfUpdate, "settings"]
        stdout: StdioCollector { onStreamFinished: { try { root.lumenPrefs = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: lumenCheck
        stdout: StdioCollector {
            onStreamFinished: {
                const last = text.trim().split("\n").pop();
                try { root.lumen = JSON.parse(last); } catch (e) { return; }
                const sha = root.lumen.remoteSha ?? "";
                if (Persist.automates && root.lumenBehind > 0 && sha && sha !== root.lumenPrefs.announced && !["game", "sleep"].includes(Focus.mode)) {
                    root.lumenPrefs = Object.assign({}, root.lumenPrefs, { announced: sha });
                    Quickshell.execDetached([root.selfUpdate, "announced", sha]);
                    Island.notice("auto_awesome", "Lumen update available · " + root.lumenBehind + (root.lumenBehind === 1 ? " change" : " changes"), "Settings → Updates");
                }
            }
        }
    }
    // Once a day (first check a few minutes after login), only when you asked for it
    Timer { interval: 24 * 3600 * 1000; running: Persist.automates && (root.lumenPrefs.daily ?? true); repeat: true; onTriggered: root.checkLumen() }
    Timer { interval: 4 * 60 * 1000; running: Persist.automates && (root.lumenPrefs.daily ?? true); onTriggered: root.checkLumen() }

    onHoldsChanged: if (checkedAt > 0 && stateFile) publish()
    IpcHandler {
        target: "updates"
        function lumenCheck(): void { root.checkLumen(); }
        function check(): void { root.check(); }

        function install(): void { root.install(); }
        function count(): int { return root.count; }
    }
}

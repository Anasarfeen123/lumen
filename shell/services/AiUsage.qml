pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property string helper: Theme.lumenRoot + "/scripts/ai-usage.py"
    property var data: ({windows:[]})
    readonly property var windows: data.windows ?? []
    readonly property var quotaCards: {
        const out = [];
        for (const provider of ["Claude Code","Codex"]) {
            for (const minutes of [300,10080]) {
                const known = windows.find(w=>w.provider === provider && w.windowMinutes === minutes && !w.manual && !w.estimated) || windows.find(w=>w.provider === provider && w.windowMinutes === minutes && !w.manual);
                out.push(known || {id:provider+":"+minutes,provider:provider,label:minutes===300?"5-hour":"Weekly",windowMinutes:minutes,usedPercent:null,resetAt:null,observedAt:null,source:provider==="Claude Code"?"Waiting for Claude's status-line data":"Waiting for a recorded Codex limit",estimated:false,missing:true});
            }
        }
        return out;
    }
    readonly property bool busy: scan.running
    property string error: ""
    property string manualError: ""
    readonly property bool editing: edit.running
    readonly property alias prefs: settings
    FileView {
        path: Persist.dir + "/ai-usage-settings.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: e => { if (e === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: settings
            property bool reminders: true
            property int leadMinutes: 5
            property var sent: ({})
        }
    }
    FileView {
        path: Persist.dir + "/ai-usage.json"; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.data = JSON.parse(text()); } catch(e) {} }
    }
    FileView {
        path: Persist.dir + "/claude-rate-limits.json"; watchChanges: true; printErrors: false
        onFileChanged: if (root.enabled && !claudeChanged.running) claudeChanged.start()
    }
    // Claude's status line rewrites that file every second or two while it works.
    // A scan reads megabytes of logs, so at most one a minute.
    Timer { id: claudeChanged; interval: root.scannedAt ? 60000 : 1000; onTriggered: root.refresh() }
    property real scannedAt: 0
    // reports: the day's and week's totals too (reads your whole history: the page asks, nothing else)
    function refresh(reports) {
        if (scan.running) return;
        error = ""; scannedAt = Date.now();
        scan.command = ["python3", helper, "snapshot"].concat(reports ? ["--reports"] : []);
        scan.running = true;
    }
    Process {
        id: scan
        stdout: StdioCollector {
            onStreamFinished: {
                // (the data itself arrives through the file it writes)
                try { JSON.parse(text); }
                catch(e) { root.error = "Could not read usage. Your previous snapshot is retained."; }
            }
        }
        onExited: code => { if (code !== 0) root.error = "Usage reader could not finish. Try Refresh."; }
    }
    function setManual(provider, at) {
        if (edit.running) return;
        manualError = "";
        edit.command = ["python3",helper,"manual","--provider",provider,"--at",at]; edit.running = true;
    }
    function removeManual(provider) {
        if (edit.running) return;
        edit.command = ["python3",helper,"remove","--provider",provider]; edit.running = true;
    }
    Process {
        id: edit
        stdout: StdioCollector {
            onStreamFinished: {
                try { const r = JSON.parse(text); root.manualError = r.ok ? "" : r.error; if (r.ok) Qt.callLater(root.refresh); }
                catch(e) { root.manualError = "Could not save the reminder"; }
            }
        }
    }
    function remaining(ms) {
        const mins = Math.ceil((ms-Date.now())/60000);
        if (mins <= 0) return "Reset time reached";
        if (mins < 60) return mins + " min";
        const hours = Math.floor(mins/60);
        return hours < 24 ? hours + " h " + (mins%60) + " min" : Math.floor(hours/24) + " d " + (hours%24) + " h";
    }
    function checkReminders() {
        if (!prefs.reminders) return;
        const now = Date.now(), sent = Object.assign({},prefs.sent || {});
        let changed = false;
        for (const k of Object.keys(sent)) if (now-sent[k] > 8*86400000) { delete sent[k]; changed = true; }
        for (const window of windows) {
            const delta = window.resetAt-now;
            const phase = delta > 0 && delta <= prefs.leadMinutes*60000 ? "soon" : delta <= 0 && delta > -120000 ? "due" : "";
            // Never announce a reset from a stale report discovered long afterward.
            if (!phase) continue;
            const key = window.id + ":" + window.resetAt + ":" + phase;
            if (sent[key]) continue;
            sent[key] = now; changed = true;
            const title = window.provider + (window.estimated ? " · estimated window " : " · reset time ") + (phase === "soon" ? "in " + remaining(window.resetAt) : "reached");
            const detail = window.estimated ? "Based on ccusage's local activity block. Check Claude for your actual allowance." : window.manual ? "The reset reminder you set." : window.label + " · last reported " + Qt.formatDateTime(new Date(window.observedAt),"d MMM, h:mm AP") + ". Check the provider for the refreshed allowance.";
            Quickshell.execDetached(["notify-send","-a","Lumen AI usage","-i","timer",title,detail]);
        }
        if (changed) prefs.sent = sent;
    }
    // Opt-in (Settings → Halo → AI usage): nothing scans in the background until then
    readonly property bool enabled: Persist.data.aiUsageTools ?? false
    Timer { interval: 3000; running: Persist.automates && root.enabled; onTriggered: root.refresh() }
    Timer { interval: 120000; running: Persist.automates && root.enabled; repeat: true; onTriggered: root.refresh() }
    Timer { interval: 30000; running: Persist.automates && root.enabled; repeat: true; onTriggered: root.checkReminders() }
    IpcHandler {
        target: "usage"
        function open(): void { Persist.data.aiUsageTools = true; DesktopTools.show("usage"); }
        function refresh(): void { root.refresh(); }
        function state(): string { return JSON.stringify({ busy:root.busy,error:root.error,installed:root.data.ccusageInstalled,windows:root.windows }); }
    }
}

pragma Singleton
// Saved window layouts ("study": these apps, in these places). scripts/snapshot.sh
// saves and opens them; search, Halo and Settings → Windows use them by name.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property string script: Theme.lumenRoot + "/scripts/snapshot.sh"
    property var list: []               // [{ name, windows, apps, saved }], newest first
    function refresh() { if (!scan.running) scan.running = true; }
    Process {
        id: scan
        running: true
        command: [root.script, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.list = JSON.parse(text); } catch (e) { root.list = []; } } }
    }
    Timer { id: soon; interval: 1500; onTriggered: root.refresh() }

    function label(l) { return l.name === "last-session" ? "Last session" : l.name.replace(/_/g, " "); }
    function find(name) { return list.map(l => ({ l, s: Fuzzy.score(name.trim(), label(l)) })).filter(x => x.s >= 700).sort((a, b) => b.s - a.s)[0]?.l ?? null; }
    function open(l) { Quickshell.execDetached([script, "restore", l.name]); }
    function save(name) { Quickshell.execDetached([script, "save", name.trim()]); soon.restart(); }
}

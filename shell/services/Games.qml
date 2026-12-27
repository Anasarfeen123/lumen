pragma Singleton
// Your installed games (scripts/games.py: Steam, Heroic, Lutris), for search and
// Halo. While one started here runs, `going` is true: Game mode follows it
// (services/GameMode.qml).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property string helper: Theme.lumenRoot + "/scripts/games.py"
    property var list: []               // [{ id, store, name, icon, cmd, last }], most recent first
    property var playing: null          // the game being started or played
    property bool open: false           // the library (modules/gaming/GameLibrary.qml)
    property bool going: false          // …and it's running

    function refresh() { if (!scan.running) scan.running = true; }
    Process {
        id: scan
        command: [root.helper, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.list = JSON.parse(text); } catch (e) { root.list = []; } } }
    }
    Timer { interval: 8000; running: true; onTriggered: root.refresh() }       // once, after login has settled

    function toggle() { if (!open) refresh(); open = !open; }
    // minutes: what the store counted, or Game mode if that's more
    function minutes(g) { return Math.max(g?.minutes ?? 0, Persist.data.gamePlayed?.[g?.name]?.minutes ?? 0); }
    IpcHandler {
        target: "games"
        function toggle(): void { root.toggle(); }
    }

    function find(name) {
        const hits = list.map(g => ({ g, s: Fuzzy.score(name, g.name) })).filter(x => x.s >= 600).sort((a, b) => b.s - a.s);
        return hits[0]?.g ?? null;
    }
    function play(g) {
        Quickshell.execDetached(g.cmd);
        Island.system("sports_esports", "Starting " + g.name, g.store);
        watcher.running = false;
        finish();
        playing = g;
        watcher.command = [helper, "watch", g.store, g.id, g.name];
        watcher.running = true;
    }
    function finish() {
        going = false; playing = null;
    }
    Process {
        id: watcher
        stdout: SplitParser {
            onRead: line => {
                if (line === "started") root.going = true;
                if (line === "ended") root.finish();
            }
        }
    }
}

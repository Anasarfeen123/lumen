pragma Singleton
// Your installed games (scripts/games.py: Steam, Heroic, Lutris), for search and
// Halo. Starting one turns Game mode on once it's running and off again when you
// quit, unless Game mode was already on.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property string helper: Theme.lumenRoot + "/scripts/games.py"
    property var list: []               // [{ id, store, name, icon, cmd, last }], most recent first
    property var playing: null          // the game being started or played
    property bool ours: false           // Game mode is on because of it

    function refresh() { if (!scan.running) scan.running = true; }
    Process {
        id: scan
        command: [root.helper, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.list = JSON.parse(text); } catch (e) { root.list = []; } } }
    }
    Timer { interval: 8000; running: true; onTriggered: root.refresh() }       // once, after login has settled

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
        if (ours && GameMode.on) GameMode.toggle();
        ours = false; playing = null;
    }
    Process {
        id: watcher
        stdout: SplitParser {
            onRead: line => {
                if (line === "started" && !GameMode.on) { GameMode.toggle(); root.ours = true; }
                if (line === "ended") root.finish();
            }
        }
    }
    Connections { target: GameMode; function onOnChanged() { if (!GameMode.on) root.ours = false; } }      // you turned it off yourself
}

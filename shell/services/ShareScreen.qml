pragma Singleton
// An app asked to see your screen (share/portal/hyprland-share-picker, which the portal starts).
// It leaves the question in a file and waits for one line back:
//   "once screen:eDP-1" · "keep window:12" · "once workspace-id:3" · "once area" · "none"
// "keep" lets the app have the same thing again without asking.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.theme

Singleton {
    id: root
    property var ask: null                      // { screens, windows, workspaces, remember, area }
    property string file: ""
    readonly property bool open: ask !== null
    // An app is watching: the portal's stream exists. (Hyprland's own "screencast" event also comes
    // for Lumen's window previews and screenshots.)
    readonly property bool active: Pipewire.nodes.values.some(n => n.name === "xdg-desktop-portal-hyprland")

    function choose(what, keep) { reply((keep ? "keep " : "once ") + what); }
    function cancel() { if (open) reply("none"); }
    property string line: ""
    // the app starts watching once this window has faded
    function reply(words) { line = words; ask = null; SurfaceState.release(root); send.restart(); }
    Timer { id: send; interval: root.line === "none" ? 0 : Theme.motion.normal + 80; onTriggered: root.deliver() }
    function deliver() {
        // never blocks: nobody may be reading any more
        Quickshell.execDetached(["sh", "-c", '[ -p "$2" ] && exec timeout 2 sh -c \'printf "%s\\n" "$1" > "$2"\' sh "$1" "$2"', "sh", line, file + ".reply"]);
        file = "";
    }
    Connections { target: Lock; function onLockedChanged() { if (Lock.locked) root.cancel(); } }

    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.ask = JSON.parse(text); SurfaceState.claim(root); } catch (e) { root.reply("none"); }
            }
        }
    }
    IpcHandler {
        target: "share"
        function ask(path: string): string {
            if (root.file || Lock.locked || !/^\/run\/user\/\d+\/lumen-share-\d+\.json$|\/lumen-share-\d+\.json$/.test(path)) return "busy";
            root.file = path;
            reader.command = ["cat", path]; reader.running = true;
            return "ok";
        }
        function asking(): bool { return root.file !== ""; }
    }
}

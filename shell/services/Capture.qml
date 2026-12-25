pragma Singleton
// Taking a picture or a recording of the screen. One overlay (modules/capture/CaptureWindow.qml)
// for all of it: the screen freezes, you click a window, drag an area or press Enter for everything.
//   mode  photo · video · text (copies the words) · edit (photo, then the markup) · scroll
// The files are made by scripts/capture.py, screenshot.sh and screen-record.sh.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

Singleton {
    id: root
    property string phase: ""                   // "" | picking | counting
    readonly property bool picking: phase === "picking"
    property string mode: "photo"
    property var shots: ({})                    // { screen name: still }
    property string folder: ""
    property int count: 0                       // seconds left
    property rect area: Qt.rect(0, 0, 0, 0)     // chosen, in desktop points
    property rect recorded: Qt.rect(0, 0, 0, 0) // framed while it records; empty: a whole screen
    property bool recordingWanted: false        // the frame waits for the recorder

    readonly property int delay: Persist.data.captureDelay
    readonly property string sound: Persist.data.recordSound
    readonly property string helper: Theme.lumenRoot + "/scripts/capture.py"

    function start(what) {
        if (Lock.locked) return;
        if (phase !== "") { close(); return; }                          // the same key again: never mind
        if (freezer.busy) return;
        mode = ["photo", "video", "text", "edit", "scroll"].includes(what) ? what : "photo";
        Hyprland.refreshToplevels();
        freezer.start(["freeze"].concat(Quickshell.screens.map(s => s.name)));
    }
    ToolsRequest {
        id: freezer; helper: root.helper
        onResult: value => {
            if (value.error) { Island.notice("error", "Couldn't capture the screen", value.error, "error"); return; }
            root.shots = value.shots; root.folder = value.folder; root.phase = "picking";
            SurfaceState.claim(root);           // open panels are in the still already
        }
    }
    function close() {
        ticker.stop();
        phase = ""; count = 0;
        SurfaceState.release(root);
        forget.restart();
    }
    // after the overlay has faded out
    Timer { id: forget; interval: 400; onTriggered: if (root.phase !== "picking" && root.folder && !cropper.busy) { cleaner.start(["clean", root.folder]); root.folder = ""; root.shots = ({}); } }
    ToolsRequest { id: cleaner; helper: root.helper }

    // r: in the screen's own points · scale: still pixels per point
    function choose(screen, r, scale, whole) {
        if (phase !== "picking") return;
        area = Qt.rect(screen.x + Math.round(r.x), screen.y + Math.round(r.y), Math.round(r.width), Math.round(r.height));
        const live = mode === "video" || (mode === "photo" && delay > 0);
        if (live) {
            recorded = whole ? Qt.rect(0, 0, 0, 0) : area;
            output = whole ? screen.name : "";
            // recordings always get a breath before they start
            count = Math.max(delay, mode === "video" ? 3 : 0);
            phase = "counting"; SurfaceState.release(root); ticker.restart(); forget.restart();
        } else if (mode === "scroll") {
            close(); after.command = [Theme.lumenRoot + "/scripts/screenshot.sh", "scroll-area", geometry()]; after.restart();
        } else {
            const what = mode;
            cropper.start(["crop", shots[screen.name], r.x * scale, r.y * scale, r.width * scale, r.height * scale, what === "text" ? "temp" : "save"].map(String), what);
            phase = ""; SurfaceState.release(root);
        }
    }
    property string output: ""
    function geometry() { return area.x + "," + area.y + " " + area.width + "x" + area.height; }
    ToolsRequest {
        id: cropper; helper: root.helper
        onAnswered: (value, what) => {
            if (value.error) Island.notice("error", "Couldn't save the screenshot", value.error, "error");
            else if (what === "text") { reader.command = [Theme.lumenRoot + "/scripts/screen-text.sh", "--image", value.path]; reader.running = true; return; }
            else if (what === "edit") { Sounds.play("shutter"); Markup.open(value.path); }
            else Quickshell.execDetached([Theme.lumenRoot + "/scripts/screenshot.sh", "saved", value.path]);
            forget.restart();
        }
    }
    Process { id: reader; onExited: forget.restart() }

    Timer {
        id: ticker; interval: 1000; repeat: true
        onTriggered: {
            if (--root.count > 0) return;
            stop(); root.phase = "";
            const rec = root.mode === "video";
            const s = Theme.lumenRoot + "/scripts/";
            after.command = rec ? (root.output ? [s + "screen-record.sh", "toggle", "screen", root.sound] : [s + "screen-record.sh", "area", root.geometry(), root.sound])
                                : [s + "screenshot.sh", "area", root.geometry()];
            root.recordingWanted = rec && !root.output;
            after.restart();
        }
    }
    function skipCount() { if (phase === "counting") { count = 1; ticker.triggered(); } }
    // once the number (or the overlay) has left the screen
    Timer { id: after; property var command: []; interval: 260; onTriggered: Quickshell.execDetached(command) }

    // ── finished recordings: the card in the island ──
    function finished(path) {
        recordingWanted = false;
        clipper.start(["clip", path], path);
    }
    ToolsRequest {
        id: clipper; helper: root.helper
        onAnswered: (value, path) => {
            if (value.error) { Island.notice("error", "The recording can't be opened", value.error, "error"); return; }
            Island.push({ kind: "screenshot", key: "clip", priority: Island.priority.screenshot, duration: 7000, queueable: true, force: true, data: Object.assign({ video: true }, value) });
            DesktopTools.refreshVisible();
        }
    }
    function length(seconds) { return Media.formatTime(Math.round(seconds)); }

    Connections { target: Lock; function onLockedChanged() { if (Lock.locked && root.phase) root.close(); } }
    Connections { target: SurfaceState; function onActiveChanged() { if (root.picking && SurfaceState.active !== root) root.close(); } }
    IpcHandler {
        target: "capture"
        function start(mode: string): void { root.start(mode); }
        function close(): void { root.close(); }
        function state(): string { return JSON.stringify({ phase: root.phase, mode: root.mode, count: root.count, delay: root.delay, sound: root.sound, area: root.geometry(), screens: Object.keys(root.shots) }); }
    }
}

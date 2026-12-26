pragma Singleton
// Is this shell taking over from one that was on screen a moment ago (Ctrl+Super+R, `lumen
// reload`), or is it a login? After a reload everything should simply still be there, so what
// plays an entrance at login checks `again` and starts finished instead. It has to be known before
// the first window is built, hence a small file read on the spot.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property real born: Date.now()
    readonly property real asked: Number(note.text() || 0)
    readonly property bool again: asked <= born && born - asked < 8000

    property bool early: again                  // still in that first second

    // The one thing you do see: the bar presses in as you ask, which covers the moment the shell
    // stands still, and the new shell lets it spring back while a ring of light leaves the island.
    property real press: 0                      // 1 = pressed in (Bar, IslandWindow)
    property real wave: 1                       // 0 → 1 = the ring's way across the wallpaper (Wallpaper)
    readonly property bool quiet: (Theme.tokens.motion?.reduced ?? false) || Theme.calm

    Component.onCompleted: {
        if (!again) return;
        Theme.arriving = true;
        settle.start();
        if (!quiet) { press = 1; wave = 0; release.start(); }
    }
    Timer { id: settle; interval: 1000; onTriggered: { Theme.arriving = false; root.early = false; } }
    SequentialAnimation {
        id: release
        PauseAnimation { duration: 220 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "press"; to: 0; duration: 620; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot }
            NumberAnimation { target: root; property: "wave"; to: 1; duration: 1100; easing.type: Easing.OutCubic }
        }
    }
    SequentialAnimation {
        id: pressIn
        NumberAnimation { target: root; property: "press"; to: 1; duration: 130; easing.type: Easing.OutCubic }
        ScriptAction { script: root.swap() }
    }

    function go() {
        if (pressIn.running) return;
        release.stop();
        if (quiet) swap(); else pressIn.start();
    }
    function swap() {
        note.setText(String(Date.now()));
        Quickshell.reload(false);
    }
    FileView {
        id: note
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-shell-reload"
        blockLoading: true
        blockWrites: true
        printErrors: false
    }
}

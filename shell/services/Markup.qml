pragma Singleton
// Drawing on a screenshot (modules/capture/MarkupWindow.qml). The original stays; the
// result is saved beside it and copied.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    property string path: ""
    readonly property bool active: path !== ""
    function open(file) { path = file; SurfaceState.claim(root); }
    function close() { path = ""; SurfaceState.release(root); }
    // where the marked-up copy goes
    function target() { return path.replace(/(-marked-\d+)?\.[^.\/]+$/, "") + "-marked-" + Qt.formatDateTime(new Date(), "HHmmss") + ".png"; }
    function saved(file) {
        close();
        Quickshell.execDetached([Theme.lumenRoot + "/scripts/screenshot.sh", "saved", file]);
        DesktopTools.refreshVisible();
    }
    Connections { target: Lock; function onLockedChanged() { if (Lock.locked) root.close(); } }
    IpcHandler { target: "markup"; function open(path: string): void { root.open(path); } function close(): void { root.close(); } }
}

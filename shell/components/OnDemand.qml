// A window, one per monitor, that isn't built with the bar at login. Two kinds:
//   by default  built when it's first wanted and dropped a while after it closes: for the ones you
//               open now and then, which together would hold tens of megabytes
//   ready: true built just after the bar is up and kept: for what must open at once (search,
//               capture, the switcher, the password prompt)
// It's named by file, not by type: naming the type, or importing its folder, makes Quickshell read
// it before anything is drawn.
import QtQuick
import Quickshell
import qs.services
import "turns.js" as Turns

Scope {
    id: root
    property bool wanted: false
    required property string file               // from shell/; its root has `required property var modelData`
    property bool ready: false
    property int turn: 0                        // one at a time, and after a reload's ring, so none of it is felt
    property int linger: 90000
    property bool built: false
    property Component part: null

    onWantedChanged: check()
    Component.onCompleted: { if (ready) turn = Turns.next(); check(); }
    function check() { if (wanted) { rest.stop(); build(); } else if (built && !ready) rest.restart(); }
    function build() {
        if (!part) {
            part = Qt.createComponent(Qt.resolvedUrl("../" + file), wanted ? Component.PreferSynchronous : Component.Asynchronous);
            part.statusChanged.connect(failed);
            failed();
        }
        built = true;
    }
    function failed() { if (part.status === Component.Error) console.error(part.errorString()); }
    Timer { id: rest; interval: root.linger; onTriggered: root.built = false }
    Timer { running: root.ready && !root.built; interval: (Reload.again ? 1500 : 400) + root.turn * 120; onTriggered: root.build() }

    Variants {
        model: root.built && root.part?.status === Component.Ready ? Quickshell.screens : []
        delegate: root.part
    }
}

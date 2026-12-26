// A window, one per monitor, that is only built when it's first wanted and dropped again a while
// after it closes. For the ones you open now and then: together they'd hold tens of megabytes
// from login on. What must appear at once (search, capture, the switcher) isn't in one of these.
import QtQuick
import Quickshell

Scope {
    id: root
    required property bool wanted
    required property Component window          // its root has `required property var modelData`
    property int linger: 90000
    property bool built: false

    onWantedChanged: check()
    Component.onCompleted: check()
    function check() { if (wanted) { rest.stop(); built = true; } else if (built) rest.restart(); }
    Timer { id: rest; interval: root.linger; onTriggered: root.built = false }

    Variants {
        model: root.built ? Quickshell.screens : []
        delegate: root.window
    }
}

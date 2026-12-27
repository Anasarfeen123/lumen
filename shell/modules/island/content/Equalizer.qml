// Four accent bars bouncing out of phase — the "music is playing" mark.
// Runs only while visible; freezes to a static mark under reduced motion.
// Twenty steps a second: the bars travel 9 px, so more frames would only
// redraw the bar (and its blur) for nothing, all the while music plays.
import QtQuick
import qs.theme

Row {
    id: root
    spacing: 2
    property color ink: Theme.accent
    height: 12

    property int tick: 0
    Timer { interval: 50; repeat: true; running: root.visible && !Theme.reducedMotion; onTriggered: root.tick++ }

    Repeater {
        model: [0.55, 1.0, 0.7, 0.85]
        delegate: Rectangle {
            required property real modelData
            required property int index
            readonly property real wave: Theme.reducedMotion ? 1 : (1 + Math.cos(root.tick * 2 * Math.PI / (11 + index * 2.4))) / 2      // a beat of 0.55 to 0.9 s
            width: 2
            radius: 1
            color: root.ink
            Behavior on color { ColorAnimation { duration: Theme.motion.large * 1.5 } }
            anchors.bottom: parent.bottom
            height: root.height * (0.25 + (modelData - 0.25) * wave)
        }
    }
}

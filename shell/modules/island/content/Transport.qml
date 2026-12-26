// Previous · play or pause · next, the same in every player. The round button
// takes the cover's colour.
import QtQuick
import qs.theme
import qs.components
import qs.services

Row {
    id: root
    property real dot: 36
    property color ink: Theme.text
    property color hover: Theme.surfaceHover
    readonly property color base: Media.hasTint ? Media.tint : Theme.accent
    spacing: Theme.space.s1

    component Skip: IconButton {
        id: skip
        property int way: 1
        // a nudge the way it's going, also when a key did it
        Connections { target: Media; function onSkipped(way) { if (way === skip.way && !Theme.reducedMotion && root.visible) nudge.restart(); } }
        transform: Translate { id: shift }
        SequentialAnimation {
            id: nudge
            NumberAnimation { target: shift; property: "x"; to: 5 * skip.way; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: shift; property: "x"; to: 0; duration: Theme.motion.large; easing.type: Easing.OutBack; easing.overshoot: 2.5 }
        }
        width: root.dot - 4; height: width
        anchors.verticalCenter: parent.verticalCenter
        iconSize: Math.round(root.dot * 0.6); tone: root.ink; hoverColor: root.hover; fill: 1
        opacity: enabled ? 1 : 0.35
    }
    Skip { way: -1; icon: "skip_previous"; enabled: Media.active?.canGoPrevious ?? false; onActivated: Media.previous() }
    Rectangle {
        width: root.dot; height: root.dot; // round while it plays, squarer when paused
        radius: Media.playing ? width / 2 : width * 0.32
        Behavior on radius { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
        color: press.containsMouse ? Qt.lighter(root.base, 1.1) : root.base
        scale: press.pressed ? 0.92 : 1
        Behavior on color { ColorAnimation { duration: Theme.motion.large * 1.5 } }
        Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
        // pause and play turn into each other
        component Mark: LIcon {
            property bool on
            anchors.centerIn: parent; fill: 1; size: Math.round(root.dot * 0.58)
            color: 0.299 * root.base.r + 0.587 * root.base.g + 0.114 * root.base.b > 0.45 ? Theme.scrim : Theme.onMedia
            opacity: on ? 1 : 0; scale: on || Theme.reducedMotion ? 1 : 0.4; rotation: on || Theme.reducedMotion ? 0 : 60
            Behavior on opacity { NumberAnimation { duration: Theme.motion.normal * 0.7 } }
            Behavior on scale { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
            Behavior on rotation { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        }
        Mark { on: Media.playing; icon: "pause" }
        Mark { on: !Media.playing; icon: "play_arrow" }
        MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Media.toggle() }
    }
    Skip { icon: "skip_next"; enabled: Media.active?.canGoNext ?? false; onActivated: Media.next() }
}

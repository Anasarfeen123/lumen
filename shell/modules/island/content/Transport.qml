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
        width: root.dot - 4; height: width
        anchors.verticalCenter: parent.verticalCenter
        iconSize: Math.round(root.dot * 0.6); tone: root.ink; hoverColor: root.hover; fill: 1
        opacity: enabled ? 1 : 0.35
    }
    Skip { icon: "skip_previous"; enabled: Media.active?.canGoPrevious ?? false; onActivated: Media.previous() }
    Rectangle {
        width: root.dot; height: root.dot; radius: width / 2
        color: press.containsMouse ? Qt.lighter(root.base, 1.1) : root.base
        scale: press.pressed ? 0.92 : 1
        Behavior on color { ColorAnimation { duration: Theme.motion.normal } }
        Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
        LIcon { anchors.centerIn: parent; icon: Media.playing ? "pause" : "play_arrow"; fill: 1; size: Math.round(root.dot * 0.58)
                color: 0.299 * root.base.r + 0.587 * root.base.g + 0.114 * root.base.b > 0.45 ? Theme.scrim : Theme.onMedia }
        MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Media.toggle() }
    }
    Skip { icon: "skip_next"; enabled: Media.active?.canGoNext ?? false; onActivated: Media.next() }
}

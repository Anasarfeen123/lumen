// The cover itself behind the expanded player: far out of focus, drifting a
// little while the music plays, under a veil that keeps the text readable.
// Without a cover, plain glass.
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.theme
import qs.services

ClippingRectangle {
    id: root
    property bool active: false
    property real veil: 0.62
    color: "transparent"
    opacity: active && pic.status === Image.Ready ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.motion.large } }

    Image {
        id: pic
        width: 64; height: 64
        source: Media.artUrl
        sourceSize: Qt.size(6, 6)              // a handful of colours: no shape survives
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        retainWhileLoading: true
        visible: false
    }
    MultiEffect {
        id: soft
        readonly property real side: Math.max(root.width, root.height) * 1.5       // past every edge: no rim
        width: side; height: side
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: Math.cos(turn) * side * 0.08
        anchors.verticalCenterOffset: Math.sin(turn) * side * 0.08
        source: pic
        autoPaddingEnabled: false
        blurEnabled: true; blur: 1; blurMax: 64; blurMultiplier: 1.5
        saturation: 0.25
        property real turn: 0
        NumberAnimation on turn { running: root.visible; paused: running && (!Media.playing || Theme.reducedMotion); from: 0; to: 2 * Math.PI; duration: 24000; loops: Animation.Infinite }
    }
    Rectangle { anchors.fill: parent; color: Theme.withAlpha(Theme.bg, root.veil) }
}

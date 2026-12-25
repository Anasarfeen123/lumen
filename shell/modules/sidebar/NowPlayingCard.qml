// Compact player for the control centre: art, title/artist, controls, and a
// thin progress line. No card: the art already gives it an edge.
import QtQuick
import qs.theme
import qs.components
import qs.services
import qs.modules.island.content

Item {
    id: root
    implicitHeight: 56

    Timer { interval: 1000; repeat: true; running: root.visible && Sidebar.open && Media.playing; onTriggered: Media.active?.positionChanged() }

    Art { id: art; source: Media.artUrl; size: 44; anchors { left: parent.left; top: parent.top } }

    Column {
        anchors { left: art.right; leftMargin: Theme.space.s3; right: controls.left; rightMargin: Theme.space.s2; verticalCenter: art.verticalCenter }
        spacing: 2
        LText { width: parent.width; role: "bodyStrong"; text: Media.title; elide: Text.ElideRight }
        LText { width: parent.width; role: "panelCaption"; color: Theme.textSecondary; text: Media.artist; elide: Text.ElideRight; visible: text !== "" }
    }

    Row {
        id: controls
        anchors { right: parent.right; verticalCenter: art.verticalCenter }
        IconButton { icon: "skip_previous"; tone: Theme.text; onActivated: Media.previous() }
        IconButton { icon: Media.playing ? "pause" : "play_arrow"; tone: Theme.text; iconSize: 22; onActivated: Media.toggle() }
        IconButton { icon: "skip_next"; tone: Theme.text; onActivated: Media.next() }
    }

    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 2; radius: 1
        color: Theme.border
        visible: Media.length > 0
        Rectangle {
            height: parent.height; radius: 1
            width: parent.width * Math.max(0, Math.min(1, (Media.active?.position ?? 0) / Math.max(1, Media.length)))
            color: Theme.textSecondary
            Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: 1000; easing.type: Easing.Linear } }
        }
    }
}

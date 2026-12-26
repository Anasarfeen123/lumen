// Compact player for the control centre: art, title/artist, and the
// shared buttons and line. No card: the art already gives it an edge.
import QtQuick
import qs.theme
import qs.components
import qs.services
import qs.modules.island.content

Item {
    id: root
    implicitHeight: Media.length > 0 ? 72 : 48

    Art { id: art; source: Media.artUrl; size: 48; anchors { left: parent.left; top: parent.top }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Sidebar.hide(); MusicApp.openPlayer(); } } }

    Column {
        anchors { left: art.right; leftMargin: Theme.space.s3; right: controls.left; rightMargin: Theme.space.s2; verticalCenter: art.verticalCenter }
        spacing: 2
        LText { width: parent.width; role: "bodyStrong"; text: Media.title; elide: Text.ElideRight; textFormat: Text.PlainText }
        LText { width: parent.width; role: "panelCaption"; color: Theme.textSecondary; text: Media.artist; elide: Text.ElideRight; visible: text !== ""; textFormat: Text.PlainText }
    }
    Transport { id: controls; dot: 34; anchors { right: parent.right; verticalCenter: art.verticalCenter } }
    SeekLine { live: root.visible && Sidebar.open; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } }
}

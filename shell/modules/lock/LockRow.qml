// One line on the lock screen: tile · heading · body, and whatever is put in
// it on the right. Timer, class and notifications are all this, so the column
// under the clock reads as one thing (DESIGN.md §15).
import QtQuick
import qs.theme
import qs.components

FrostPane {
    id: root
    property string icon: ""
    property color tone: Theme.onMedia
    property string heading: ""
    property string body: ""
    default property alias trailing: end.data
    property alias tile: tileBox.data

    implicitWidth: 400
    implicitHeight: 64

    Item {
        id: tileBox
        anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
        width: 40; height: 40
        Rectangle { anchors.fill: parent; radius: Theme.radius.sm; color: Theme.withAlpha(Theme.onMedia, 0.1); visible: root.icon !== "" }
        LIcon { anchors.centerIn: parent; visible: root.icon !== ""; icon: root.icon; fill: 1; size: 20; color: root.tone }
    }
    Column {
        anchors { left: tileBox.right; leftMargin: Theme.space.s3; right: end.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
        spacing: 1
        LText { color: Theme.onMedia; width: parent.width; role: "bodyStrong"; text: root.heading; elide: Text.ElideRight; textFormat: Text.PlainText; font.features: ({ "tnum": 1 }) }
        LText { width: parent.width; visible: text !== ""; role: "caption"; color: Theme.withAlpha(Theme.onMedia, 0.72); text: root.body; elide: Text.ElideRight; textFormat: Text.PlainText }
    }
    Row {
        id: end
        anchors { right: parent.right; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
        spacing: Theme.space.s1
    }
}

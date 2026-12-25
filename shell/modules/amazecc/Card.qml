// A part of an AmazeCC page: a heading, then its content. Space separates it
// from the next one, not a box (DESIGN.md §15).
import QtQuick
import qs.theme
import qs.components

Item {
    id: card
    property string title: ""
    property string icon: ""             // (kept for callers; headings carry no icon)
    property alias headerRight: right.data
    property real gap: Theme.space.s3
    default property alias body: inner.data
    implicitHeight: (title !== "" ? head.height + gap : 0) + inner.childrenRect.height

    Item {
        id: head
        visible: card.title !== ""
        width: parent.width; height: Math.max(24, right.height)
        LText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - right.width - Theme.space.s3; elide: Text.ElideRight; role: "heading"; text: card.title }
        Row { id: right; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: Theme.space.s2 }
    }
    Item {
        id: inner
        y: card.title !== "" ? head.height + card.gap : 0
        width: parent.width
        height: childrenRect.height
    }
}

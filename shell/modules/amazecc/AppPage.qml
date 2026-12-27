// A page of the AmazeCC app: a title and line, then content that scrolls.
// In a section with tabs the window draws the title, and the page's buttons sit
// beside the tabs.
import QtQuick
import QtQuick.Controls.Basic as QQC
import qs.theme
import qs.components

Flickable {
    id: root
    property string title: ""
    property string subtitle: ""
    readonly property bool tabbed: parent?.tabbed ?? false
    readonly property real measure: Math.min(1120, width - Theme.space.s8 * 2)      // lines stay readable on a full screen
    property alias headerRight: right.data
    default property alias content: col.data
    contentHeight: col.y + col.implicitHeight + Theme.space.s8
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    SmoothScroll { view: root }
    QQC.ScrollBar.vertical: QQC.ScrollBar { policy: root.contentHeight > root.height ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }

    Item {
        id: head
        x: Theme.space.s8; y: root.tabbed ? Theme.space.s4 : Theme.space.s6
        width: root.measure; height: Math.max(titleCol.height, root.tabbed ? 0 : right.height)
        Column {
            id: titleCol
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (root.tabbed ? 0 : right.width + Theme.space.s3)
            spacing: 2
            LText { visible: !root.tabbed; role: "panelTitle"; text: root.title }
            LText { visible: text !== ""; width: parent.width; wrapMode: Text.WordWrap; color: Theme.textSecondary; text: root.subtitle }
        }
    }
    Row { id: right; parent: root.tabbed ? root.parent.slot : head; opacity: root.opacity
          x: root.tabbed ? 0 : parent.width - width; y: root.tabbed ? 0 : (parent.height - height) / 2; spacing: Theme.space.s2 }
    Column {
        id: col
        x: Theme.space.s8
        y: head.y + head.height + (head.height > 0 ? Theme.space.s5 : 0)
        width: root.measure
        spacing: Theme.space.s6
    }
}

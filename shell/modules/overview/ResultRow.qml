// One result: icon · title / subtitle · badge. The selected row gets the
// list's sliding highlight; an armed destructive action turns its subtitle red.
import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.components

Item {
    id: root
    required property var modelData
    required property int index
    property bool selected: false
    property bool armed: false
    signal activated()
    signal hovered(point at)          // where the pointer is on screen
    signal menuRequested(real x, real y)      // right-click: more it can do

    property bool thumbGone: false     // its file was cleared (it lives in RAM, gone after a logout)
    onModelDataChanged: thumbGone = false
    readonly property bool hasThumb: ((modelData.thumb ?? "") !== "") && !thumbGone
    height: hasThumb ? 84 : 48

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius.sm
        color: Theme.surfaceHover
        opacity: root.selected ? 0 : mouse.containsMouse ? 0.5 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
    }

    Item {
        id: iconBox
        width: root.hasThumb ? 112 : 32; height: root.hasThumb ? 68 : 32

        // Image clipboard entries: a real thumbnail
        ClippingRectangle {
            anchors.fill: parent
            visible: root.hasThumb
            radius: Theme.radius.sm
            color: Theme.surfaceElevated
            border.width: 1; border.color: Theme.border
            Image { anchors.fill: parent; source: root.modelData.thumb ?? ""; fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(224, 136); asynchronous: true; cache: false
                    onStatusChanged: if (status === Image.Error) root.thumbGone = true }
        }
        anchors { left: parent.left; leftMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }

        IconImage {
            anchors.fill: parent
            visible: (root.modelData.icon ?? "") !== ""
            source: root.modelData.icon ?? ""
            asynchronous: false
        }
        // A copied colour shows itself
        Rectangle {
            anchors.centerIn: parent
            visible: (root.modelData.swatch ?? "") !== ""
            width: 22; height: 22; radius: height / 2
            color: root.modelData.swatch ?? "transparent"
            border.width: 1; border.color: Theme.border
        }
        LIcon {
            anchors.centerIn: parent
            visible: !root.hasThumb && (root.modelData.swatch ?? "") === "" && (root.modelData.icon ?? "") === "" && (root.modelData.glyph ?? "") !== ""
            icon: root.modelData.glyph ?? ""
            color: root.armed ? Theme.error : Theme.textSecondary
        }
        Text {
            anchors.centerIn: parent
            visible: (root.modelData.emoji ?? "") !== ""
            text: root.modelData.emoji ?? ""
            font.pixelSize: 24
        }
    }

    Column {
        anchors { left: iconBox.right; leftMargin: Theme.space.s3; right: badge.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
        spacing: 1
        LText { width: parent.width; role: "bodyStrong"; text: root.modelData.title ?? ""; elide: Text.ElideRight; textFormat: Text.PlainText }
        LText {
            width: parent.width
            visible: text !== ""
            role: "caption"
            color: root.armed ? Theme.error : Theme.textMuted
            text: root.armed ? "Press Enter again to confirm" : (root.modelData.subtitle ?? "")
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    LText {
        id: badge
        anchors { right: parent.right; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
        role: "caption"
        color: Theme.textMuted
        text: root.selected ? (root.modelData.badge ? root.modelData.badge + "  ↵" : "↵") : (root.modelData.badge ?? "")
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => { if (m.button === Qt.RightButton) root.menuRequested(m.x, m.y); else root.activated(); }
        onPositionChanged: m => root.hovered(mapToItem(null, m.x, m.y))
    }
}

// notification — who or what it is, from which app, and a two-line preview; up
// to three action chips. The card is as wide as that needs, up to the limit.
// A burst from one app updates this card in place ("3 new").
// Urgent (critical) notifications get an error-tone mark and stay until handled.
import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.components

Item {
    id: root
    required property var info
    readonly property var actions: info.actions ?? []
    readonly property bool fits: true
    implicitWidth: icon.width + Theme.space.s3 + Math.max(mTitle.implicitWidth + Math.min(130, mApp.implicitWidth) + Theme.space.s4 + 2,
                                                          mBody.implicitWidth + 2, btns.wide)
    implicitHeight: Math.max(icon.height, col.implicitHeight)

    Measure { id: mTitle; role: "heading"; of: root.info.summary ?? "" }
    Measure { id: mApp; role: "caption"; of: app.text }
    Measure { id: mBody; role: "body"; of: root.info.body ?? "" }

    ClippingRectangle {
        id: icon
        width: 40; height: 40
        radius: Theme.radius.sm
        color: Theme.withAlpha(Theme.text, 0.06)
        LIcon { anchors.centerIn: parent; visible: img.status !== Image.Ready; icon: root.info.critical ? "priority_high" : "notifications"; color: root.info.critical ? Theme.error : Theme.textSecondary }
        Image {
            id: img
            anchors.fill: parent
            source: root.info.image || ""
            sourceSize: Qt.size(80, 80)
            fillMode: Image.PreserveAspectCrop
            asynchronous: !(root.info.image || "").startsWith("image://")      // (see DESIGN.md §19)
        }
    }

    Column {
        id: col
        anchors { left: icon.right; leftMargin: Theme.space.s3; right: parent.right }
        y: Math.max(0, (icon.height - implicitHeight) / 2)
        spacing: 2
        Item {
            width: parent.width; height: title.implicitHeight
            LText { id: title; width: Math.min(implicitWidth, parent.width - app.width - Theme.space.s3); role: "heading"; text: root.info.summary ?? ""; elide: Text.ElideRight; textFormat: Text.PlainText }
            LText {
                id: app
                anchors { right: parent.right; baseline: title.baseline }
                width: Math.min(implicitWidth, 130); elide: Text.ElideRight; textFormat: Text.PlainText
                role: "caption"; color: root.info.critical ? Theme.error : Theme.textMuted
                text: (root.info.appName ?? "") + ((root.info.burst ?? 1) > 1 ? " · " + root.info.burst + " new" : "")
            }
        }
        LText { id: body; width: parent.width; role: "body"; color: Theme.textSecondary; text: root.info.body ?? ""; elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap; lineHeight: 1.15; textFormat: Text.PlainText; visible: text !== "" }
        Item { visible: buttons.visible; width: 1; height: Theme.space.s2 }
        Row {
            id: buttons
            visible: root.actions.length > 0
            spacing: Theme.space.s2
            Repeater {
                id: btns
                readonly property real wide: { let w = 0; for (let i = 0; i < count; i++) w += (itemAt(i)?.width ?? 0) + (i ? Theme.space.s2 : 0); return w; }
                model: root.actions
                delegate: CardButton {
                    required property var modelData
                    required property int index
                    primary: index === 0
                    label: modelData.text
                    onClicked: root.info.invoke?.(modelData.id)
                }
            }
        }
    }
}

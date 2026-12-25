// device — something was plugged in: a drive, a display, or a device this
// computer has never seen. A glyph tile, the name, what it is, and what you
// might do next (Open · Eject for drives, Arrange for displays).
//   info: { icon, title, detail, badge?, actions: [{ icon, label, cmd?, page? }] }
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    required property var info
    readonly property var actions: info.actions ?? []
    readonly property bool fits: true
    implicitWidth: tile.width + row.spacing + Math.max(mName.implicitWidth + 2 + (badge.visible ? badge.implicitWidth + 6 : 0), mDetail.implicitWidth + 2, acts.visible ? acts.implicitWidth : 0)
    implicitHeight: row.implicitHeight

    Measure { id: mName; role: "heading"; of: root.info.title ?? "" }
    Measure { id: mDetail; role: "body"; of: root.info.detail ?? "" }
    function run(a) {
        Island.dismiss();
        if (a.page) SettingsState.launch(a.page);
        else if (a.cmd) Quickshell.execDetached(a.cmd);
    }

    Row {
        id: row
        width: parent.width
        spacing: Theme.space.s3

        // Glyph tile: the device's kind at a glance
        Rectangle {
            id: tile
            width: 40; height: 40
            radius: Theme.radius.sm
            color: Theme.withAlpha(Theme.text, 0.06)
            LIcon { anchors.centerIn: parent; icon: root.info.icon ?? "devices"; size: 22; fill: 1; color: Theme.text }
            // Arrives with a small settle, like something set down on a desk
            scale: 0.8
            Component.onCompleted: scale = 1
            Behavior on scale { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
        }

        Column {
            width: parent.width - tile.width - parent.spacing
            spacing: Theme.space.s2
            Column {
                width: parent.width
                Row {
                    spacing: 6
                    width: parent.width
                    LText { id: name; role: "heading"; text: root.info.title ?? ""; elide: Text.ElideRight; textFormat: Text.PlainText
                            width: Math.min(implicitWidth, parent.width - (badge.visible ? badge.width + 6 : 0)) }
                    LText { id: badge; visible: text !== ""; anchors.baseline: name.baseline; role: "caption"; color: Theme.accent; text: root.info.badge ?? "" }
                }
                LText { id: detail; width: parent.width; elide: Text.ElideRight; role: "body"; color: Theme.textSecondary; textFormat: Text.PlainText; text: root.info.detail ?? "" }
            }
            Row {
                id: acts
                visible: root.actions.length > 0
                spacing: Theme.space.s2
                Repeater {
                    model: root.actions
                    CardButton { required property var modelData; required property int index
                          icon: modelData.icon; label: modelData.label; primary: index === 0
                          onClicked: root.run(modelData) }
                }
            }
        }
    }
}

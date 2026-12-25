import QtQuick
import QtQuick.Controls.Basic as QQC
import qs.theme
import qs.components

QQC.AbstractButton {
    id: root
    property string glyph: ""
    property string label: ""
    readonly property bool menuTarget: true     // reachable with the arrow keys in a LumenPopup
    property bool primary: false
    property bool plain: false          // a list row: no fill until you point at it
    property bool flat: false           // no box at rest (in the bar): a round hover, like the bar's other controls
    implicitWidth: row.implicitWidth + Theme.space.s3 * 2
    implicitHeight: 36
    padding: Theme.space.s3
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: label
    background: Rectangle {
        radius: root.plain ? Theme.radius.sm : height / 2
        color: root.down ? Theme.surfaceHover : root.primary ? Theme.withAlpha(Theme.accent, .14) : root.hovered ? Theme.surfaceHover : root.flat || root.plain ? "transparent" : Theme.withAlpha(Theme.text, .06)
        border.width: root.activeFocus ? 2 : 0
        border.color: Theme.accent
        opacity: root.enabled ? 1 : .4
        Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
    }
    contentItem: Row {
        id: row
        spacing: Theme.space.s2
        opacity: root.enabled ? 1 : .45
        LIcon { visible: root.glyph !== ""; icon: root.glyph; size: Theme.size.heading; color: root.primary ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
        LText { textFormat: Text.PlainText; text: root.label; visible: text !== ""; role: root.plain ? "body" : "bodyStrong"; color: root.primary ? Theme.accent : Theme.text; anchors.verticalCenter: parent.verticalCenter }
    }
}

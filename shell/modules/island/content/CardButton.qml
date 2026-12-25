// The one button on the island's cards: an icon, a word, or both. `primary`
// is the likely next step and the only one that wears the accent.
import QtQuick
import qs.theme
import qs.components

HoverTarget {
    id: act
    property string icon: ""
    property string label: ""
    property bool primary: false
    property color tone: Theme.accent
    width: label === "" ? height : row.implicitWidth + Theme.space.s3 * 2
    height: 28
    radius: height / 2
    Rectangle {
        anchors.fill: parent; radius: parent.radius; z: -1
        color: act.primary ? Theme.withAlpha(act.tone, act.containsMouse ? 0.3 : 0.2) : Theme.withAlpha(Theme.text, 0.07)
        Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        LIcon { visible: act.icon !== ""; icon: act.icon; size: 15; color: act.primary ? act.tone : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
        LText { visible: act.label !== ""; role: "barCaption"; text: act.label; textFormat: Text.PlainText; color: act.primary ? act.tone : Theme.text; anchors.verticalCenter: parent.verticalCenter }
    }
}

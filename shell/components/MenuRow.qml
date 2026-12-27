// A row in one of the bar's menus: icon · label · its shortcut (or a small
// button at the end). checked: it's on. danger: red, for what can lose work.
import QtQuick
import Quickshell.Widgets
import qs.theme

HoverTarget {
    id: it
    property string icon: ""
    property string image: ""           // an app's icon instead
    property string label: ""
    property string keys: ""
    property bool checked: false
    property bool danger: false
    property string action: ""          // an icon at the end, shown on hover
    signal acted()
    Accessible.role: Accessible.MenuItem
    Accessible.name: label
    width: parent?.width ?? 0
    height: 34
    radius: Theme.radius.sm
    LIcon { id: ic; visible: it.image === ""; anchors { left: parent.left; leftMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
            icon: it.checked ? "check" : it.icon; size: 18; color: it.danger ? Theme.error : it.checked ? Theme.accent : Theme.textSecondary }
    IconImage { visible: it.image !== ""; anchors.centerIn: ic; implicitSize: 18; source: it.image }
    LText { anchors { left: ic.right; leftMargin: Theme.space.s3; right: end.left; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight; textFormat: Text.PlainText; text: it.label; color: it.danger ? Theme.error : it.checked && it.image !== "" ? Theme.accent : Theme.text }
    Row {
        id: end
        anchors { right: parent.right; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
        LText { visible: it.keys !== ""; role: "caption"; color: Theme.textMuted; text: it.keys }
        HoverTarget {
            id: act
            visible: it.action !== ""
            opacity: it.containsMouse || containsMouse ? 1 : 0
            width: 24; height: 24
            onClicked: it.acted()
            LIcon { anchors.centerIn: parent; icon: it.action; size: 16; color: Theme.textSecondary }
        }
    }
}

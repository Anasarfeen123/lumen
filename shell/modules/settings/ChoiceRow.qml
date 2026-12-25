// One of several: the whole row is the button, and the chosen one is ticked.
import QtQuick
import qs.theme
import qs.components

SetRow {
    id: root
    property bool chosen: false
    signal picked()

    HoverTarget {
        id: hit
        parent: root
        anchors { fill: parent; margins: 4 }
        z: -1
        radius: Theme.radius.sm
        activeFocusOnTab: true
        onClicked: root.picked()
        Keys.onReturnPressed: root.picked()
        Keys.onSpacePressed: root.picked()
        Accessible.role: Accessible.RadioButton
        Accessible.name: root.title
        Accessible.checked: root.chosen
        Rectangle { anchors.fill: parent; radius: parent.radius; visible: hit.activeFocus; color: "transparent"; border.width: 2; border.color: Theme.accent }
    }
    LIcon { icon: "check"; visible: root.chosen; color: Theme.accent }
}

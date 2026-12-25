// On/off switch. Click, Space or Enter toggles; emits toggled(). The owner
// holds the state (`checked` is bound, never set internally).
import QtQuick
import qs.theme
import "ControlLabel.js" as ControlLabel

Item {
    id: root
    property bool checked: false
    property string accessibleLabel: ""
    signal toggled()
    function activate() { if (enabled && visible) toggled(); }

    Accessible.role: Accessible.Switch
    Accessible.name: accessibleLabel || ControlLabel.fromRow(root, "title", "Switch")
    Accessible.description: ControlLabel.fromRow(root, "description", "")
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.focusable: enabled
    Accessible.focused: activeFocus
    Accessible.onPressAction: activate()
    Accessible.onToggleAction: activate()

    implicitWidth: 42
    implicitHeight: 24
    activeFocusOnTab: true
    Keys.onSpacePressed: activate()
    Keys.onReturnPressed: activate()
    Keys.onEnterPressed: activate()
    opacity: enabled ? 1 : 0.4

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Theme.accent : Theme.surfaceHover
        border.width: 1
        border.color: root.activeFocus ? Theme.accent : (root.checked ? "transparent" : Theme.border)
        Behavior on color { ColorAnimation { duration: Theme.motion.micro } }

        Rectangle {
            width: tap.pressed && !Theme.reducedMotion ? 23 : 18; height: 18; radius: height / 2       // stretches towards where it will go
            Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.OutCubic } }
            y: 3
            x: root.checked ? parent.width - width - 3 : 3
            color: root.checked ? Theme.accentInk : Theme.textSecondary
            Behavior on x { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
        }
    }
    Rectangle {
        anchors.fill: parent; anchors.margins: -3; radius: height / 2
        color: "transparent"; border.width: 2; border.color: Theme.accent
        visible: root.activeFocus
    }
    MouseArea { id: tap; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.forceActiveFocus(Qt.MouseFocusReason); root.activate(); } }
}

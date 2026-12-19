// Round quick toggle (control centre): a 52 px disc with an icon, label
// below. On = accent disc, dark icon (the only accent-filled control). Action
// buttons (screenshot, record …) use the same shape with `action: true` so
// they never look "on".
import QtQuick
import qs.theme

Item {
    id: root
    property string icon: ""
    property string label: ""
    property bool active: false
    property bool action: false
    property bool busy: false
    signal toggled()
    signal more()                 // right-click: the tile's options (if it has any)
    property bool hasMore: false
    readonly property bool checked: active && !action
    function activate() { if (enabled && visible && !busy) toggled(); }

    Accessible.role: action ? Accessible.Button : Accessible.CheckBox
    Accessible.name: label
    Accessible.description: busy ? "Working" : hasMore ? "Press the Menu key for more options" : ""
    Accessible.checkable: !action
    Accessible.checked: checked
    Accessible.pressed: area.pressed
    Accessible.focusable: enabled && !busy
    Accessible.focused: activeFocus
    Accessible.onPressAction: activate()
    Accessible.onToggleAction: activate()

    implicitWidth: 76
    implicitHeight: 52 + Theme.space.s2 + 16      // one line of label: rows stay even
    activeFocusOnTab: true
    Keys.onReturnPressed: activate()
    Keys.onEnterPressed: activate()
    Keys.onSpacePressed: activate()
    Keys.onMenuPressed: if (hasMore) more()
    // Arrow keys: the containing grid decides where focus goes (if it can)
    Keys.onPressed: event => {
        const d = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[event.key];
        if (d && typeof parent.moveFocus === "function") { parent.moveFocus(root, d[0], d[1]); event.accepted = true; }
    }

    Rectangle {
        id: disc
        width: 52; height: 52; radius: Theme.radius.md
        anchors.horizontalCenter: parent.horizontalCenter
        // on: a clear accent tint and edge (it read as "slightly lighter grey"); off: quiet
        color: root.active && !root.action ? Theme.withAlpha(Theme.accent, area.containsMouse ? .32 : .26)
             : area.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
        border.width: 1
        border.color: root.active && !root.action ? Theme.withAlpha(Theme.accent, .6) : Theme.border
        scale: !Theme.reducedMotion && area.pressed ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
        Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.OutCubic } }

        // Keyboard focus: a soft accent halo around the disc
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 8; height: width; radius: Theme.radius.md + Theme.space.s1
            color: "transparent"
            border.width: 2
            border.color: Theme.withAlpha(Theme.accent, 0.7)
            opacity: root.activeFocus ? 1 : 0
            scale: root.activeFocus ? 1 : 0.9
            Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
            Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.OutCubic } }
        }
        LIcon {
            anchors.centerIn: parent
            icon: root.icon
            fill: root.active ? 1 : 0
            color: root.active && !root.action ? Theme.accent : Theme.text
            opacity: root.busy ? 0.4 : 1
        }
    }
    Rectangle {      // options: a tiny mark at the disc's corner
        visible: root.hasMore
        width: 6; height: 6; radius: 3
        x: disc.x + disc.width - 8; y: disc.y + disc.height - 8
        color: root.active && !root.action ? Theme.accent : Theme.textMuted
        opacity: 0.7
    }
    LText {
        anchors { top: disc.bottom; topMargin: Theme.space.s2; horizontalCenter: parent.horizontalCenter }
        width: root.width
        horizontalAlignment: Text.AlignHCenter
        role: "panelCaption"
        // the disc says "on"; the label only brightens (green labels everywhere were noise)
        color: root.active && !root.action ? Theme.text : Theme.textSecondary
        text: root.label
        elide: Text.ElideRight
    }
    MouseArea {
        id: area
        anchors.fill: disc
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => {
            root.forceActiveFocus(Qt.MouseFocusReason);
            if (m.button === Qt.LeftButton) root.activate();
            else if (m.button === Qt.RightButton && root.hasMore) root.more();
        }
        pressAndHoldInterval: 450
        onPressAndHold: if (root.hasMore) root.more()
    }
}

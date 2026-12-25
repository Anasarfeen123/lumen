// Pill slider: the fill IS the value (no thumb). Drag, click, scroll, or
// Left/Right when focused. Emits moved(v) for live changes and committed(v)
// on release or a keyboard/accessibility action; the owner holds the value.
import QtQuick
import qs.theme
import "ControlLabel.js" as ControlLabel

Item {
    id: root
    property real value: 0          // 0–1
    property string icon: ""
    property bool dimmed: false     // e.g. muted: fill turns neutral
    property bool quiet: false      // neutral fill: a level is not "on" or "selected", so no accent
    readonly property color onFill: dimmed ? Theme.textMuted : quiet ? Theme.text : Theme.onAccent
    property string accessibleLabel: ""
    property string valueText: ""   // "42%", at the right end; readable over the fill and the track
    readonly property real minimumValue: 0
    readonly property real maximumValue: 1
    property real stepSize: 0.05
    readonly property bool dragging: area.pressed
    signal moved(real v)
    signal committed(real v)
    signal canceled()
    function setValue(v, commit = true) {
        if (!enabled || !visible) return;
        const next = Math.max(minimumValue, Math.min(maximumValue, v));
        moved(next);
        if (commit) committed(next);
    }
    function increase() { setValue(value + stepSize); }
    function decrease() { setValue(value - stepSize); }

    Accessible.role: Accessible.Slider
    Accessible.name: accessibleLabel || ControlLabel.fromRow(root, "title", "Value")
    Accessible.description: ControlLabel.fromRow(root, "description", "")
    Accessible.focusable: enabled
    Accessible.focused: activeFocus
    Accessible.onIncreaseAction: increase()
    Accessible.onDecreaseAction: decrease()

    implicitHeight: 32
    activeFocusOnTab: true
    Keys.onLeftPressed: decrease()
    Keys.onRightPressed: increase()
    Keys.onDownPressed: decrease()
    Keys.onUpPressed: increase()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home) setValue(minimumValue);
        else if (event.key === Qt.Key_End) setValue(maximumValue);
        else return;
        event.accepted = true;
    }
    opacity: enabled ? 1 : 0.4

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Theme.surfaceElevated
        border.width: 1
        border.color: root.activeFocus ? Theme.accent : Theme.border
        clip: true

        Rectangle {
            id: fill
            height: parent.height
            width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, root.value)))
            radius: height / 2
            color: root.quiet ? Theme.withAlpha(Theme.text, root.dimmed ? 0.07 : 0.2) : root.dimmed ? Theme.surfaceHover : Theme.accent
            Behavior on width { enabled: !root.dragging && !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.micro } }
            Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
        }

        LIcon {
            anchors { left: parent.left; leftMargin: (parent.height - width) / 2; verticalCenter: parent.verticalCenter }
            icon: root.icon
            size: Theme.size.iconSmall
            fill: 1
            color: root.onFill
        }

        // The value, drawn twice and cut at the fill's edge: dark where the
        // fill is under it, muted over the track. One colour for the whole
        // label went unreadable whenever the edge crossed it.
        Item {
            visible: root.valueText !== ""
            anchors { top: parent.top; bottom: parent.bottom; left: fill.right }
            width: Math.max(0, parent.width - fill.width)
            clip: true
            ValueLabel { x: track.width - width - Theme.space.s3 - parent.x; color: Theme.textSecondary }
        }
        Item {
            visible: root.valueText !== ""
            anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
            width: fill.width
            clip: true
            ValueLabel { x: track.width - width - Theme.space.s3; color: root.onFill }
        }
    }
    component ValueLabel: LText {
        anchors.verticalCenter: parent.verticalCenter
        role: "panelCaption"
        text: root.valueText
    }

    MouseArea {
        id: area
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function set(x) { if (width > 0) root.setValue(x / width, false); }
        onPressed: mouse => { root.forceActiveFocus(Qt.MouseFocusReason); set(mouse.x); }
        onPositionChanged: mouse => { if (pressed) set(mouse.x); }
        onReleased: mouse => { if (width > 0) root.committed(Math.max(0, Math.min(1, mouse.x / width))); }
        onCanceled: root.canceled()
        onWheel: wheel => { if (wheel.angleDelta.y > 0) root.increase(); else if (wheel.angleDelta.y < 0) root.decrease(); }
    }
    Rectangle {
        anchors.fill: parent; anchors.margins: -3; radius: height / 2
        color: "transparent"; border.width: 2; border.color: Theme.accent
        visible: root.activeFocus
    }
}

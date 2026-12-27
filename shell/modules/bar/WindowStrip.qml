// The Ribbon's window strip: this workspace's windows as app icons, right
// after the focused app's name. The focused one wears a small accent bar.
//   scroll: that app's volume
//   click: focus · right-click: its menu · middle-click: close · hover: Peek (live preview + stats)
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services

Row {
    id: root
    required property var monitor
    required property var peek                  // Peek popup
    required property var barWindow
    property bool shown: false

    readonly property var windows: (monitor?.activeWorkspace?.toplevels?.values ?? [])
        .slice().sort((a, b) => ((a.lastIpcObject?.at?.[0] ?? 0) - (b.lastIpcObject?.at?.[0] ?? 0)))
    readonly property var focused: Hyprland.activeToplevel

    spacing: 2
    height: Theme.barHeight
    // Worth showing only with two or more windows (one is already named by the app menu)
    opacity: shown && windows.length > 1 ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
    // a new window's icon pops in, the rest make room
    add: Transition { NumberAnimation { properties: "scale,opacity"; from: 0; to: 1; duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
    move: Transition {
        NumberAnimation { properties: "x"; duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        NumberAnimation { properties: "scale,opacity"; to: 1; duration: Theme.motion.micro }       // moved before it had finished popping in
    }

    Timer { id: menuSoon; interval: 140; onTriggered: AppMenuState.toggleRequested() }
    Rectangle { width: 1; height: 14; color: Theme.border; anchors.verticalCenter: parent.verticalCenter }
    Item { width: Theme.space.s1; height: 1 }

    Repeater {
        model: ScriptModel { values: root.windows }       // keeps the others when one opens or closes
        delegate: MouseArea {
            id: slot
            required property var modelData
            readonly property var ipc: modelData.lastIpcObject ?? ({})
            readonly property string cls: ipc.class || modelData.wayland?.appId || ""
            readonly property var entry: cls ? DesktopEntries.heuristicLookup(cls) : null
            readonly property bool isFocused: root.focused === modelData
            width: 30; height: Theme.barHeight
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: m => {
                const addr = ipc.address ?? ("0x" + modelData.address);
                Hyprland.dispatch(m.button === Qt.MiddleButton ? `hl.dsp.window.close({ window = "address:${addr}" })`
                                                               : `hl.dsp.focus({ window = "address:${addr}" })`);
                // the menu is the focused app's: it opens once this one is
                if (m.button === Qt.RightButton) { root.peek.leave(); menuSoon.restart(); }
            }
            readonly property var sound: Audio.groupFor(cls, entry?.name, ipc.pid)
            ScrollSteps { id: appVolume; onStep: dir => Audio.nudgeApp(slot.sound, dir * 0.05, slot.entry?.name) }
            onWheel: w => appVolume.feed(w.angleDelta.y)
            onContainsMouseChanged: {
                if (containsMouse) root.peek.peek([modelData], "", mapToItem(root.barWindow.contentItem, width / 2, 0).x);
                else root.peek.leave();
            }

            Rectangle {
                anchors.centerIn: parent
                width: 26; height: 26; radius: Theme.radius.xs
                color: slot.containsMouse ? Theme.surfaceHover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
            }
            IconImage {
                anchors.centerIn: parent
                width: 18; height: 18
                source: slot.entry ? Apps.iconFor(slot.entry) : Quickshell.iconPath("application-x-executable")
                scale: slot.pressed ? 0.9 : slot.containsMouse ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.OutCubic } }
                opacity: slot.isFocused || slot.containsMouse ? 1 : 0.7
                Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
            }
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                width: slot.isFocused ? 12 : 0; height: 3; radius: 1.5
                color: Theme.accent
                opacity: slot.isFocused ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                Behavior on width { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            }
        }
    }
}

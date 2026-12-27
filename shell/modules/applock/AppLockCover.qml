// A locked app (services/AppLock.qml): a solid card exactly over its window until
// it's you. The one in front takes the keyboard, so nothing reaches the app behind.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property var windows: Lock.locked ? [] : AppLock.covered.filter(t => t.monitor === monitor)
    readonly property bool asking: windows.includes(AppLock.front)
    visible: windows.length > 0
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-applock"
    WlrLayershell.layer: WlrLayer.Overlay
    // Search, the switcher and menus still get their keys
    WlrLayershell.keyboardFocus: asking && !SurfaceState.active && !Overview.open && !Switcher.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { regions: covers.instances }
    Variants { id: covers; model: cards.count ? win.windows.map((t, i) => i) : []
               Region { required property var modelData; item: cards.itemAt(modelData) } }

    Repeater {
        id: cards
        model: ScriptModel { values: win.windows }
        Rectangle {
            id: card
            required property var modelData
            readonly property var o: modelData.lastIpcObject ?? ({})
            readonly property string cls: AppLock.classOf(modelData)
            readonly property bool front: AppLock.front === modelData
            readonly property var entry: cls ? Apps.entryFor(cls) : null
            readonly property string name: entry?.name || cls
            // No place known yet: all of the screen
            x: o.at ? o.at[0] - win.screen.x - 2 : 0
            y: o.at ? o.at[1] - win.screen.y - 2 : 0
            width: o.size ? o.size[0] + 4 : win.width
            height: o.size ? o.size[1] + 4 : win.height
            radius: o.fullscreen ? 0 : Theme.radius.md
            color: Theme.bg
            border.width: 1; border.color: Theme.border

            function look() { if (front) Verify.face(() => AppLock.openUp(cls)); }
            onFrontChanged: if (front) begin(); else Verify.stop()
            Component.onCompleted: if (front) begin()
            Component.onDestruction: if (front) Verify.stop()
            function begin() { field.input.forceActiveFocus(); if (Verify.byItself) look(); }

            MouseArea { anchors.fill: parent; onClicked: card.front ? field.input.forceActiveFocus() : Hypr.focusWindow(card.o.address) }
            Column {
                anchors.centerIn: parent
                spacing: Theme.space.s3
                width: Math.min(260, card.width - 24)
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 76; height: 76
                    IconImage { anchors.centerIn: parent; implicitSize: 48; source: card.entry ? Apps.iconFor(card.entry) : Quickshell.iconPath("application-x-executable") }
                    Rectangle {
                        anchors.fill: parent; radius: width / 2; color: "transparent"
                        border.width: 2; border.color: Theme.accent
                        opacity: card.front && Verify.state === "looking" ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
                        SequentialAnimation on scale {
                            running: card.front && Verify.state === "looking" && !Theme.reducedMotion; loops: Animation.Infinite; alwaysRunToEnd: true
                            NumberAnimation { to: 1.08; duration: 520; easing.type: Easing.InOutSine } NumberAnimation { to: 1; duration: 520; easing.type: Easing.InOutSine }
                        }
                    }
                }
                LText { width: parent.width; horizontalAlignment: Text.AlignHCenter; role: "heading"; elide: Text.ElideRight; text: card.name + " is locked" }
                LField {
                    id: field
                    visible: card.front && card.height > 220
                    width: parent.width
                    icon: "lock"; placeholder: "Your password"
                    input.echoMode: TextInput.Password
                    input.inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    onAccepted: t => Verify.password(t, () => AppLock.openUp(card.cls))
                }
                HoverTarget {
                    visible: card.front && Verify.faceReady
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: again.implicitWidth + 24; height: 32
                    onClicked: card.look()
                    Row { id: again; anchors.centerIn: parent; spacing: 6
                          LIcon { icon: "face"; size: 16; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                          LText { text: Verify.state === "looking" ? "Looking for you…" : "Use Face ID"; color: Theme.textSecondary } }
                }
                LText { visible: card.front && text !== ""; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; role: "caption"; color: Theme.error; text: Verify.message }
            }
        }
    }
}

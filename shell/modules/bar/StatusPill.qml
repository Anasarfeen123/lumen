// Right-hand status pill. Shows only what is useful right now (DESIGN.md §0):
//   Claude and Codex       while one works or wants you (AgentsPill.qml)
//   Wi-Fi                  always (it's the one you glance at)
//   Bluetooth              only while a device is connected
//   Speaker muted          only while muted (the mic: only on a call)
//   Battery                a small battery with the number in it, coloured only when low/charging
//   Unread notifications  a bell (click it: the notification centre; elsewhere: controls)
//   Caps Lock              a small "A" badge, only while it's on
// Rest the pointer on it and it says a little more: the network's name, the
// connected device, the time left. Scroll adjusts volume. Click opens the sidebar.
import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

GlassSurface {
    id: root
    required property var window

    implicitWidth: row.implicitWidth + Theme.space.s2 * 2
    implicitHeight: Theme.barHeight
    Behavior on implicitWidth { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 0

        AgentsPill { id: agents; window: root.window; anchors.verticalCenter: parent.verticalCenter }
        Tray { id: tray; window: root.window; anchors.verticalCenter: parent.verticalCenter }

        // Hairline between app tray and system status
        Rectangle {
            visible: tray.visible || agents.visible
            width: 1; height: 14
            color: Theme.border
            anchors.verticalCenter: parent.verticalCenter
        }

        HoverTarget {
            id: sys
            width: sysRow.implicitWidth + Theme.space.s3 * 2
            height: Theme.barHeight - Theme.space.s2
            anchors.verticalCenter: parent.verticalCenter
            onClicked: Sidebar.toggle(Notifications.count > 0 && mouseX < sysRow.x + bell.x + bell.width + Theme.space.s1 ? "notifications" : "controls")
            onWheel: wheel => volSteps.feed(wheel.angleDelta.y)
            // a moment's rest, so passing over it doesn't make the bar move
            property bool telling: false
            onContainsMouseChanged: if (!containsMouse) telling = false
            Timer { running: sys.containsMouse && !sys.telling; interval: 350; onTriggered: sys.telling = true }
            component More: Item {
                property string text: ""
                readonly property bool on: sys.telling && text !== ""
                anchors.verticalCenter: parent?.verticalCenter
                width: on ? Math.min(moreText.implicitWidth, 130) : 0
                height: 18
                visible: width > 0
                clip: true
                opacity: on ? 1 : 0
                Behavior on width { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
                LText { id: moreText; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 130); elide: Text.ElideRight; role: "barCaption"; color: Theme.textSecondary; textFormat: Text.PlainText; text: parent.text }
            }
            ScrollSteps { id: volSteps; cooldown: 60; onStep: dir => Audio.nudge(dir > 0 ? 0.05 : -0.05) }

            Row {
                id: sysRow
                anchors.centerIn: parent
                spacing: Theme.space.s2

                // Caps Lock left on: a small badge until it's off again
                Rectangle {
                    visible: Keyboard.caps
                    width: capsT.implicitWidth + 8; height: 16; radius: Theme.radius.xs
                    color: Theme.withAlpha(Theme.accent, 0.2)
                    border.width: 1; border.color: Theme.withAlpha(Theme.accent, 0.55)
                    anchors.verticalCenter: parent.verticalCenter
                    LText { id: capsT; anchors.centerIn: parent; role: "caption"; font.weight: Font.Bold; color: Theme.accent; text: "A" }
                }
                LIcon {
                    id: bell
                    visible: Notifications.count > 0
                    icon: Notifications.dnd ? "notifications_off" : "notifications"
                    size: Theme.size.iconSmall; fill: 1
                    color: Notifications.dnd ? Theme.textMuted : Theme.accent
                    // a new one rings it, once
                    transformOrigin: Item.Top
                    property int seen: Notifications.count
                    readonly property int now: Notifications.count
                    onNowChanged: { if (now > seen && !Notifications.dnd && !Theme.reducedMotion) ring.restart(); seen = now; }
                    SequentialAnimation {
                        id: ring
                        NumberAnimation { target: bell; property: "rotation"; to: 16; duration: 90; easing.type: Easing.OutQuad }
                        NumberAnimation { target: bell; property: "rotation"; to: -13; duration: 130; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: bell; property: "rotation"; to: 8; duration: 120; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: bell; property: "rotation"; to: 0; duration: 160; easing.type: Easing.OutQuad }
                    }
                }
                LIcon {
                    icon: Network.icon
                    size: Theme.size.iconSmall
                    color: Network.connected ? Theme.textSecondary : Theme.textMuted
                }
                More { text: Network.ssid }
                LIcon {
                    visible: Bluetooth.hasConnection
                    icon: Bluetooth.icon
                    size: Theme.size.iconSmall
                }
                More { text: Bluetooth.primary?.name ?? "" }
                LIcon {
                    visible: Audio.ready && Audio.muted
                    icon: "volume_off"
                    size: Theme.size.iconSmall
                    color: Theme.textMuted
                }
                LIcon {
                    visible: Audio.micMuted && (Meeting.live || Meeting.onAir)
                    icon: "mic_off"
                    size: Theme.size.iconSmall
                    color: Theme.textMuted
                }
                More {
                    text: !Battery.available ? "" : Battery.charging ? Battery.formatDuration(Battery.timeToFull) + " to full"
                        : Battery.pluggedIn || Battery.forecastText === "" ? "" : Battery.forecastText + " left"
                }
                // The battery: its level fills the shape, the number sits in it
                Item {
                    id: batt
                    visible: Battery.available
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property color tone: Battery.critical ? Theme.error : Battery.low ? Theme.warning
                                                : Battery.charging ? Theme.success : Theme.text
                    readonly property bool plain: tone === Theme.text
                    width: cell.width + 3; height: 16
                    ClippingRectangle {
                        id: cell
                        width: battRow.implicitWidth + 12; height: parent.height
                        radius: 5
                        color: Theme.withAlpha(batt.tone, 0.16)
                        Behavior on width { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }
                        Rectangle {
                            height: parent.height
                            width: parent.width * Math.max(0, Math.min(1, Battery.percentage))
                            color: Theme.withAlpha(batt.tone, batt.plain ? 0.24 : 0.4)
                            Behavior on width { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                        }
                        Row {
                            id: battRow
                            anchors.centerIn: parent
                            LIcon { visible: Battery.charging; icon: "bolt"; size: 12; fill: 1; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
                            LText { role: "caption"; font.weight: Font.Bold; font.letterSpacing: 0; text: Math.round(Battery.percentage * 100); anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    Rectangle { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 2; height: 6; radius: 1; color: Theme.withAlpha(batt.tone, 0.45) }
                }
            }
        }
    }
}

// idle — the island at rest, with a little life in it:
//
//   ( ◉ )  23:45  · Fri 26  ⓘ     ◉ = context: spinning album-art vinyl while
//                                     music plays · bolt when charging ·
//                                     moon when Do Not Disturb is on
//                                 ⓘ = a glance: a small confirmation, for a moment
//
// The clock rolls its digits when the minute changes (RollingClock). While
// music plays, the island's background also carries the album-tinted
// equalizer (Spectrum, placed by IslandWindow).
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    implicitWidth: row.implicitWidth
    implicitHeight: Theme.island.height

    SystemClock { id: clock; precision: SystemClock.Minutes }

    readonly property string context: Media.playing ? "music"
                                     : Notifications.dnd ? "dnd"
                                     : (Battery.available && Battery.charging) ? "charging" : ""

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.space.s2

        // Context glyph (only when there is something to say)
        Item {
            width: root.context !== "" ? 20 : 0
            height: 20
            anchors.verticalCenter: parent.verticalCenter
            visible: width > 0
            Behavior on width { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }

            // Vinyl: the album art as a slowly turning disc
            Art {
                id: vinyl
                anchors.centerIn: parent
                size: 20
                radius: Theme.radius.sm
                source: Media.artUrl
                visible: root.context === "music"
                RotationAnimation on rotation {
                    running: vinyl.visible && !Theme.reducedMotion
                    from: 0; to: 360; duration: 6000; loops: Animation.Infinite
                }
                Rectangle { anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: Theme.bg }
            }
            LIcon {
                anchors.centerIn: parent
                visible: root.context === "charging"
                icon: "bolt"; fill: 1; size: 16; color: Theme.success
            }
            LIcon {
                anchors.centerIn: parent
                visible: root.context === "dnd"
                icon: "bedtime"; fill: 1; size: 15; color: Theme.textSecondary
            }
        }

        RollingClock {
            anchors.verticalCenter: parent.verticalCenter
            style: Persist.data.islandClock ?? "roll"
            pixelSize: Theme.size.clock
            weight: Theme.weight.clock
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: Persist.data.islandDate
            width: 1; height: Theme.space.s3
            color: Theme.borderStrong
        }

        LText {
            role: "barCaption"
            anchors.verticalCenter: parent.verticalCenter
            visible: Persist.data.islandDate
            text: Qt.formatDateTime(clock.date, "ddd d")
            color: Theme.textSecondary
        }

        // A glance (Island.system): a small confirmation as an icon for a
        // moment, instead of a card. Hover the island to read it.
        Item {
            id: glanceSlot
            readonly property var g: Island.glance
            anchors.verticalCenter: parent.verticalCenter
            width: g ? 18 : 0
            height: 18
            visible: width > 0
            Behavior on width { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            onGChanged: if (g && !Theme.reducedMotion) glancePop.restart()
            LIcon {
                id: glanceIcon
                anchors.centerIn: parent
                visible: glanceSlot.g !== null
                icon: glanceSlot.g?.icon ?? ""
                fill: 1; size: 16
                color: glanceSlot.g?.tone === "success" ? Theme.success : Theme.accent
            }
            SequentialAnimation {
                id: glancePop
                NumberAnimation { target: glanceIcon; property: "scale"; from: 0.4; to: 1.15; duration: Theme.motion.micro; easing.type: Easing.OutCubic }
                NumberAnimation { target: glanceIcon; property: "scale"; to: 1; duration: Theme.motion.micro }
            }
        }

    }
}
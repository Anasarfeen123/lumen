// critical — battery ≤ 5 % on battery. Stays until plugged in or dismissed.
import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    readonly property bool fits: true
    implicitWidth: tile.width + words.implicitWidth + btn.width + Theme.space.s3 + Theme.space.s6
    implicitHeight: 40

    Rectangle {
        id: tile
        width: 40; height: 40; radius: Theme.radius.sm
        color: Theme.withAlpha(Theme.error, 0.16)
        LIcon { anchors.centerIn: parent; icon: "battery_alert"; size: 22; fill: 1; color: Theme.error }
    }
    Column {
        id: words
        anchors { left: tile.right; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
        LText { role: "heading"; text: "Plug in now" }
        LText { role: "body"; color: Theme.textSecondary; text: Math.round(Battery.percentage * 100) + "% battery left" }
    }
    CardButton { id: btn; label: "Dismiss"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } onClicked: Island.dismiss() }
}

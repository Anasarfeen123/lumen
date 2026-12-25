// idle + hover — the date, the weather, battery time when unplugged, and
// what's next (your class, an exam, else the next thing today).
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    // the room the island gives a peek (IslandWindow: up to the expanded width);
    // the class line takes what's left after the date and time, and elides
    readonly property real maxW: Theme.island.expandedWidth - 2 * Theme.space.s4
    implicitWidth: Math.min(row.implicitWidth, maxW)
    implicitHeight: Theme.island.height

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.space.s2

        // The glance showing a moment ago, in words
        Row {
            visible: Island.glance !== null
            spacing: 5
            LIcon { icon: Island.glance?.icon ?? ""; fill: 1; size: 15; color: Island.glance?.tone === "success" ? Theme.success : Theme.accent; anchors.verticalCenter: parent.verticalCenter }
            LText { role: "bodyStrong"; text: Island.glance?.title ?? ""; width: Math.min(implicitWidth, 220); elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter }
            LText { visible: text !== ""; role: "body"; color: Theme.textMuted; text: Island.glance?.detail ?? ""; width: Math.min(implicitWidth, 200); elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter }
            LText { role: "body"; color: Theme.textMuted; text: "·"; anchors.verticalCenter: parent.verticalCenter }
        }
        LText { id: timeT; role: "bodyStrong"; text: Qt.formatDateTime(clock.date, Theme.timeFormatFull) }
        LText { id: dateT; role: "body"; color: Theme.textSecondary; text: Qt.formatDateTime(clock.date, "ddd d MMM") }
        LText { visible: Weather.ready; role: "body"; color: Theme.textMuted; text: Weather.ready ? "· " + Math.round(Weather.now.temp) + "°" : "" }
        LText {
            visible: Battery.available && !Battery.pluggedIn && text !== ""
            role: "body"
            color: Theme.textMuted
            text: Battery.formatDuration(Battery.timeToEmpty) ? "· " + Battery.formatDuration(Battery.timeToEmpty) + " left" : ""
        }
        // The next event today, unless a class comes first
        Row {
            readonly property var ev: (Planner.upcoming ?? []).find(e => !e.allDay && e.when > clock.date.getTime() && e.when - clock.date.getTime() < 12 * 3600000) ?? null
            visible: ev !== null && Island.glance === null && !(Amazecc.cfg.enabled && Amazecc.cfg.islandNext && (Amazecc.current ?? Amazecc.next))
            spacing: 5
            LText { role: "body"; color: Theme.textMuted; text: "·"; anchors.verticalCenter: parent.verticalCenter }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "body"; color: Theme.textSecondary; textFormat: Text.PlainText
                    width: Math.min(implicitWidth, 150); elide: Text.ElideRight; text: parent.ev?.title ?? "" }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "body"; color: Theme.textMuted
                    text: parent.ev ? Qt.formatTime(new Date(parent.ev.when), Theme.timeFormatFull) : "" }
        }
        // An exam within the week (AmazeCC)
        Row {
            visible: Amazecc.cfg.enabled && Amazecc.cfg.islandNext && Amazecc.examCountdown !== "" && !(Amazecc.current ?? Amazecc.next)
            spacing: 5
            LText { role: "body"; color: Theme.textMuted; text: "·"; anchors.verticalCenter: parent.verticalCenter }
            LIcon { icon: "edit_note"; size: 15; color: Theme.warning; anchors.verticalCenter: parent.verticalCenter }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "body"; color: Theme.textSecondary
                    width: Math.min(implicitWidth, 300); elide: Text.ElideRight; text: Amazecc.examCountdown }
        }
        // Your class (AmazeCC): the one you're in, else the next today
        Row {
            readonly property var cls: Amazecc.current ?? Amazecc.next
            visible: Amazecc.cfg.enabled && Amazecc.cfg.islandNext && cls !== null
            spacing: 5
            LText { role: "body"; color: Theme.textMuted; text: "·"; anchors.verticalCenter: parent.verticalCenter }
            LIcon { icon: parent.cls?.kind === "lab" ? "science" : "school"; size: 15; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
            LText {
                anchors.verticalCenter: parent.verticalCenter
                role: "body"; color: Theme.textSecondary
                // what's left of the island once the date, time, "·" and icon are in
                // the course and room give way first; when it starts always shows
                width: Math.max(50, Math.min(implicitWidth, root.maxW - dateT.width - timeT.width - whenT.implicitWidth - 4 * row.spacing - 30)); elide: Text.ElideRight
                text: !parent.cls ? "" : parent.cls.title + (parent.cls.venue ? " · " + parent.cls.venue : "")
            }
            LText {
                id: whenT
                anchors.verticalCenter: parent.verticalCenter
                role: "body"; color: Theme.textMuted
                text: !parent.cls ? "" : "· " + (Amazecc.isCurrent(parent.cls) ? "till " + Amazecc.clockLabel(parent.cls.end) : Amazecc.inLabel(parent.cls.start))
            }
        }
    }
}

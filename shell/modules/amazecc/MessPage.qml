import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

AppPage {
    id: page
    title: "Mess menu"
    SystemClock { id: clock; precision: SystemClock.Minutes }
    property int dayOffset: 0
    readonly property date day: new Date(clock.date.getFullYear(),clock.date.getMonth(),clock.date.getDate()+dayOffset)
    readonly property var schedule: Amazecc.campusData.mess ?? ({})
    readonly property var menu: (schedule.rows ?? []).find(r=>String(r.Day).toLowerCase() === Qt.formatDate(day,"dddd").toLowerCase()) ?? ({})
    property bool editing: !Amazecc.campusProfile.gender || !Amazecc.campusProfile.mess
    headerRight: [
        CollegeButton { text: "Hostel & mess"; selected: page.editing; onActivated: page.editing = !page.editing },
        CollegeButton { text: Amazecc.campusSyncing ? "Refreshing…" : "Refresh"; enabled: !Amazecc.campusSyncing; onActivated: Amazecc.refreshCampus() }
    ]
    Component.onCompleted: if (!Amazecc.campusData.updated) Amazecc.refreshCampus()
    CampusProfile { visible: page.editing; width: parent.width }
    Row {
        spacing: Theme.space.s1
        IconButton { icon: "chevron_left"; anchors.verticalCenter: parent.verticalCenter; onActivated: page.dayOffset-- }
        IconButton { icon: "chevron_right"; anchors.verticalCenter: parent.verticalCenter; onActivated: page.dayOffset++ }
        LText { leftPadding: Theme.space.s2; anchors.verticalCenter: parent.verticalCenter; role: "title"; text: page.dayOffset === 0 ? "Today" : page.dayOffset === 1 ? "Tomorrow" : Qt.formatDate(page.day, "dddd, d MMMM") }
        LText { leftPadding: Theme.space.s2; anchors.verticalCenter: parent.verticalCenter; color: Theme.textSecondary
                text: ["Week " + Math.min(4, Math.ceil(page.day.getDate() / 7)), Amazecc.campusProfile.mess].filter(x => x).join(" · ") }
        Item { width: Theme.space.s2; height: 1 }
        CollegeButton { visible: page.dayOffset !== 0; text: "Back to today"; anchors.verticalCenter: parent.verticalCenter; onActivated: page.dayOffset = 0 }
    }
    Grid {
        width: parent.width; columns: width < 650 ? 1 : 2; spacing: Theme.space.s6
        Repeater {
            model: [{id:"Breakfast",icon:"bakery_dining"},{id:"Lunch",icon:"lunch_dining"},{id:"Snacks",icon:"local_cafe"},{id:"Dinner",icon:"dinner_dining"}]
            Card {
                required property var modelData
                width: (parent.width-parent.spacing*(parent.columns-1))/parent.columns
                title: modelData.id; icon: modelData.icon
                LText { width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.25; color: page.menu[modelData.id] ? Theme.text : Theme.textMuted; text: page.menu[modelData.id] || "No menu published." }
            }
        }
    }
    ScheduleSource { schedule: page.schedule }
}

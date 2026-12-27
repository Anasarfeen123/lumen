// A month at a glance, in the planner.
//   ‹ › step months · the title returns to today · weekends are quieter
//   dots: what's on that day · click a day: its events below
//   today: accent pill · weeks start on Monday
import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    required property date today
    property int shift: 0                     // months away from today
    readonly property date shown: new Date(today.getFullYear(), today.getMonth() + shift, 1)
    readonly property int year: shown.getFullYear()
    readonly property int month: shown.getMonth()
    readonly property int offset: (new Date(year, month, 1).getDay() + 6) % 7
    readonly property int days: new Date(year, month + 1, 0).getDate()
    readonly property bool thisMonth: shift === 0
    readonly property var picked: Planner.picked
    // how much is on each day of the month shown
    readonly property var busy: {
        Planner.events; Accounts.events; Amazecc.agenda;
        const out = [];
        if (visible) for (let d = 1; d <= days; d++) out[d] = Planner.onDay(new Date(year, month, d)).length;
        return out;
    }
    readonly property real cellW: (width) / 7

    implicitHeight: col.implicitHeight

    Connections { target: Planner; function onOpenChanged() { if (Planner.open) { root.shift = 0; Planner.picked = null; } } }

    Column {
        id: col
        width: parent.width
        spacing: Theme.space.s1

        Item {
            width: parent.width; height: 28
            HoverTarget {
                anchors.verticalCenter: parent.verticalCenter
                x: -Theme.space.s2; width: title.implicitWidth + Theme.space.s2 * 2; height: 28
                onClicked: { root.shift = 0; Planner.picked = null; }
                LText { id: title; anchors.centerIn: parent; role: "panelHeading"
                        text: Qt.formatDate(root.shown, root.year === root.today.getFullYear() ? "MMMM" : "MMMM yyyy") }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                HoverTarget { width: 28; height: 28; onClicked: root.shift--
                              LIcon { anchors.centerIn: parent; icon: "chevron_left"; size: 18; color: Theme.textSecondary } }
                HoverTarget { width: 28; height: 28; onClicked: root.shift++
                              LIcon { anchors.centerIn: parent; icon: "chevron_right"; size: 18; color: Theme.textSecondary } }
            }
        }

        Row {
            Repeater {
                model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                delegate: LText {
                    required property string modelData
                    required property int index
                    width: root.cellW; height: 18
                    horizontalAlignment: Text.AlignHCenter
                    role: "panelCaption"
                    color: index >= 5 ? Theme.withAlpha(Theme.textMuted, 0.7) : Theme.textMuted
                    text: modelData
                }
            }
        }

        Grid {
            columns: 7
            Repeater {
                model: Math.ceil((root.offset + root.days) / 7) * 7   // only the weeks this month needs
                delegate: Item {
                    required property int index
                    readonly property int day: index - root.offset + 1
                    readonly property bool inMonth: day >= 1 && day <= root.days
                    readonly property bool isToday: root.thisMonth && day === root.today.getDate()
                    readonly property bool weekend: index % 7 >= 5
                    readonly property bool chosen: inMonth && !!root.picked && root.picked.getDate() === day && root.picked.getMonth() === root.month && root.picked.getFullYear() === root.year
                    width: root.cellW; height: 32
                    MouseArea { id: cellMouse; anchors.fill: parent; enabled: parent.inMonth; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                Accessible.role: Accessible.Button; Accessible.name: parent.day + ""
                                onClicked: Planner.picked = parent.chosen ? null : new Date(root.year, root.month, parent.day) }
                    Rectangle { anchors.centerIn: parent; width: 32; height: 28; radius: Theme.radius.sm; visible: parent.inMonth && (parent.chosen || cellMouse.containsMouse)
                                color: parent.chosen ? Theme.withAlpha(Theme.accent, 0.16) : Theme.surfaceHover; border.width: parent.chosen ? 1 : 0; border.color: Theme.withAlpha(Theme.accent, 0.6) }
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 }
                        spacing: 2; visible: parent.inMonth
                        Repeater { model: Math.min(3, root.busy[day] ?? 0); Rectangle { width: 4; height: 4; radius: 2; color: Theme.accent } }
                    }
                    Rectangle {
                        anchors { centerIn: parent; verticalCenterOffset: -2 }
                        width: 28; height: 20; radius: height / 2
                        visible: parent.isToday
                        color: Theme.accent
                    }
                    LText {
                        anchors { centerIn: parent; verticalCenterOffset: -2 }
                        visible: parent.inMonth
                        role: parent.isToday ? "bodyStrong" : "body"
                        color: parent.isToday ? Theme.accentInk : parent.weekend ? Theme.textMuted : Theme.textSecondary
                        text: parent.day
                    }
                }
            }
        }
    }
}

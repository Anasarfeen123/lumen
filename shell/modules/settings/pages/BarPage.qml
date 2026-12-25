// Bar & Island: what the island shows, hot corners.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services
import ".."

Page {

    Group {
        title: "Island"
        SetRow {
            visible: Quickshell.screens.length > 1
            icon: "desktop_windows"
            title: "Show messages on"
            LDropdown {
                options: [{ id: "focused", label: "The screen you're using" }, { id: "all", label: "Every screen" }]
                    .concat(Quickshell.screens.map(s => ({ id: s.name, label: s.model ? s.model + " (" + s.name + ")" : s.name })))
                current: options.some(o => o.id === Persist.data.islandScreen) ? Persist.data.islandScreen : "focused"
                onPicked: id => Persist.data.islandScreen = id
            }
        }
        SetRow {
            icon: "calendar_today"
            title: "Show the date"
            description: "Short date next to the clock"
            LSwitch { checked: Persist.data.islandDate; onToggled: Persist.data.islandDate = !checked }
        }
        SetRow {
            icon: "apps"
            title: "App icons on workspaces"
            description: "Each workspace in the bar shows its app's icon; off: simple dots"
            LSwitch { checked: Persist.data.workspaceIcons ?? true; onToggled: Persist.data.workspaceIcons = !checked }
        }
        SetRow {
            icon: "rounded_corner"
            title: "Rounded screen corners"
            description: "The screen's corners drawn round, like a phone's display"
            LSwitch { checked: Persist.data.screenCorners ?? false; onToggled: Persist.data.screenCorners = !checked }
        }
        SetRow {
            icon: "monitor_heart"
            title: "System stats in the bar"
            description: "When strained: only if the computer is struggling"
            Segmented {
                width: 320
                options: [{ id: "busy", label: "When strained" }, { id: "always", label: "Always" }, { id: "never", label: "Never" }]
                current: Persist.data.barVitals ?? "busy"
                onPicked: id => Persist.data.barVitals = id
            }
        }
        SetRow {
            icon: "picture_in_picture"
            title: "Video follows you"
            description: "A playing video follows you to other workspaces. Ctrl+Super+P does it by hand."
            LSwitch { checked: Persist.data.pipAuto ?? true; onToggled: Persist.data.pipAuto = !checked }
        }
        SetRow {
            icon: "view_carousel"
            title: "Announce workspace changes"
            description: "Briefly shows the workspace name when you switch"
            LSwitch { checked: Persist.data.islandWorkspace; onToggled: Persist.data.islandWorkspace = !checked }
        }
        SetRow {
            icon: "schedule"
            title: "Island clock"
            Segmented {
                width: 220
                options: [{ id: "roll", label: "Roll" }, { id: "flip", label: "Flip" }]
                current: Persist.data.islandClock ?? "roll"
                onPicked: id => Persist.data.islandClock = id
            }
        }
        SetRow {
            icon: "swipe_vertical"
            title: "Scroll on the island"
            description: Persist.data.islandScroll === "volume" ? "" : "The last hour. Volume scrolls on the status icons."
            Segmented {
                width: 220
                options: [{ id: "timeline", label: "Timeline" }, { id: "volume", label: "Volume" }]
                current: Persist.data.islandScroll ?? "timeline"
                onPicked: id => Persist.data.islandScroll = id
            }
        }
    }

    Group {
        title: "Hot corners"
        SetRow {
            icon: "north_west"
            title: "Top-left: Overview & search"
            description: "Push the pointer into the corner and pause"
            LSwitch { checked: Persist.data.hotCornerLeft; onToggled: Persist.data.hotCornerLeft = !checked }
        }
        SetRow {
            icon: "north_east"
            title: "Top-right: Control centre"
            LSwitch { checked: Persist.data.hotCornerRight; onToggled: Persist.data.hotCornerRight = !checked }
        }
    }

    Group {
        title: "Control centre"
        SetRow {
            icon: "toggle_on"
            title: "Quick toggles"
            description: QuickToggles.chosen.length + " of " + QuickToggles.limit
        }
        Flow {
            width: parent.width
            spacing: Theme.space.s2
            leftPadding: 52; rightPadding: Theme.space.s4; bottomPadding: Theme.space.s4
            Repeater {
                // a fixed order: pills must not move under the pointer as you pick
                model: Object.keys(QuickToggles.all).filter(id => QuickToggles.isAvailable(id))
                HoverTarget {
                    id: pill
                    required property string modelData
                    readonly property bool on: QuickToggles.chosen.includes(modelData)
                    width: pillRow.implicitWidth + Theme.space.s3 * 2; height: 34
                    enabled: on || QuickToggles.chosen.length < QuickToggles.limit
                    opacity: enabled ? 1 : 0.45
                    activeFocusOnTab: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: QuickToggles.all[modelData].name
                    Accessible.checked: on
                    function flip() { if (enabled) QuickToggles.choose(modelData, !on); }
                    onClicked: flip()
                    Keys.onReturnPressed: flip()
                    Keys.onSpacePressed: flip()
                    Rectangle { anchors.fill: parent; radius: height / 2; z: -1
                                color: pill.on ? Theme.withAlpha(Theme.accent, 0.18) : "transparent"
                                border.width: 1; border.color: pill.activeFocus ? Theme.accent : pill.on ? Theme.withAlpha(Theme.accent, 0.5) : Theme.border }
                    Row { id: pillRow; anchors.centerIn: parent; spacing: 6
                          LIcon { icon: QuickToggles.all[pill.modelData].glyph; size: 16; color: pill.on ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                          LText { text: QuickToggles.all[pill.modelData].name; anchors.verticalCenter: parent.verticalCenter } }
                }
            }
        }
    }
}

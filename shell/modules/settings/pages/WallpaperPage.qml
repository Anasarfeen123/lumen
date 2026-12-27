// Wallpaper: current picture, picker, your own, how it looks, changing by itself.
import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    Component.onCompleted: Wallpapers.refresh()         // its categories

    ClippingRectangle {
        width: parent.width
        height: width * 9 / 16 * 0.62
        radius: Theme.radius.lg
        color: Theme.surfaceElevated
        Image {
            anchors.fill: parent
            source: Wallpapers.current !== "" ? "file://" + Wallpapers.current : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(1280, 720)
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 64
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.55) }
            }
            LText {
                anchors { left: parent.left; bottom: parent.bottom; margins: Theme.space.s4 }
                role: "bodyStrong"; color: "white"
                text: Wallpapers.chosen.split("/").slice(-3).join(" / ")
            }
        }
    }

    Row {
        spacing: Theme.space.s2
        Button { primary: true; icon: "grid_view"; text: "Choose wallpaper…"; onActivated: SettingsState.shellCall("wallpapers", "toggle") }
        Button { icon: "add_photo_alternate"; text: "Add your own…"; onActivated: SettingsState.shellCall("wallpapers", "add") }
        Button { icon: "shuffle"; text: "Shuffle"; onActivated: SettingsState.shellCall("wallpapers", "random") }
    }

    Group {
        visible: Wallpapers.items.length > 0 && Wallpapers.own < Wallpapers.ownTotal
        SetRow {
            id: ownRow
            property bool asked: false
            icon: "brush"
            title: "Lumen's own wallpapers"
            description: asked ? "Being drawn; the island shows how far it is" : "40 pictures, drawn once on this computer and kept. 23 of them can move"
            Button { text: "Draw them"; enabled: !ownRow.asked; onActivated: { SettingsState.shellCall("wallpapers", "draw"); ownRow.asked = true; } }
        }
    }
    Group {
        SetRow {
            icon: "colorize"
            title: "Match accent to wallpaper"
            description: "The wallpaper's most vivid hue"
            LSwitch { checked: Wallpapers.matchAccent; onToggled: Wallpapers.setMatchAccent(!checked) }
        }
        SetRow {
            visible: Wallpapers.canMove
            icon: "airwave"
            title: "Let it move"
            description: "Drawn live, so it's sharp. Still during games, under fullscreen windows and on the lock screen"
            LSwitch { checked: Persist.data.wallpaperLive; onToggled: Persist.data.wallpaperLive = !checked }
        }
        SetRow {
            visible: Wallpapers.live !== ""
            icon: "speed"
            title: "Pace"
            Segmented {
                width: 280
                options: [{ id: "calm", label: "Calm" }, { id: "slow", label: "Slow" }, { id: "lively", label: "Lively" }]
                current: Persist.data.wallpaperPace
                onPicked: id => Persist.data.wallpaperPace = id
            }
        }
        SetRow {
            icon: "brightness_6"
            title: "Dim"
            LSlider { width: 260; value: (Persist.data.wallpaperDim ?? 0) / 0.7; valueText: Math.round((Persist.data.wallpaperDim ?? 0) * 100) + "%"; onMoved: v => Persist.data.wallpaperDim = Math.round(v * 70) / 100 }
        }
        SetRow {
            icon: "blur_on"
            title: "Blur"
            LSlider { width: 260; value: Persist.data.wallpaperBlur ?? 0; valueText: Math.round((Persist.data.wallpaperBlur ?? 0) * 100) + "%"; onMoved: v => Persist.data.wallpaperBlur = Math.round(v * 100) / 100 }
        }
        SetRow {
            icon: "swipe"
            title: "Move with the workspaces"
            description: "Slides a little as you switch"
            LSwitch { checked: Persist.data.wallpaperDrift; onToggled: Persist.data.wallpaperDrift = !checked }
        }
        SetRow {
            visible: (Wallpapers.video !== "" || Wallpapers.live !== "") && Battery.available
            icon: "motion_play"
            title: "Move on battery too"
            LSwitch { checked: Persist.data.wallpaperOnBattery; onToggled: Persist.data.wallpaperOnBattery = !checked }
        }
    }

    // ── By itself: every so often, or with the sun ──
    Group {
        title: "Change by itself"
        SetRow {
            icon: "slideshow"
            title: "A new one every"
            Segmented {
                width: 380
                options: [{ id: "0", label: "Never" }, { id: "30", label: "30 min" }, { id: "60", label: "Hour" }, { id: "240", label: "4 hours" }, { id: "1440", label: "Day" }]
                current: Persist.data.wallpaperByTime ? "0" : String(Persist.data.wallpaperEvery)
                onPicked: id => { if (id !== "0") { Persist.data.wallpaperByTime = false; Persist.data.wallpaperChanged = Date.now(); } Persist.data.wallpaperEvery = Number(id); }
            }
        }
        SetRow {
            visible: Persist.data.wallpaperEvery > 0 && !Persist.data.wallpaperByTime && Wallpapers.categories.length > 2
            icon: "photo_library"
            title: "Out of"
            Segmented {
                width: Math.min(420, Wallpapers.categories.length * 100)
                options: Wallpapers.categories.slice(0, 5).map(c => ({ id: c, label: c }))
                current: Persist.data.wallpaperFrom
                onPicked: id => Persist.data.wallpaperFrom = id
            }
        }
        SetRow {
            icon: "wb_twilight"
            title: "Follow the sun"
            description: (Persist.data.wallpaperByTime ? "Now: " + Sun.phase + ". " : "") + "Fill a slot with the current wallpaper"
            LSwitch { checked: Persist.data.wallpaperByTime; onToggled: Persist.data.wallpaperByTime = !checked }
        }
    }
    Row {
        visible: Persist.data.wallpaperByTime
        width: parent.width
        spacing: Theme.space.s3
        Repeater {
            model: [{ id: "dawn", label: "Dawn", icon: "wb_twilight" }, { id: "day", label: "Day", icon: "sunny" },
                    { id: "dusk", label: "Dusk", icon: "routine" }, { id: "night", label: "Night", icon: "bedtime" }]
            delegate: Column {
                id: slot
                required property var modelData
                readonly property string path: (Persist.data.wallpaperSlots ?? {})[modelData.id] ?? ""
                width: (parent.width - Theme.space.s3 * 3) / 4
                spacing: Theme.space.s2
                ClippingRectangle {
                    width: parent.width; height: width * 9 / 16
                    radius: Theme.radius.md
                    color: Theme.surfaceElevated
                    border.width: Sun.phase === modelData.id && Persist.data.wallpaperByTime ? 2 : 1
                    border.color: Sun.phase === modelData.id && Persist.data.wallpaperByTime ? Theme.accent : Theme.border
                    Image { anchors.fill: parent; visible: slot.path !== ""; source: !slot.path ? "" : Wallpapers.isVideo(slot.path) ? Wallpapers.thumbFor(slot.path) : "file://" + slot.path
                            fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize: Qt.size(320, 180) }
                    LIcon { anchors.centerIn: parent; visible: slot.path === ""; icon: modelData.icon; size: 28; color: Theme.textMuted }
                }
                Row {
                    spacing: Theme.space.s1
                    LText { role: "bodyStrong"; text: modelData.label; anchors.verticalCenter: parent.verticalCenter }
                }
                Row {
                    spacing: Theme.space.s1
                    Button { text: "Use current"; onActivated: Wallpapers.setSlot(modelData.id, Wallpapers.chosen) }
                    Button { visible: slot.path !== ""; icon: "close"; text: ""; onActivated: Wallpapers.setSlot(modelData.id, "") }
                }
            }
        }
    }
}

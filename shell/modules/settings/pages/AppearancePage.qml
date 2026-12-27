// Appearance: theme, accent, transparency, motion, clock.
import QtQuick
import Quickshell.Io
import Quickshell
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page

    readonly property string curTheme: Theme.tokens.theme ?? "dark"
    readonly property string curAccent: Theme.tokens.accent_name ?? "ion"

    // ── Theme by time of day (services/ThemeSchedule.qml) ──
    readonly property var themeOptions: (SettingsState.previews.themes ?? []).map(t => ({ id: t.id, label: t.name ?? (t.id.charAt(0).toUpperCase() + t.id.slice(1)) }))
    Group {
        title: "Theme"
        Item {
            width: parent.width
            height: themeRow.height + Theme.space.s4 * 2
            Row {
                id: themeRow
                x: Theme.space.s4; y: Theme.space.s4
                spacing: Theme.space.s3
                readonly property int n: Math.max(1, SettingsState.previews.themes?.length ?? 1)
                readonly property real card: Math.min(150, (parent.width - 2 * x - (n - 1) * spacing) / n)      // all in one row
                Repeater {
                    model: SettingsState.previews.themes
                    delegate: Column {
                        required property var modelData
                        spacing: Theme.space.s2
                        readonly property bool on: modelData.id === curTheme
                        // Miniature desktop in the theme's own colours
                        Item {
                            width: themeRow.card; height: Math.round(96 * themeRow.card / 150)
                        Rectangle {
                            width: 150; height: 96; radius: Theme.radius.md
                            scale: themeRow.card / 150; transformOrigin: Item.TopLeft
                            color: "#" + modelData.bg
                            border.width: parent.parent.on ? 3 : 1
                            border.color: parent.parent.on ? Theme.accent : Theme.border
                            Rectangle { x: 10; y: 8; width: 130; height: 12; radius: height / 2; color: "#" + modelData.surface
                                Rectangle { x: 6; y: 4; width: 14; height: 4; radius: 2; color: "#" + modelData.accent } }
                            Rectangle { x: 10; y: 28; width: 80; height: 58; radius: Theme.radius.xs; color: "#" + modelData.elevated
                                Rectangle { x: 8; y: 10; width: 50; height: 5; radius: 2; color: "#" + modelData.text }
                                Rectangle { x: 8; y: 20; width: 36; height: 4; radius: 2; color: "#" + modelData.muted }
                                Rectangle { x: 8; y: 40; width: 28; height: 10; radius: height / 2; color: "#" + modelData.accent } }
                            Rectangle { x: 98; y: 28; width: 42; height: 58; radius: Theme.radius.xs; color: "#" + modelData.surface }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SettingsState.lumen(["theme", modelData.id]) }
                        }
                        }
                        LText { anchors.horizontalCenter: parent.horizontalCenter; role: parent.on ? "bodyStrong" : "body"; text: modelData.name; color: parent.on ? Theme.text : Theme.textSecondary }
                    }
                }
            }
        }
        SetRow {
            icon: "routine"
            title: "Change theme by itself"
            description: (Persist.data.themeAuto ?? "off") === "sun" && !Sun.known ? "Set your city in the planner first (click its weather line)" : ""
            Segmented {
                width: 330
                options: [{ id: "off", label: "Off" }, { id: "sun", label: "Sun" }, { id: "custom", label: "Hours" }, { id: "wallpaper", label: "Wallpaper" }]
                current: Persist.data.themeAuto ?? "off"
                onPicked: id => Persist.data.themeAuto = id
            }
        }
        SetRow {
            visible: (Persist.data.themeAuto ?? "off") !== "off"
            icon: "light_mode"
            title: Persist.data.themeAuto === "wallpaper" ? "Light theme" : "Day theme"
            description: (Persist.data.themeAuto ?? "off") === "custom" ? "From " + (Persist.data.themeDayFrom ?? "07:00") : Persist.data.themeAuto === "wallpaper" ? "With a light wallpaper" : "From sunrise"
            LDropdown { options: page.themeOptions; current: Persist.data.themeDay ?? "light"; onPicked: id => Persist.data.themeDay = id }
        }
        SetRow {
            visible: (Persist.data.themeAuto ?? "off") !== "off"
            icon: "dark_mode"
            title: Persist.data.themeAuto === "wallpaper" ? "Dark theme" : "Night theme"
            description: (Persist.data.themeAuto ?? "off") === "custom" ? "From " + (Persist.data.themeNightFrom ?? "19:00") : Persist.data.themeAuto === "wallpaper" ? "With a dark wallpaper" : "From sunset"
            LDropdown { options: page.themeOptions; current: Persist.data.themeNight ?? "oled"; onPicked: id => Persist.data.themeNight = id }
        }
        SetRow {
            visible: (Persist.data.themeAuto ?? "off") === "custom"
            icon: "schedule"
            title: "Hours"
            description: "Day from · night from (24-hour, e.g. 07:00 and 19:30)"
            Row {
                spacing: Theme.space.s2
                LField { width: 90; clearOnAccept: false; text: Persist.data.themeDayFrom ?? "07:00"; onAccepted: t => { if (/^\d{1,2}:\d{2}$/.test(t.trim())) Persist.data.themeDayFrom = t.trim(); } }
                LField { width: 90; clearOnAccept: false; text: Persist.data.themeNightFrom ?? "19:00"; onAccepted: t => { if (/^\d{1,2}:\d{2}$/.test(t.trim())) Persist.data.themeNightFrom = t.trim(); } }
            }
        }
    }

    // A slider that applies when you let go (each change rebuilds the theme)
    component PrefSlider: LSlider {
        id: ps
        property string key
        property real lo: 0
        property real hi: 100
        property real current: 50
        property real pending: -1
        width: 260
        value: pending >= 0 ? pending : (current - lo) / (hi - lo)
        onMoved: v => pending = v
        onCommitted: if (pending >= 0) {
            SettingsState.lumen(["set", key, String(Math.round(lo + pending * (hi - lo)))]);
            settle.restart();
        }
        onCanceled: pending = -1
        Timer { id: settle; interval: 1500; onTriggered: ps.pending = -1 }
    }
    readonly property var prefs: Theme.tokens.prefs ?? ({})
    property bool blurStyles: false         // Hyprland 0.57 and later
    Process {
        running: true
        command: ["hyprctl", "version", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { const v = JSON.parse(text).version.split("."); page.blurStyles = +v[0] > 0 || +v[1] >= 57; } catch (e) {} }
        }
    }

    Group {
        title: "Accent"
        SetRow {
            icon: "palette"
            title: "Accent colour"
            description: curAccent === "wallpaper" ? "Following your wallpaper" : ""
            Row {
                spacing: Theme.space.s2
                Repeater {
                    model: SettingsState.previews.accents
                    delegate: Rectangle {
                        required property var modelData
                        width: 28; height: 28; radius: height / 2
                        color: "#" + modelData.hex
                        border.width: modelData.id === curAccent ? 3 : 0
                        border.color: Theme.text
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SettingsState.lumen(["accent", modelData.id]) }
                    }
                }
                // From wallpaper
                Rectangle {
                    width: 28; height: 28; radius: height / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#f3ad6d" }
                        GradientStop { position: 0.5; color: "#b6b3ff" }
                        GradientStop { position: 1; color: "#52d1e9" }
                    }
                    border.width: curAccent === "wallpaper" ? 3 : 0
                    border.color: Theme.text
                    LIcon { anchors.centerIn: parent; icon: "wallpaper"; size: 14; fill: 1; color: "#10141a" }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Wallpapers.setMatchAccent(true) }
                }
            }
        }
        SetRow {
            icon: "tonality"
            title: "Accent style"
            description: ({ adaptive: "Your wallpaper's hue, kept clear of warning colours", exact: "The wallpaper's own hue", subtle: "Softer, stays in the background", mono: "Almost grey" })[prefs.accent_style ?? "adaptive"] ?? ""
            Segmented {
                width: 330
                options: [{ id: "adaptive", label: "Adaptive" }, { id: "exact", label: "Exact" }, { id: "subtle", label: "Subtle" }, { id: "mono", label: "Mono" }]
                current: prefs.accent_style ?? "adaptive"
                onPicked: id => SettingsState.lumen(["set", "accent_style", id])
            }
        }
        SetRow {
            icon: "format_color_fill"
            title: "Tinted surfaces"
            description: "Panels and windows lean towards the accent"
            Segmented {
                width: 260
                options: [{ id: "off", label: "Off" }, { id: "soft", label: "Soft" }, { id: "rich", label: "Rich" }]
                current: prefs.surface_tint ?? "soft"
                onPicked: id => SettingsState.lumen(["set", "surface_tint", id])
            }
        }
        SetRow {
            icon: "contrast"
            title: "Accent intensity"
            description: Math.round(Number(prefs.accent_intensity ?? 100)) + "%"
            PrefSlider { key: "accent_intensity"; lo: 50; hi: 130; current: Number(prefs.accent_intensity ?? 100); icon: "palette" }
        }
    }

    Group {
        title: "Glass & motion"
        SetRow {
            icon: "blur_on"
            title: "Window transparency"
            description: "Video, games and fullscreen stay opaque. Super+Shift+G"
            LSwitch { checked: Theme.tokens.transparency ?? true; onToggled: SettingsState.lumen(["transparency", checked ? "off" : "on"]) }
        }
        SetRow {
            icon: "blur_circular"
            title: "Glass"
            description: Number(prefs.glass_level ?? 50) < 40 ? "More solid" : Number(prefs.glass_level ?? 50) > 60 ? "Clearer" : "Balanced (default)"
            PrefSlider { key: "glass_level"; lo: 0; hi: 100; current: Number(prefs.glass_level ?? 50); icon: "blur_on" }
        }
        SetRow {
            visible: page.blurStyles
            icon: "water_drop"
            title: "Blur style"
            description: ["aurora", "jar", "shimmer"].includes(prefs.blur_style) ? (Theme.reducedMotion ? "Frost while motion is reduced" : "Moves all the time, so it uses more battery") : "What the glass is made of"
            LDropdown {
                options: [{ id: "frost", label: "Frost", detail: "Default" }, { id: "soft", label: "Soft", detail: "Plain blur" },
                          { id: "acrylic", label: "Acrylic", detail: "A clear pane with an edge" }, { id: "haze", label: "Haze", detail: "Misty" },
                          { id: "prism", label: "Prism", detail: "Cut glass" }, { id: "water", label: "Water" }, { id: "ripple", label: "Ripple" },
                          { id: "drops", label: "Drops", detail: "Rain on a window" }, { id: "jar", label: "Fluid jar", detail: "Always moving" },
                          { id: "shimmer", label: "Heat shimmer", detail: "Always moving" }, { id: "aurora", label: "Aurora", detail: "Always moving" }]
                current: prefs.blur_style ?? "frost"
                onPicked: id => SettingsState.lumen(["set", "blur_style", id])
            }
        }
        SetRow {
            icon: "wb_twilight"
            title: "Adapt to the time of day"
            description: "Warmer accent, calmer motion, briefer banners"
            LSwitch { checked: Persist.data.adaptiveUi ?? true; onToggled: Persist.data.adaptiveUi = !checked }
        }
        SetRow {
            icon: "animation"
            title: "Reduce motion"
            description: "Replace movement with quick fades"
            LSwitch { checked: Theme.reducedMotion; onToggled: SettingsState.lumen(["motion", checked ? "full" : "reduced"]) }
        }
    }

    Group {
        title: "Icons, sound and clock"
        SetRow {
            icon: "apps"
            title: "App icons"
            description: "In Lumen and Qt apps"
            Segmented {
                width: 300
                options: [{ id: "McMojave-circle-dark", label: "Mojave" }, { id: "breeze-plus-dark", label: "Breeze+" }, { id: "system", label: "System" }]
                current: Persist.data.iconTheme
                onPicked: id => {
                    Persist.data.iconTheme = id;
                    // Qt apps use the same icons (generated qt6ct config); wait for the save
                    Quickshell.execDetached(["sh", "-c", "sleep 1; exec \"$0\" rebuild", Theme.lumenRoot + "/bin/lumen"]);
                }
            }
        }
        SetRow {
            icon: "music_note"
            title: "UI sounds"
            description: "Quiet during Focus and Game mode"
            LSwitch { checked: Persist.data.uiSounds; onToggled: Persist.data.uiSounds = !checked }
        }
        SetRow {
            icon: "schedule"
            title: "Clock"
            description: "Bar, island and lock screen"
            Segmented {
                width: 200
                options: [{ id: "12h", label: "12-hour" }, { id: "24h", label: "24-hour" }]
                current: Theme.clock12h ? "12h" : "24h"
                onPicked: id => SettingsState.lumen(["clock", id])
            }
        }
    }

    Group {
        title: "Desktop"
        SetRow {
            icon: "widgets"
            title: "Desktop widgets"
            description: "Clock, weather, music and more on the wallpaper"
            Row {
                spacing: Theme.space.s3
                Button { visible: Persist.data.desktopWidgets ?? false; text: "Arrange"; anchors.verticalCenter: parent.verticalCenter
                         onActivated: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-shell-ipc", "desktop", "edit"]) }
                LSwitch { anchors.verticalCenter: parent.verticalCenter; checked: Persist.data.desktopWidgets ?? false; onToggled: Persist.data.desktopWidgets = !checked }
            }
        }
    }

    // ── your own widgets (services/Widgets.qml, docs/WIDGETS.md) ──
    Group {
        title: "Your widgets"
        SetRow {
            icon: "folder_open"
            title: Widgets.all.length ? Widgets.all.length + (Widgets.all.length === 1 ? " widget found" : " widgets found") : "No widgets yet"
            description: "They run inside the shell: turn on only ones you trust"
            Row {
                spacing: Theme.space.s2
                IconButton { icon: "refresh"; onActivated: Widgets.rescan() }
                IconButton { icon: "folder_open"; onActivated: Widgets.openFolder() }
            }
        }
        Repeater {
            model: Widgets.all
            SetRow {
                required property var modelData
                icon: modelData.kind === "card" ? "view_agenda" : "wallpaper"
                title: modelData.name
                description: (modelData.kind === "card" ? "Sidebar card" : "On the wallpaper") + (modelData.description ? " · " + modelData.description : "")
                             + (modelData.source && modelData.source !== "local" ? " · from " + modelData.source.replace(/^https?:\/\//, "") : "")
                LSwitch { checked: Widgets.isOn(modelData.id); onToggled: Widgets.setOn(modelData.id, !checked) }
            }
        }
    }
}

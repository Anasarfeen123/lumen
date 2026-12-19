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
    title: "Appearance"
    subtitle: "One palette for the whole desktop. Changes apply instantly, everywhere: shell, windows, terminal and lock screen."

    readonly property string curTheme: Theme.tokens.theme ?? "dark"
    readonly property string curAccent: Theme.tokens.accent_name ?? "ion"

    Group {
        title: "Theme"
        Item {
            width: parent.width
            height: themeRow.height + Theme.space.s4 * 2
            Row {
                id: themeRow
                x: Theme.space.s4; y: Theme.space.s4
                spacing: Theme.space.s3
                Repeater {
                    model: SettingsState.previews.themes
                    delegate: Column {
                        required property var modelData
                        spacing: Theme.space.s2
                        readonly property bool on: modelData.id === curTheme
                        // Miniature desktop in the theme's own colours
                        Rectangle {
                            width: 150; height: 96; radius: Theme.radius.md
                            color: "#" + modelData.bg
                            border.width: parent.on ? 2 : 1
                            border.color: parent.on ? Theme.accent : Theme.border
                            Rectangle { x: 10; y: 8; width: 130; height: 12; radius: 6; color: "#" + modelData.surface
                                Rectangle { x: 6; y: 4; width: 14; height: 4; radius: 2; color: "#" + modelData.accent } }
                            Rectangle { x: 10; y: 28; width: 80; height: 58; radius: 6; color: "#" + modelData.elevated
                                Rectangle { x: 8; y: 10; width: 50; height: 5; radius: 2; color: "#" + modelData.text }
                                Rectangle { x: 8; y: 20; width: 36; height: 4; radius: 2; color: "#" + modelData.muted }
                                Rectangle { x: 8; y: 40; width: 28; height: 10; radius: 5; color: "#" + modelData.accent } }
                            Rectangle { x: 98; y: 28; width: 42; height: 58; radius: 6; color: "#" + modelData.surface }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SettingsState.lumen(["theme", modelData.id]) }
                        }
                        LText { anchors.horizontalCenter: parent.horizontalCenter; role: parent.on ? "bodyStrong" : "body"; text: modelData.name; color: parent.on ? Theme.text : Theme.textSecondary }
                    }
                }
            }
        }
    }


    // ── Theme by time of day (services/ThemeSchedule.qml) ──
    readonly property var themeOptions: (SettingsState.previews.themes ?? []).map(t => ({ id: t.id, label: t.name ?? (t.id.charAt(0).toUpperCase() + t.id.slice(1)) }))
    Group {
        title: "By time of day"
        SetRow {
            icon: "routine"
            title: "Change theme by time"
            description: (Persist.data.themeAuto ?? "off") === "sun" ? (Sun.known ? "Night theme from sunset (" + Qt.formatTime(Sun.sunset, Theme.timeFormatFull) + "), day theme from sunrise (" + Qt.formatTime(Sun.sunrise, Theme.timeFormatFull) + ")." : "Set your city in the planner's Weather card so Lumen knows when the sun sets.")
                       : (Persist.data.themeAuto ?? "off") === "custom" ? "Night theme from " + (Persist.data.themeNightFrom ?? "19:00") + ", day theme from " + (Persist.data.themeDayFrom ?? "07:00") + "."
                       : "Off — the theme stays as you pick it. Picking one by hand always holds until the next change."
            Segmented {
                width: 240
                options: [{ id: "off", label: "Off" }, { id: "sun", label: "Sun" }, { id: "custom", label: "Hours" }]
                current: Persist.data.themeAuto ?? "off"
                onPicked: id => Persist.data.themeAuto = id
            }
        }
        SetRow {
            visible: (Persist.data.themeAuto ?? "off") !== "off"
            icon: "light_mode"
            title: "Day theme"
            description: (Persist.data.themeAuto ?? "off") === "custom" ? "From " + (Persist.data.themeDayFrom ?? "07:00") : "From sunrise"
            Segmented { width: 320; options: page.themeOptions; current: Persist.data.themeDay ?? "light"; onPicked: id => Persist.data.themeDay = id }
        }
        SetRow {
            visible: (Persist.data.themeAuto ?? "off") !== "off"
            icon: "dark_mode"
            title: "Night theme"
            description: (Persist.data.themeAuto ?? "off") === "custom" ? "From " + (Persist.data.themeNightFrom ?? "19:00") : "From sunset"
            Segmented { width: 320; options: page.themeOptions; current: Persist.data.themeNight ?? "oled"; onPicked: id => Persist.data.themeNight = id }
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

    Group {
        title: "Accent"
        SetRow {
            title: "Accent colour"
            description: curAccent === "wallpaper" ? "Following your wallpaper" : "Marks what's active: focus, toggles, progress"
            Row {
                spacing: Theme.space.s2
                Repeater {
                    model: SettingsState.previews.accents
                    delegate: Rectangle {
                        required property var modelData
                        width: 28; height: 28; radius: 14
                        color: "#" + modelData.hex
                        border.width: modelData.id === curAccent ? 3 : 0
                        border.color: Theme.text
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SettingsState.lumen(["accent", modelData.id]) }
                    }
                }
                // From wallpaper
                Rectangle {
                    width: 28; height: 28; radius: 14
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
            description: ({ adaptive: "Your wallpaper's hue, kept clear of warning colours",
                            exact: "The wallpaper's own hue, as close as legibility allows",
                            subtle: "A softer accent that stays in the background",
                            mono: "Almost grey: the desktop stays neutral" })[prefs.accent_style ?? "adaptive"] ?? ""
            Segmented {
                width: 330
                options: [{ id: "adaptive", label: "Adaptive" }, { id: "exact", label: "Exact" }, { id: "subtle", label: "Subtle" }, { id: "mono", label: "Mono" }]
                current: prefs.accent_style ?? "adaptive"
                onPicked: id => SettingsState.lumen(["set", "accent_style", id])
            }
        }
        SetRow {
            icon: "contrast"
            title: "Accent intensity"
            description: Math.round(Number(prefs.accent_intensity ?? 100)) + "% · every setting keeps text readable"
            PrefSlider { key: "accent_intensity"; lo: 50; hi: 130; current: Number(prefs.accent_intensity ?? 100); icon: "palette" }
        }
    }

    Group {
        title: "Glass & motion"
        SetRow {
            icon: "blur_on"
            title: "Window transparency"
            description: "Frosted glass on apps. Video, games and fullscreen stay opaque. Super+Shift+G"
            LSwitch { checked: Theme.tokens.transparency ?? true; onToggled: SettingsState.lumen(["transparency", checked ? "off" : "on"]) }
        }
        SetRow {
            icon: "blur_circular"
            title: "Glass"
            description: Number(prefs.glass_level ?? 50) < 40 ? "More solid" : Number(prefs.glass_level ?? 50) > 60 ? "Clearer" : "Balanced (default)"
            PrefSlider { key: "glass_level"; lo: 0; hi: 100; current: Number(prefs.glass_level ?? 50); icon: "blur_on" }
        }
        SetRow {
            icon: "speed"
            title: "Animation speed"
            description: (prefs.motion_scale ? Math.round(Number(prefs.motion_scale)) + "% duration" : "Normal") + " · lower is faster"
            PrefSlider { key: "motion_scale"; lo: 50; hi: 200; current: Number(prefs.motion_scale || 100); icon: "animation" }
        }
        SetRow {
            icon: "wb_twilight"
            title: "Adapt to the time of day"
            description: "After sunset: a warmer accent, calmer motion, softer glows, briefer banners"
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
        title: "Icons & sound"
        SetRow {
            icon: "apps"
            title: "App icons"
            description: "Used by Lumen and by Qt apps in this session. Plasma keeps its own"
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
        // ── the pointer: every installed theme, drawn as it really looks ──
        SetRow {
            id: ptrRow
            icon: "arrow_selector_tool"
            title: "Pointer"
            description: "Every pointer theme on this computer, as it looks — the arrow and the hand"
            property var themes: []
            readonly property string current: (Theme.tokens.prefs ?? {}).cursor ?? "Bibata-Modern-Classic"
            Process {
                running: true
                command: [Theme.lumenRoot + "/scripts/cursor-previews.py"]
                // left-handed copies (…-Right) are the same pointer mirrored: one tile each
                stdout: StdioCollector { onStreamFinished: { try { ptrRow.themes = JSON.parse(text).filter(t => !/-Right$/.test(t.id)); } catch (e) {} } }
            }
        }
        Flow {
            width: parent.width
            spacing: Theme.space.s2
            leftPadding: Theme.space.s3; rightPadding: Theme.space.s3; bottomPadding: Theme.space.s3
            Repeater {
                model: ptrRow.themes
                HoverTarget {
                    id: pt
                    required property var modelData
                    readonly property bool on: modelData.id === ptrRow.current
                    width: 112; height: 84; radius: Theme.radius.md
                    onClicked: SettingsState.lumen(["set", "cursor", modelData.id])
                    Rectangle { anchors.fill: parent; z: -1; radius: parent.radius
                                // a mid-grey card: dark and light pointers both show
                                color: Theme.withAlpha(Theme.text, pt.on ? 0.14 : 0.07)
                                border.width: pt.on ? 2 : 1; border.color: pt.on ? Theme.accent : Theme.border }
                    Image {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 }
                        width: 84; height: 40
                        source: "file://" + pt.modelData.preview
                        fillMode: Image.PreserveAspectFit
                        smooth: true; mipmap: true
                        asynchronous: true
                    }
                    LText {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                        width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        role: "caption"; color: pt.on ? Theme.text : Theme.textSecondary
                        text: pt.modelData.name.replace(/^Bibata-/, "").replace(/-/g, " ").replace(/ cursors$/i, "")
                    }
                }
            }
        }
        SetRow {
            icon: "format_size"
            title: "Pointer size"
            Segmented {
                width: 320
                options: [{ id: "24", label: "Normal" }, { id: "28", label: "Large" }, { id: "32", label: "Larger" }, { id: "40", label: "Huge" }]
                current: String((Theme.tokens.prefs ?? {}).cursor_size ?? "24")
                onPicked: id => SettingsState.lumen(["set", "cursor_size", id])
            }
        }
        SetRow {
            icon: "visibility_off"
            title: "Hide the pointer"
            description: "When the mouse hasn't moved for a while; it comes back the moment you touch it"
            Segmented {
                width: 300
                options: [{ id: "3", label: "3 s" }, { id: "5", label: "5 s" }, { id: "10", label: "10 s" }, { id: "0", label: "Never" }]
                current: String((Theme.tokens.prefs ?? {}).pointer_hide ?? "5")
                onPicked: id => SettingsState.lumen(["set", "pointer_hide", id])
            }
        }
        SetRow {
            icon: "swipe_left"
            title: "Shake to find the pointer"
            description: "Wiggle the mouse quickly — side to side, up and down or in circles — and the pointer grows for a moment, with rings closing in on it. Never while dragging or in a fullscreen game. Ctrl+Super+F does it too."
            Row {
                spacing: Theme.space.s2
                Segmented {
                    visible: Persist.data.pointerShake ?? true
                    width: 230
                    options: [{ id: "gentle", label: "Gentle" }, { id: "normal", label: "Normal" }, { id: "firm", label: "Firm" }]
                    current: Persist.data.pointerShakeSens ?? "normal"
                    onPicked: id => Persist.data.pointerShakeSens = id
                }
                LSwitch { anchors.verticalCenter: parent.verticalCenter; checked: Persist.data.pointerShake ?? true; onToggled: Persist.data.pointerShake = !checked }
            }
        }
        SetRow {
            icon: "keyboard"
            title: "Hide it while typing"
            LSwitch { checked: ((Theme.tokens.prefs ?? {}).pointer_hide_typing ?? "on") === "on"
                      onToggled: SettingsState.lumen(["set", "pointer_hide_typing", checked ? "off" : "on"]) }
        }
        SetRow {
            icon: "music_note"
            title: "UI sounds"
            description: "Soft cues for notifications, volume, screenshots, lock and devices. Quiet during Focus and Game mode"
            LSwitch { checked: Persist.data.uiSounds; onToggled: Persist.data.uiSounds = !checked }
        }
    }

    Group {
        title: "Time"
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
            description: "A clock with the date, the weather and what's playing, on the wallpaper — seen on an empty workspace"
            LSwitch { checked: Persist.data.desktopWidgets ?? false; onToggled: Persist.data.desktopWidgets = !checked }
        }
        SetRow {
            icon: "graphic_eq"
            title: "Music on the wallpaper"
            description: "Bars that move with what's playing, along the bottom of the wallpaper"
            LSwitch { checked: Persist.data.desktopVisualizer ?? false; onToggled: Persist.data.desktopVisualizer = !checked }
        }
    }

    // ── the login screen: KDE's greeter with Lumen's wallpaper (scripts/login-theme.sh) ──
    Group {
        title: "Login screen"
        SetRow {
            id: loginRow
            property bool applied: false
            property string state: ""
            icon: "login"
            title: "Your wallpaper on the login screen"
            description: (loginRow.state || (loginRow.applied ? "On — dimmed with a vignette, as the lock screen frames it." : "The login screen is KDE's (it's shared with Plasma); this only gives it your wallpaper."))
                         + " Asks for your admin password."
            Process { id: loginStatus; running: true; command: [Theme.lumenRoot + "/scripts/login-theme.sh", "status"]
                      stdout: StdioCollector { onStreamFinished: { try { loginRow.applied = JSON.parse(text).applied; } catch (e) {} } } }
            Process { id: loginDo; onExited: code => { loginRow.state = code === 0 ? "" : "Didn't change (cancelled?). "; loginStatus.running = true; } }
            Row {
                spacing: Theme.space.s2
                Button { text: loginRow.applied ? "Update" : "Use my wallpaper"; onActivated: { loginRow.state = "Waiting for your password… "; loginDo.command = [Theme.lumenRoot + "/scripts/login-theme.sh", "apply"]; loginDo.running = true; } }
                Button { visible: loginRow.applied; text: "KDE's default"; onActivated: { loginDo.command = [Theme.lumenRoot + "/scripts/login-theme.sh", "remove"]; loginDo.running = true; } }
            }
        }
    }

    // ── your own widgets (services/Widgets.qml, docs/WIDGETS.md) ──
    Group {
        title: "Your widgets"
        SetRow {
            icon: "folder_open"
            title: Widgets.all.length ? Widgets.all.length + (Widgets.all.length === 1 ? " widget found" : " widgets found") : "No widgets yet"
            description: "Folders in ~/.local/share/lumen/widgets — a widget runs inside the shell, so turn on only ones you trust. lumen widgets new <name> starts one."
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

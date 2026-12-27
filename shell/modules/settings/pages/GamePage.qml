// Games: what Game mode does, the numbers in the corner, Steam's launch line, time played.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page
    readonly property var played: Object.entries(Persist.data.gamePlayed ?? {}).map(([name, p]) => ({ name, minutes: p.minutes, last: p.last })).sort((a, b) => b.last - a.last)
    // the discrete card, when there are two (Proton picks it itself; native games don't)
    readonly property string launch: (Sysinfo.dgpu !== "absent" && Sysinfo.dgpu !== "unknown" ? "__NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia " : "") + "gamemoderun mangohud %command%"
    Component.onCompleted: Sysinfo.request("gamepage", "ribbon")
    Component.onDestruction: Sysinfo.request("gamepage", "")

    Group {
        title: "Game mode"
        SetRow {
            icon: "sports_esports"
            title: "Turn on by itself"
            description: "When a game starts, until you quit it. By hand: Super+Alt+G"
            LSwitch { checked: Persist.data.gameAuto; onToggled: Persist.data.gameAuto = !checked }
        }
        SetRow {
            icon: "blur_off"
            title: "Turn effects off"
            description: "Animations, blur, shadows, gaps and rounded corners"
            LSwitch { checked: Persist.data.gameEffects; onToggled: Persist.data.gameEffects = !checked }
        }
        SetRow {
            icon: "bolt"
            title: "Full power"
            description: "Performance power mode, then back to yours"
            LSwitch { checked: Persist.data.gamePower; onToggled: Persist.data.gamePower = !checked }
        }
        SetRow {
            icon: "notifications_paused"
            title: "Hold notifications"
            LSwitch { checked: Persist.data.gameQuiet; onToggled: Persist.data.gameQuiet = !checked }
        }
        SetRow {
            icon: "mouse"
            title: "Steady aim with a mouse"
            description: "While one is connected: touchpad off, no pointer acceleration"
            LSwitch { checked: Persist.data.gameMouse; onToggled: Persist.data.gameMouse = !checked }
        }
    }

    Group {
        title: "Memory"
        SetRow {
            icon: "memory"
            title: "Make room for games"
            description: "Unloads Halo's local models, and says which app to close when memory is tight"
            LSwitch { checked: Persist.data.gameRoom; onToggled: Persist.data.gameRoom = !checked }
        }
    }

    Group {
        title: "Stats"
        SetRow {
            icon: "speed"
            title: "Show in a corner"
            description: "Load, heat, memory and time played. Super+Alt+Shift+G"
            LSwitch { checked: Persist.data.gameHud; onToggled: Persist.data.gameHud = !checked }
        }
        SetRow {
            visible: Persist.data.gameHud
            icon: "picture_in_picture_alt"
            title: "Corner"
            Segmented {
                width: 380
                options: [{ id: "top-left", label: "Top left" }, { id: "top-right", label: "Top right" }, { id: "bottom-left", label: "Bottom left" }, { id: "bottom-right", label: "Bottom right" }]
                current: Persist.data.gameHudCorner
                onPicked: id => Persist.data.gameHudCorner = id
            }
        }
        SetRow {
            icon: "terminal"
            title: "Frame rate in Steam games"
            description: "Copy this into the game's Properties → Launch options. Needs MangoHud and GameMode"
            Button { property bool done: false; text: done ? "Copied" : "Copy"; onActivated: { Quickshell.execDetached(["wl-copy", "--", page.launch]); done = true; } }
        }
    }

    Group {
        visible: page.played.length > 0
        title: "Time played"
        Repeater {
            model: page.played.slice(0, 6)
            SetRow {
                required property var modelData
                icon: "stadia_controller"
                title: modelData.name
                description: "Last on " + Qt.formatDate(new Date(modelData.last), "d MMMM")
                LText { role: "bodyStrong"; text: GameMode.spell(modelData.minutes) }
            }
        }
        SetRow {
            icon: "delete"
            title: "Forget the times"
            Button { text: "Clear"; onActivated: Persist.data.gamePlayed = ({}) }
        }
    }
}

// The computer's numbers in a corner while Game mode is on (Settings → Apps → Games, or
// Super+Alt+Shift+G). Clicks go through it. It never takes the keyboard.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property bool mine: Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (Hyprland.monitorFor(screen)?.name ?? "")
    readonly property string corner: Persist.data.gameHudCorner ?? "top-left"
    readonly property bool shown: GameMode.on && Persist.data.gameHud && mine && !Lock.locked
    visible: shown
    onShownChanged: Sysinfo.request("game" + screen.name, shown ? "detail" : "")
    Component.onCompleted: if (shown) Sysinfo.request("game" + screen.name, "detail")
    Component.onDestruction: Sysinfo.request("game" + (screen?.name ?? ""), "")

    anchors { top: corner.startsWith("top"); bottom: corner.startsWith("bottom"); left: corner.endsWith("left"); right: corner.endsWith("right") }
    margins { top: 10; bottom: 10; left: 10; right: 10 }
    implicitWidth: row.implicitWidth + 24
    implicitHeight: 28
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-game-stats"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    readonly property bool nvidia: Sysinfo.dgpu === "active" && Sysinfo.dgpuUtil >= 0

    Rectangle { anchors.fill: parent; radius: height / 2; color: Theme.withAlpha(Theme.scrim, 0.62) }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 14
        Stat { name: "GPU"; load: win.nvidia ? Sysinfo.dgpuUtil : Sysinfo.igpu; heat: win.nvidia ? Sysinfo.dgpuTemp : 0 }
        Stat { name: "CPU"; load: Sysinfo.cpu; heat: Sysinfo.cpuTemp }
        Said { name: "RAM"; value: Sysinfo.memUsed.toFixed(1) + " GB" }
        Said { visible: win.nvidia && Sysinfo.dgpuMemUsed > 0; name: "VRAM"; value: (Sysinfo.dgpuMemUsed / 1024).toFixed(1) + " GB" }
        Said { visible: Battery.available && !Battery.pluggedIn; name: "Battery"; value: Math.round(Battery.percentage * 100) + "%" }
        Said { visible: GameMode.minutes > 0; name: ""; value: GameMode.spell(GameMode.minutes) }
    }

    component Words: LText { role: "caption"; color: Theme.onMedia; font.features: ({ "tnum": 1 }) }
    component Said: Row {
        property string name
        property string value
        spacing: 5
        Words { visible: parent.name !== ""; text: parent.name; color: Theme.withAlpha(Theme.onMedia, 0.62) }
        Words { text: parent.value }
    }
    component Stat: Row {
        id: st
        property string name
        property real load: 0
        property real heat: 0
        spacing: 5
        Words { text: st.name; color: Theme.withAlpha(Theme.onMedia, 0.62) }
        Words { text: Math.round(st.load * 100) + "%"; width: 28; horizontalAlignment: Text.AlignRight }
        Words { visible: st.heat > 0; text: Math.round(st.heat) + "°"; color: st.heat >= 90 ? Theme.error : st.heat >= 82 ? Theme.warning : Theme.onMedia }
    }
}

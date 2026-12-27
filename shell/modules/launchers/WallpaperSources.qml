// Shortcuts & IPC for wallpapers (no UI).
//   Ctrl+Super+T  picker · Ctrl+Super+Alt+T  shuffle
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services

Scope {
    GlobalShortcut { appid: "lumen"; name: "wallpapers"; description: "Wallpaper picker"; onPressed: Wallpapers.toggle() }

    IpcHandler {
        target: "wallpapers"
        function toggle(): void { Wallpapers.toggle(); }
        function random(): void { Wallpapers.random(); }
        function draw(): void { Wallpapers.drawOwn(); }
        function add(): void { Wallpapers.add(); }
    }

    Component.onCompleted: CheatsheetState.open   // instantiate the cheatsheet shortcut
}

//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic

// Lumen shell entry point. Each module owns its own windows; this file only
// instantiates them. Run: qs -p ~/.config/lumen/shell

import QtQuick
import Quickshell
import Quickshell.Io
import qs.components
import qs.services
import qs.modules.bar
import qs.modules.island
import qs.modules.overview
import qs.modules.sidebar
import qs.modules.session
import qs.modules.launchers
import qs.modules.background
import qs.modules.lock
import qs.modules.corners
import qs.modules.widgets
import qs.modules.pointer
// Only so windows named by file below find the parts in their folder. Every folder named here is read
// before the bar appears (about 2 ms a file), so a window that is one file stays off this list.
import qs.modules.capture
import qs.modules.dropzone
import qs.modules.planner
import qs.modules.tools

ShellRoot {
    id: root
    // Which screen each bar delegate took, so a second monitor showing two
    // bars (or none) can be counted rather than squinted at. Read only by the
    // dev screenTest handler; the bookkeeping itself is a few strings, so it
    // is left in rather than wrapped in a LUMEN_DEV check.
    property var barRegistry: []
    readonly property var usageService: AiUsage

    // A desktop you use must not restart itself because a file changed on
    // disk (least of all while locked). Live reload is for development only
    // (LUMEN_DEV=1, set by lumen-session in nested test mode); otherwise
    // reload on purpose: Ctrl+Super+R, `lumen reload`.
    Component.onCompleted: Quickshell.watchFiles = Quickshell.env("LUMEN_DEV") === "1"

    IpcHandler {
        target: "shell"
        function reload(): string {
            if (Lock.locked) return "refused: screen is locked";
            Reload.go();
            return "reloading";
        }
    }

    // Event sources, IPC and shortcuts for the island (no UI)
    IslandSources {}

    // Overview / launcher shortcuts and IPC (no UI)
    OverviewSources {}

    // Notification daemon, sidebar shortcuts and IPC (no UI)
    SidebarSources {}

    // Power menu shortcuts, night light / battery saver (no UI)
    SessionSources {}

    // Wallpaper picker shortcuts (no UI)
    WallpaperSources {}

    // Lumen Settings runs as its own app (shell/settings.qml); this only launches it
    SettingsSources {}

    // Screen lock (ext-session-lock; Super+L, idle, before sleep)
    LockScreen {}

    // One wallpaper, bar, island and overview per monitor
    Variants {
        model: Quickshell.screens
        delegate: Wallpaper {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: DesktopWidgets {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: DesktopPlugins {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: PointerFinderOverlay {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: Bar {
            required property var modelData
            screen: modelData
            // kept, because modelData is not reliable once the delegate is going
            readonly property string regName: modelData?.name ?? "?"
            Component.onCompleted: root.barRegistry = root.barRegistry.concat([regName])
            // a screen unplugged must stop being counted, or this grows forever
            Component.onDestruction: root.barRegistry = root.barRegistry.filter(n => n !== regName)
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: IslandWindow {
            required property var modelData
            screen: modelData
        }
    }
    OnDemand { ready: true; wanted: Sidebar.open; file: "modules/sidebar/SidebarWindow.qml" }
    OnDemand { wanted: CheatsheetState.open; file: "modules/cheatsheet/Cheatsheet.qml" }
    OnDemand { wanted: Wallpapers.open; file: "modules/wallpaper/WallpaperPicker.qml" }
    Variants {
        model: Quickshell.screens
        delegate: HotCorners {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: ScreenCorners {
            required property var modelData
            screen: modelData
        }
    }
    OnDemand { wanted: Session.menuOpen; file: "modules/session/PowerMenu.qml" }
    // Left sidebar: weather, agenda, to-dos, notes
    OnDemand { wanted: Planner.open; file: "modules/planner/PlannerWindow.qml" }
    // First-run welcome (services/Welcome.qml): shown once, on the focused monitor
    OnDemand { wanted: Welcome.open; file: "modules/welcome/WelcomeWindow.qml" }
    // Desktop tools: captures, folder portals, jobs, storage, colours and meetings
    OnDemand { wanted: DesktopTools.open; file: "modules/tools/ToolsWindow.qml" }
    // Drop Zone: drag files to the right edge for Send to phone, Copy, Compress…
    OnDemand { ready: true; file: "modules/dropzone/DropZoneWindow.qml" }
    // Messages (Lumen Inbox): quick reply, Super+Shift+W
    OnDemand { wanted: Inbox.panelOpen; file: "modules/inbox/InboxPanel.qml" }
    // Lumen Halo (AI)
    OnDemand { ready: true; wanted: Ai.open; file: "modules/ai/AiPanel.qml" }
    // Talking with Halo (Super+Alt+H)
    OnDemand { ready: true; wanted: Converse.open; file: "modules/ai/VoiceSheet.qml" }
    // Circle to search (Super+Z)
    OnDemand { ready: true; wanted: Lens.open; file: "modules/lens/LensWindow.qml" }
    // Pictures and recordings of the screen
    OnDemand { ready: true; file: "modules/capture/CaptureWindow.qml" }
    OnDemand { ready: true; file: "modules/capture/RecordingFrame.qml" }
    OnDemand { wanted: Markup.active; file: "modules/capture/MarkupWindow.qml" }
    OnDemand { wanted: DrawState.open || DrawState.kept; file: "modules/lens/DrawOverlay.qml" }
    // What to share, when an app wants your screen
    OnDemand { wanted: ShareScreen.open; file: "modules/share/SharePicker.qml" }
    OnDemand { wanted: Vault.open; file: "modules/vault/VaultPanel.qml" }
    OnDemand { ready: (Persist.data.lockedApps ?? []).length > 0; wanted: AppLock.covered.length > 0; file: "modules/applock/AppLockCover.qml" }
    OnDemand { wanted: Pip.videoShown; file: "modules/pip/VideoPip.qml" }
    OnDemand { wanted: MusicApp.pipVisible; file: "modules/pip/MusicPip.qml" }
    OnDemand { wanted: FindMy.ringing; file: "modules/findmy/RingOverlay.qml" }
    OnDemand { wanted: SnapLayouts.open; file: "modules/snap/SnapWindow.qml" }
    OnDemand { ready: true; wanted: Games.open; file: "modules/gaming/GameLibrary.qml" }
    OnDemand { wanted: GameMode.on && Persist.data.gameHud; file: "modules/gaming/GameHud.qml" }
    OnDemand { wanted: Captions.on; file: "modules/captions/CaptionsOverlay.qml" }
    OnDemand { wanted: Expose.open; file: "modules/expose/ExposeWindow.qml" }
    // Alt+Tab window switcher
    OnDemand { ready: true; wanted: Switcher.open; file: "modules/switcher/SwitcherWindow.qml" }
    // Admin password prompt (Lumen's polkit agent)
    OnDemand { ready: true; file: "modules/polkit/PolkitPrompt.qml" }
    OnDemand { ready: true; wanted: Overview.open; file: "modules/overview/OverviewWindow.qml" }

    // Dev only (LUMEN_DEV): what the shell thinks the screens are, and how many
    // bars it built. A second screen is where duplicated or missing bars show
    // up, and that is not visible from the outside.
    IpcHandler {
        target: "screenTest"
        enabled: Quickshell.env("LUMEN_DEV") === "1"
        function state(): string {
            const names = [];
            for (const s of Quickshell.screens) names.push(s.name);
            return JSON.stringify({ screens: names, bars: root.barRegistry });
        }
    }
}

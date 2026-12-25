//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic

// Lumen shell entry point. Each module owns its own windows; this file only
// instantiates them. Run: qs -p ~/.config/lumen/shell

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.bar
import qs.modules.island
import qs.modules.overview
import qs.modules.sidebar
import qs.modules.session
import qs.modules.background
import qs.modules.lock
import qs.modules.corners
import qs.modules.wallpaper
import qs.modules.cheatsheet
import qs.modules.settings
import qs.modules.polkit
import qs.modules.switcher
import qs.modules.planner
import qs.modules.ai
import qs.modules.dropzone
import qs.modules.inbox
import qs.modules.welcome
import qs.modules.lens
import qs.modules.capture
import qs.modules.pip
import qs.modules.findmy
import qs.modules.snap
import qs.modules.captions
import qs.modules.expose
import qs.modules.widgets
import qs.modules.pointer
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
            Quickshell.reload(false);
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
    Variants {
        model: Quickshell.screens
        delegate: SidebarWindow {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: Cheatsheet {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: WallpaperPicker {
            required property var modelData
            screen: modelData
        }
    }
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
    Variants {
        model: Quickshell.screens
        delegate: PowerMenu {
            required property var modelData
            screen: modelData
        }
    }
    // Left sidebar: weather, agenda, to-dos, notes
    Variants {
        model: Quickshell.screens
        delegate: PlannerWindow {
            required property var modelData
            screen: modelData
        }
    }
    // First-run welcome (services/Welcome.qml): shown once, on the focused monitor
    Variants {
        model: Quickshell.screens
        delegate: WelcomeWindow {
            required property var modelData
            screen: modelData
        }
    }
    // Desktop tools: captures, folder portals, jobs, storage, colours and meetings
    Variants {
        model: Quickshell.screens
        delegate: ToolsWindow {
            required property var modelData
            screen: modelData
        }
    }
    // Drop Zone: drag files to the right edge for Send to phone, Copy, Compress…
    Variants {
        model: Quickshell.screens
        delegate: DropZoneWindow {
            required property var modelData
            screen: modelData
        }
    }
    // Messages (Lumen Inbox): quick reply, Super+Shift+W
    Variants {
        model: Quickshell.screens
        delegate: InboxPanel {
            required property var modelData
            screen: modelData
        }
    }
    // Lumen Halo (AI)
    Variants {
        model: Quickshell.screens
        delegate: AiPanel {
            required property var modelData
            screen: modelData
        }
    }
    // Talking with Halo (Super+Alt+H)
    Variants {
        model: Quickshell.screens
        delegate: VoiceSheet {
            required property var modelData
            screen: modelData
        }
    }
    // Circle to search (Super+Z)
    Variants {
        model: Quickshell.screens
        delegate: LensWindow {
            required property var modelData
            screen: modelData
        }
    }
    // Pictures and recordings of the screen
    Variants {
        model: Quickshell.screens
        delegate: CaptureWindow {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: RecordingFrame {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: MarkupWindow {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: DrawOverlay {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: VideoPip {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: MusicPip {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: RingOverlay {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: SnapWindow {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: CaptionsOverlay {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: ExposeWindow {
            required property var modelData
            screen: modelData
        }
    }
    // Alt+Tab window switcher
    Variants {
        model: Quickshell.screens
        delegate: SwitcherWindow {
            required property var modelData
            screen: modelData
        }
    }
    // Admin password prompt (Lumen's polkit agent)
    Variants {
        model: Quickshell.screens
        delegate: PolkitPrompt {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: OverviewWindow {
            required property var modelData
            screen: modelData
        }
    }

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

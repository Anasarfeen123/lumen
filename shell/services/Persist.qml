pragma Singleton

// Small shell settings that survive restarts (~/.local/state/lumen/shell.json).
// Add a property here and it is saved automatically.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    // True only for the main shell of a real session: automations that change
    // shared settings (schedules, night light, wallpaper) run here, never in
    // the Settings app or in nested test sessions.
    readonly property bool automates: Quickshell.env("LUMEN_SETTINGS_APP") !== "1" && !Quickshell.env("LUMEN_NESTED")
    readonly property alias data: adapter

    // Test sessions (nested, LUMEN_NESTED) keep their own copy of these
    // preferences, started from yours, so trying things there never changes
    // your real desktop (e.g. a Halo provider picked while testing).
    readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/lumen"
    readonly property bool testing: !!Quickshell.env("LUMEN_NESTED")
    property bool seeded: false
    Process {
        id: seedTestCopy
        command: ["sh", "-c", 'mkdir -p "$1" && [ ! -e "$1/shell-test.json" ] && cp "$1/shell.json" "$1/shell-test.json" 2>/dev/null; true', "sh", root.dir]
        onExited: prefs.reload()
    }
    FileView {
        id: prefs
        path: root.dir + (root.testing ? "/shell-test.json" : "/shell.json")
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) return;
            if (root.testing && !root.seeded) { root.seeded = true; seedTestCopy.running = true; }
            else writeAdapter();
        }

        JsonAdapter {
            id: adapter
            property bool nightLight: false
            property int nightLightTemp: 4500
            property var nightLightExcept: ["gimp", "krita", "inkscape", "darktable", "rawtherapee", "figma", "blender", "photoshop", "affinity", "digikam", "kdenlive", "davinci", "resolve"]
            // Bar & island (Lumen Settings → Bar & Island)
            property bool islandDate: true
            property bool islandWorkspace: true
            property string phoneNotifications: "calls"  // KDE Connect mirrors: "calls" | "all" | "none"
            property bool linkBluetoothAuto: true     // Lumen Link: bring the phone's Bluetooth network up by itself
            property bool linkBluetoothWithAudio: false // …even while Bluetooth headphones play (one radio: audio drops)
            property string islandClock: "roll"       // the island's clock: "roll" (digits slide) | "flip" (split-flap cards)
            property string islandScroll: "timeline"
            property string themeAuto: "off"          // theme by time of day: "off" | "sun" | "custom" (services/ThemeSchedule.qml)
            property string themeDay: "light"
            property string themeNight: "oled"
            property string themeDayFrom: "07:00"
            property string themeNightFrom: "19:00"
            property var sidebarOrder: ["quick", "sound", "tools", "computer"]   // the Controls sidebar's sections, top to bottom
            property var sidebarHidden: []            // …and the ones turned off
            property bool sidebarMoreTools: false     // Controls → Tools: the full set, not just the everyday five
            property string pointerShakeSens: "normal"  // gentle | normal | firm (how hard a shake must be)
            property bool aiUsageTools: false          // opt-in: AI usage page, its scans and reset reminders (services/AiUsage.qml, AiLimits.qml)
            property bool aiLimitReminders: true       // Claude / Codex limit resets (services/AiLimits.qml), once aiUsageTools is on
            property bool folderPortals: false         // opt-in: folder shortcuts beside the workspaces in the Ribbon
            property var aiLimitsSaid: []              // …which reminders were already given
            property var studySaid: []                 // study reminders already given (services/Study.qml)
            property bool pointerShake: true           // shake the pointer to find it (services/PointerGestures.qml)
            property bool touchGestures: false        // rest 3 fingers: circle to search · 4: talk (services/TouchGestures.qml)
            property var widgetsEnabled: []           // your widgets that are turned on (services/Widgets.qml)
            property bool desktopVisualizer: false    // faint audio bars on the wallpaper while music plays
            property bool desktopWidgets: false       // clock, weather and now playing on the wallpaper
            property bool workspaceIcons: true        // the bar's workspaces: each one's app icon (false: dots)
            property bool screenCorners: false        // rounded screen corners (modules/corners/ScreenCorners.qml)
            property int screenCornerRadius: 14
            property bool todoBoard: false           // the planner's to-dos as a board (Next / Doing / Done)
            property var savedCommands: []            // launcher shortcuts: "> cmd", right-click → Save as a shortcut
            property string barVitals: "busy"         // CPU line + memory in the bar: "always" | "busy" | "never"
            property bool pipAuto: true               // a playing video follows you when you leave its workspace
            property string pipCorner: "br"           // video PiP corner: br | bl | tl | tr
            property real pipSize: 0.26               // video PiP width, a fraction of the screen   // scroll on the island: "timeline" | "volume"
            property bool hotCornerLeft: true
            property bool hotCornerRight: true
            // Look & sound (Lumen Settings → Appearance)
            property string iconTheme: "McMojave-circle-dark"   // "system" = the system theme
            property bool uiSounds: true
            property bool lyrics: true            // island lyrics from lrclib.net (sends title + artist)
            // Notifications (Lumen Settings → Notifications)
            property bool notifBanners: true      // show arrivals in the island
            property var mutedApps: []            // app names: history only, no banner or sound
            property bool dndCritical: false      // let critical alerts through Do Not Disturb (off = DND really is quiet)
            property var clipPins: []
            property var seenDevices: []          // USB / Bluetooth / display ids already announced as "New"             // pinned clipboard items: { kind: "text"|"image", text, file }
            property var weatherPlace: null       // { name, lat, lon } — Open-Meteo, set by you
            property string aiProvider: "off"     // "off" | "anthropic" | "ollama"
            property string aiModel: ""           // empty = the provider default
            property var focusSchedule: ({ sleep: { on: false, from: "23:00", to: "07:00" }, work: { on: false, from: "09:00", to: "17:00", weekdays: true } })
            property var focusAllow: []           // apps that may interrupt any Focus mode
            property string nightLightAuto: "off" // "off" | "sun" (sunset→sunrise) | "custom"
            property string nightLightFrom: "21:00"
            property string nightLightTo: "07:00"
            property bool wallpaperByTime: false
            property bool adaptiveUi: true       // evening: warmer accent, calmer motion (after local sunset)
            property string musicApp: "auto"      // music scratchpad: "auto" | "ytmrs" | "ytmusic" | "spotify"
            property bool ytmTheme: true          // ytm-rs's colours follow Lumen's (services/MusicApp.qml)
            property bool studyMusic: true        // a study session resumes your music; its end pauses it
            property bool musicPip: true          // hiding the music scratchpad while music plays opens the music PiP
            property string musicPipCorner: "br"
            property string mailApp: "auto"       // email: "auto" | "aerion" | "web" (services/Accounts.qml)
            property bool findMy: false           // Find my laptop listens for your phone (services/FindMy.qml)
            property bool batteryAware: true      // unplugged: services/LowPower.qml's battery step
            property int batteryDim: 15           // …dims the screen this many percent (0: no)
            property bool batteryCalm: true       // …calmer animations
            property bool batteryDefer: true      // …heavy background jobs wait for the charger
            property bool batteryVisualizer: true // …the music visualiser rests
            property var wallpaperSlots: ({ dawn: "", day: "", dusk: "", night: "" })
            // Lock screen widgets (Lumen Settings → Lock screen)
            property bool lockMedia: true
            property bool lockBattery: true
            property bool lockTimer: true             // start / see a timer on the lock screen
            property bool lockCalendar: true
            property bool lockNotifications: true
            property bool lockPhone: true             // your phone (Lumen Link): battery, linked
            property bool lockMessages: true          // unread chats — counts only, never names or text
            // ── Screen time (services/ScreenTime.qml) ──
            property bool screenTime: true        // record which apps you use, on this machine only
            // ── Halo, in person (services/Halo.qml · Settings → Halo) ──
            property bool haloPresence: false     // Halo's ring: beside the island's clock and in its panel (off: plain icons)
            property bool haloFace: false         // the look: false = the abstract core, true = eyes on the ring
            property string haloName: "Halo"
            property string haloCall: ""          // what Halo calls you ("" = your first name)
            property string haloSayName: ""       // how your name is said out loud: a spelling the voice gets right ("" = as written)
            property string haloMic: "auto"       // "auto" (laptop mic while on Bluetooth headphones) | "headset" (always the default mic)
            property string haloStt: "balanced"   // speech recognition: "fast" (base.en) | "balanced" (small.en) | "best" (large-v3-turbo, discrete GPU)
            property string haloCharacter: "friendly"   // "calm" | "friendly" | "jarvis"
            property string haloChattiness: "helpful"   // "silent" | "helpful" | "companion"
            property string haloVoice: "off"      // spoken replies: "off" | "on" | "headphones"
            property real haloVoiceRate: 1.0
            property bool haloDoctor: false       // experimental, opt-in: the watchful doctor: hogs, drain, heat, disk, crashes
            property var haloDoctorIgnore: []     // apps it never mentions
            property var haloDoctorRest: ({})     // what the doctor said, and until when it stays quiet about it
            property bool haloAway: false         // experimental, opt-in: "while you were away", on your return
            property bool haloMorning: false      // experimental, opt-in: a short brief at the first unlock of the day
            property string haloWrapUp: ""        // experimental, opt-in: the evening wrap-up time ("" = off)
            property string haloLastMorning: ""   // the day the morning brief last ran (yyyy-MM-dd)
            property string haloLastWrap: ""      // … and the evening wrap-up
            property var haloReminders: []
            property var alarms: []               // services/Alarms.qml: [{ id, time "HH:mm", days [0–6], label, on }]
            property var haloMemory: []           // [{ text, at }] — what you asked Halo to remember (Settings → Halo lists it)
            property bool haloUseMemory: false    // experimental, opt-in
            property var haloRoutines: []         // services/Routines.qml
            property var haloWorkflows: ({})      // name → [{ tool, args, say }] (services/Agent.qml)
            property bool haloAgent: false        // experimental, opt-in
            property bool haloConversation: false // experimental, opt-in: after an answer, listen for a follow-up
            property bool haloWake: false         // listen for "hey halo" (off by default; Settings → Halo → Voice)
            property bool haloWakeBattery: false  // … also on battery
            property bool haloBreaks: false       // experimental, opt-in: a nudge after about an hour at the screen
            property string haloBirthday: ""      // "MM-DD" — "my birthday is 12 March"
            property string haloLastBirthday: ""         // Halo carries out multi-step requests with Lumen's tools (services/Agent.qml)
            property bool haloHands: false        // experimental, opt-in: Halo may point, click, scroll, press keys and type (clicks/keys/typing ask first)        // [{ at: ms, text }] — "remind me at 9 to …"
        }
    }
}

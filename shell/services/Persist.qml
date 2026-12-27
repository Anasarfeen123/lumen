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
            property bool softBright: false       // after sunset: turn the screen down for mostly white windows
            property real softBrightFrom: -1      // … the level to go back to
            property var nightLightExcept: ["gimp", "krita", "inkscape", "darktable", "rawtherapee", "figma", "blender", "photoshop", "affinity", "digikam", "kdenlive", "davinci", "resolve"]
            // Bar & island (Lumen Settings → Bar & Island)
            property bool islandDate: true
            property bool islandWorkspace: true
            property string phoneNotifications: "calls"  // KDE Connect mirrors: "calls" | "all" | "none"
            property bool linkBluetoothAuto: true     // Lumen Link: bring the phone's Bluetooth network up by itself
            property bool linkBluetoothWithAudio: false // …even while Bluetooth headphones play (one radio: audio drops)
            property string islandClock: "roll"       // the island's clock: "roll" (digits slide) | "flip" (split-flap cards)
            property string islandScroll: "timeline"
            property var soundPresets: ({})           // { output name: preset } (services/SoundPresets.qml)
            property string islandScreen: "focused"   // more than one screen: "focused" | "all" | a screen's name (services/Island.qml)
            property string themeAuto: "off"          // theme by itself: "off" | "sun" | "custom" | "wallpaper" (services/ThemeSchedule.qml)
            property string themeDay: "light"
            property string themeNight: "oled"
            property string themeDayFrom: "07:00"
            property string themeNightFrom: "19:00"
            property var controlToggles: ["focus", "caffeine", "nightlight", "power"]   // the control centre's toggles, up to four (services/QuickToggles.qml)
            property string pointerShakeSens: "normal"  // easy | normal | hard | yours (how hard a shake must be)
            property real pointerShakeFit: 0            // "yours", as taught: × the usual length …
            property int pointerShakeCount: 6           // … and how many swings
            property bool aiUsageTools: false          // opt-in: AI usage page, its scans and reset reminders (services/AiUsage.qml, AiLimits.qml)
            property bool aiLimitReminders: true       // Claude / Codex limit resets (services/AiLimits.qml), once aiUsageTools is on
            property var aiLimitsSaid: []              // …which reminders were already given
            property var studySaid: []                 // study reminders already given (services/Study.qml)
            property bool pointerShake: true           // shake the pointer to find it (services/PointerGestures.qml)
            property bool touchGestures: false        // rest 3 fingers: circle to search · 4: talk (services/TouchGestures.qml)
            property var widgetsEnabled: []           // your widgets that are turned on (services/Widgets.qml)
            property int captureDelay: 0              // seconds before a picture: 0 | 3 | 10 (services/Capture.qml)
            property string recordSound: "computer"   // recordings: "off" | "computer" | "mic"
            property bool shareQuiet: true            // no banners while an app watches your screen
            property bool borderSignals: true         // coloured borders for admin terminals and agents (services/BorderSignals.qml)
            property bool desktopWidgets: false       // widgets on the wallpaper (services/Desktop.qml)
            property var desktopLayout: ([{ kind: "clock", x: 0, y: 1, size: 1, style: "large" }, { kind: "weather", x: 1, y: 0, size: 1, style: "days" }, { kind: "music", x: 1, y: 1, size: 1, style: "card" }])
            property bool workspaceIcons: true        // the bar's workspaces: each one's app icon (false: dots)
            property bool screenCorners: false        // rounded screen corners (modules/corners/ScreenCorners.qml)
            property int screenCornerRadius: 14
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
            property string haloWeb: "ask"        // looking things up online: "ask" (when you ask for it) | "auto" (when a question needs it) | "off"
            property bool haloWebOffered: false   // asked once whether it should do so by itself
            property string aiModel: ""           // empty = the provider default
            property var focusSchedule: ({ sleep: { on: false, from: "23:00", to: "07:00" }, work: { on: false, from: "09:00", to: "17:00", weekdays: true } })
            property var focusAllow: []           // apps that may interrupt any Focus mode
            property string nightLightAuto: "off" // "off" | "sun" (sunset→sunrise) | "custom"
            property string nightLightFrom: "21:00"
            property string nightLightTo: "07:00"
            property bool wallpaperByTime: false
            property bool adaptiveUi: true       // evening: warmer accent, calmer motion (after local sunset)
            property string musicApp: "auto"      // music scratchpad: "auto" | "ytmrs" (Aeri) | "ytmusic" | "spotify"
            property bool ytmTheme: true          // Aeri's colours follow Lumen's (services/MusicApp.qml)
            property bool studyMusic: true        // a study session resumes your music; its end pauses it
            property bool musicPip: true          // hiding the music scratchpad while music plays opens the music PiP
            property string musicPipCorner: "br"
            property bool mailCount: true         // new mail in the bar (from Aerion)
            property int mailSeen: -1             // … how many were unread when you last looked
            property string mailApp: "auto"       // email: "auto" | "aerion" | "web" (services/Accounts.qml)
            property int inkColour: 0             // Ink: the last colour and size you drew with
            property real inkWidth: 5
            property int remindBefore: 10         // minutes before an event; -1 = never
            property bool faceLight: true         // Face ID: in the dark, light your face with the screen
            property string faceStart: "plugged"  // when it looks by itself: "plugged" | "always" | "ask" (F2)
            property var lockedApps: []           // window classes that ask for your face or password (services/AppLock.qml)
            property bool vaultFace: false        // Passwords: unlock with Face ID
            property string vaultFile: ""         // …where they are; "" = ~/Shared/Passwords.kdbx, or ~/Documents without it
            property bool vaultPasskeys: false    // …and be a security key for the browser (scripts/passkey.py)
            property int vaultLock: 5             // …minutes until they lock again
            property real phoneSeen: 0            // when the phone was last linked (services/Link.qml)
            property bool findMy: false           // Find my laptop listens for your phone (services/FindMy.qml)
            property int batterySaver: 30         // unplugged at or under this %: battery saver by itself (0: never)
            property int batteryBefore: -1        // … the power mode to go back to
            property bool batteryAware: true      // unplugged: services/LowPower.qml's battery step
            property int batteryDim: 15           // …dims the screen this many percent (0: no)
            property bool batteryCalm: true       // …calmer animations
            property bool batteryDefer: true      // …heavy background jobs wait for the charger
            property bool updatesHold: true       // Hyprland and Quickshell wait when everything else updates
            property bool updatesAuto: false      // Flatpak apps and tools update by themselves (services/Updates.qml)
            // Game mode (services/GameMode.qml · Settings → Apps → Games)
            property bool gameAuto: true          // on when a game starts, off when it ends
            property bool gameEffects: true       // …no animations, blur, gaps
            property bool gamePower: true         // …performance power mode
            property bool gameQuiet: true         // …notifications held
            property bool gameMouse: true         // …with a mouse: touchpad off, no pointer acceleration
            property bool gameRoom: true          // …Halo's local models out of memory, and a word when it's tight
            property bool gameHud: false          // numbers in a corner (modules/gaming/GameHud.qml)
            property string gameHudCorner: "top-left"
            property var gameBefore: ({})         // what to go back to, while it's on
            property var gamePlayed: ({})         // { name: { minutes, last } }
            // Wallpaper (services/Wallpapers.qml · Settings → Appearance → Wallpaper)
            property int wallpaperEvery: 0        // a new one every … minutes (0: no)
            property string wallpaperFrom: "All"  // …out of this category
            property real wallpaperChanged: 0     // when it last did
            property var wallpaperFavs: []        // paths
            property real wallpaperDim: 0         // 0–0.7
            property real wallpaperBlur: 0        // 0–1
            property bool wallpaperDrift: false   // moves a little with the workspaces
            property bool wallpaperOnBattery: false   // moving wallpapers move on battery too
            property bool wallpaperLive: false       // Lumen's own pictures that can, move
            property string wallpaperPace: "slow"    // "calm" | "slow" | "lively"
            property var wallpaperSlots: ({ dawn: "", day: "", dusk: "", night: "" })
            // Shown while locked (Lumen Settings → Lock screen)
            property bool lockMedia: true
            property bool lockTimer: true             // the timer that's running
            property bool lockNotifications: true
            property bool lockPhone: true             // your phone's battery (Lumen Link)
            property bool lockMessages: true          // unread chats — counts only, never names or text
            // ── Screen time (services/ScreenTime.qml) ──
            property bool screenTime: true        // record which apps you use, on this machine only
            // ── Halo, in person (services/Halo.qml · Settings → Halo) ──
            property string haloName: "Halo"
            property string haloCall: ""          // what Halo calls you ("" = your first name)
            property string haloSayName: ""       // how your name is said out loud: a spelling the voice gets right ("" = as written)
            property string haloMic: "auto"       // "auto" (laptop mic while on Bluetooth headphones) | "headset" (always the default mic)
            property string haloEars: "auto"      // speech recognition: "auto" (Parakeet if installed, else small.en) | "balanced" (small.en) | "fast" (base.en)
            property string haloCharacter: "friendly"   // "calm" | "friendly" | "jarvis"
            property string haloChattiness: "helpful"   // "silent" | "helpful" | "companion"
            property string haloVoice: "off"      // spoken replies: "off" | "on" | "headphones"
            property string haloVoiceName: ""     // which Kokoro voice ("" = by character)
            property real haloVoiceRate: 1.0
            property bool haloAway: false         // experimental, opt-in: "while you were away", on your return
            property var haloReminders: []
            property var haloPhrases: []          // [{ say, does: [..] }] — "when I say …" (HaloSense)
            property real haloQuietUntil: 0       // Do Not Disturb for a while: when it ends (ms)
            property var alarms: []               // services/Alarms.qml: [{ id, time "HH:mm", days [0–6], label, on }]
            property var haloMemory: []           // [{ text, at }] — what you asked Halo to remember (Settings → Halo lists it)
            property bool haloUseMemory: false    // experimental, opt-in
            property bool haloConversation: false // experimental, opt-in: after an answer, listen for a follow-up
        }
    }
}

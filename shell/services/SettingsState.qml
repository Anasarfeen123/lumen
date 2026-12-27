pragma Singleton
// Lumen Settings state. Settings runs as its OWN Quickshell process
// (shell/settings.qml) — crash-isolated, and using no memory while closed.
//   From the main shell: SettingsState.launch(page) starts it or, if it is
//   already running, switches its page and focuses it.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    property bool open: false
    property string page: Quickshell.env("LUMEN_SETTINGS_PAGE") || "appearance"

    // The sidebar's entries. One with several pages shows them as tabs.
    readonly property var sections: [
        { id: "appearance",    icon: "palette",       label: "Appearance",      pages: ["appearance", "wallpaper", "bar", "windows"] },
        { id: "connections",   icon: "wifi",          label: "Connections",     pages: ["network", "bluetooth", "phone", "server", "accounts"] },
        { id: "display",       icon: "desktop_windows", label: "Display",       pages: ["display"] },
        { id: "sound",         icon: "volume_up",     label: "Sound",           pages: ["sound"] },
        { id: "input",         icon: "keyboard",      label: "Mouse & keyboard", pages: ["mouse", "keyboard"] },
        { id: "power",         icon: "battery_full",  label: "Power",           pages: ["power"] },
        { id: "notifications", icon: "notifications", label: "Notifications",   pages: ["notifications"] },
        { id: "ai",            icon: "auto_awesome",  label: "Halo",            pages: ["ai", "ai-models"] },
        { id: "apps",          icon: "apps",          label: "Apps",            pages: ["apps", "games", "notes", "whatsapp", "amazecc"] },
        { id: "security",      icon: "lock",          label: "Lock & security", pages: ["lock", "faceid", "security", "findmy"] },
        { id: "system",        icon: "computer",      label: "System",          pages: ["system", "updates", "backup", "advanced"] }
    ]
    readonly property var section: sections.find(s => s.pages.includes(page)) ?? sections[0]
    readonly property var visibleSections: {
        const ids = visiblePages.map(p => p.id), q = search.trim().toLowerCase();
        return q === "" ? sections : sections.filter(s => s.label.toLowerCase().includes(q) || s.pages.some(p => ids.includes(p)));
    }
    // Open a section: at the page that matches what you searched for, else its first
    function openSection(s) {
        const ids = visiblePages.map(p => p.id);
        page = s.pages.find(p => ids.includes(p)) ?? s.pages[0];
    }
    // Pages that were folded into another: their old names still open the right one
    readonly property var folded: ({ "ai-voice": "ai", "ai-abilities": "ai", "ai-day": "ai", connections: "network", input: "mouse", about: "system" })
    onPageChanged: if (folded[page]) page = folded[page]
    Component.onCompleted: if (folded[page]) page = folded[page]

    // Every page: its tab's name, and what finds it in search
    readonly property var pages: [
        { id: "appearance", icon: "palette",             label: "Theme",               keys: "theme dark light accent colour transparency glass blur motion clock 12 24 icons sounds desktop widgets login screen wallpaper music bars" },
        { id: "wallpaper", icon: "wallpaper",           label: "Wallpaper",           keys: "background picture shuffle match accent video live moving favourites blur dim slideshow rotate" },
        { id: "bar", icon: "top_panel_open",      label: "Bar & Island",        keys: "island date workspace hot corners" },
        { id: "windows", icon: "select_window",       label: "Windows",             keys: "gaps corners rounding border animation speed focus follows mouse terminal swallow replace" },
        { id: "ai", icon: "auto_awesome",        label: "General",             keys: "halo on off name character personality chattiness jarvis voice talk speak speech whisper piper listen microphone memory remember brief wrap-up away reminders doctor" },
        { id: "ai-models", icon: "neurology",           label: "Models",              keys: "halo ai provider model claude anthropic openai gemini ollama local cloud api key server download privacy" },
        { id: "network", icon: "wifi",                label: "Network",             keys: "wifi wi-fi internet airplane vpn warp cloudflare dns" },
        { id: "bluetooth", icon: "bluetooth",           label: "Bluetooth",           keys: "devices headphones pair connect battery" },
        { id: "phone", icon: "phonelink",           label: "Phone",               keys: "lumen link phone link kde connect android iphone pair find ring send file clipboard sync usb tethering hotspot address bluetooth" },
        { id: "server", icon: "dns",                 label: "Server",              keys: "server home nas ssh tailscale docker containers disk backup shared folder sync syncthing remote files terminal" },
        { id: "accounts", icon: "calendar_month",      label: "Calendar & mail",     keys: "calendar email mail ical google gmail imap inbox accounts" },
        { id: "apps", icon: "apps",                label: "Default apps",        keys: "default apps browser files file manager editor code terminal system monitor brave firefox dolphin kitty" },
        { id: "games", icon: "sports_esports",      label: "Games",               keys: "game mode gaming steam heroic lutris proton fps performance stats overlay mangohud time played" },
        { id: "notes", icon: "edit_note",           label: "Notes",               keys: "notes notepad markdown write sync phone syncthing obsidian scratchpad folder" },
        { id: "whatsapp", icon: "forum",               label: "WhatsApp",            keys: "whatsapp messages chat reply inbox whatsie contacts focus mute previews calls" },
        { id: "amazecc", icon: "school",              label: "AmazeCC",             keys: "amazecc vit vtop college university timetable classes attendance marks grades exams cat fat schedule semester reminders" },
        { id: "display", icon: "brightness_6",        label: "Display",             keys: "brightness soften bright white windows flash dim night light warmth" },
        { id: "sound", icon: "volume_up",           label: "Sound",               keys: "volume output input microphone speaker headphones music lyrics" },
        { id: "keyboard", icon: "keyboard",            label: "Keyboard & Gestures", keys: "shortcuts change rebind keybinds cheatsheet touchpad gestures corners" },
        { id: "mouse", icon: "mouse",               label: "Mouse & touchpad",    keys: "mouse touchpad cursor arrow size hide find shake style pointer speed acceleration tap click natural scrolling scroll speed palm typing repeat delay rate keyboard layout language gestures left handed" },
        { id: "power", icon: "battery_charging_80", label: "Power",               keys: "battery saver performance idle sleep suspend lock timeout screen off charge limit health" },
        { id: "notifications", icon: "notifications",       label: "Notifications",       keys: "focus do not disturb dnd banners mute apps sound history" },
        { id: "lock", icon: "lock",                label: "Lock screen",         keys: "widgets password unlock" },
        { id: "faceid", icon: "face",                label: "Face ID",             keys: "face unlock gaze camera liveness anti photo calibrate strictness" },
        { id: "security", icon: "shield",              label: "Security",            keys: "security firewall ssh secure boot encryption selinux logins privacy" },
        { id: "findmy", icon: "travel_explore",      label: "Find my devices",     keys: "find my laptop phone device lost stolen ring locate location lock remote phone theft ntfy" },
        { id: "system", icon: "computer",            label: "About",               keys: "about version hyprland quickshell welcome tour system hardware cpu gpu nvidia amd memory ram disk storage battery temperature kernel" },
        { id: "updates", icon: "system_update",       label: "Updates",             keys: "update upgrade dnf flatpak packages security software apps tools everything automatic npm codex claude aeri" },
        { id: "backup", icon: "backup",              label: "Backup & recovery",   keys: "backup restore snapshot rsync drive usb external files recovery safe mode reset settings config" },
        { id: "advanced", icon: "tune",                label: "Advanced",            keys: "advanced config files local.lua session.env logs journal verify doctor reset reload rebuild developer debug version" }
    ]
    property string search: ""
    readonly property var visiblePages: {
        const q = search.trim().toLowerCase();
        if (q === "") return pages;
        return pages.filter(p => (p.label + " " + p.keys).toLowerCase().includes(q));
    }

    function show(p) { p = folded[p] ?? p; if (p && pages.some(x => x.id === p)) page = p; open = true; }
    function toggle() { open = !open; }

    // One settings app per Hyprland session, found by its pid file — never
    // another session's (several Lumen sessions can run at once).
    readonly property string pidFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-settings-"
                                      + (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "default") + ".pid"

    // Main shell → the settings app (reuse this session's, or start it)
    function launch(p) {
        // Drop every inherited file but stdin/out/err first. A shell that
        // Quickshell's crash handler relaunched leaves its "you are the
        // relaunch" memfd open in everything it starts — a `qs` that inherits
        // it loads shell.qml instead of settings.qml, and a second bar appears.
        Quickshell.execDetached(["sh", "-c",
            'for f in /proc/$$/fd/*; do fd=${f##*/}; [ "$fd" -gt 2 ] 2>/dev/null && eval "exec $fd>&-" 2>/dev/null; done; ' +
            'pid=$(cat "$3" 2>/dev/null) && tr "\\0" " " < "/proc/$pid/cmdline" 2>/dev/null | grep -q settings.qml && ' +
            '{ qs ipc --pid "$pid" call settings open "$2" >/dev/null 2>&1; hyprctl dispatch "hl.dsp.focus({ window = \\"pid:$pid\\" })" >/dev/null 2>&1; exit 0; }; ' +
            'LUMEN_SETTINGS_PAGE="$2" exec qs -p "$1/shell/settings.qml"', "sh", Theme.lumenRoot, p || "appearance", pidFile]);
    }
    // Settings app → main shell (wallpaper picker, cheatsheet live there)
    function shellCall(target, fn) {
        Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-shell-ipc", target, fn]);
    }

    // Colour previews for theme/accent pickers (generated by theme/build.py)
    property var previews: ({ themes: [], accents: [] })
    FileView {
        path: Theme.lumenRoot + "/generated/previews.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.previews = JSON.parse(text()); } catch (e) {} }
    }

    function lumen(args) { Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen"].concat(args)); }

}

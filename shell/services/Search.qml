pragma Singleton

// Launcher results. A single reactive list built from the query + mode, so
// async providers (calculator, clipboard) slot in as soon as they answer.
//
// Result shape: { kind, title, subtitle, icon (image path) | glyph (symbol)
//                 | emoji, badge, destructive?, run: function }
//
// Search mode prefixes:  ">"  run a shell command   "?"  web search only
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower
import qs.theme

Singleton {
    id: root

    // Change to your preferred engine; %s is replaced by the query.
    readonly property string webSearchUrl: "https://duckduckgo.com/?q=%s"

    readonly property var actions: [
        { title: "Captures", glyph: "screenshot_monitor", keys: "screenshots recordings videos trim gif workbench history annotate crop blur captures", fn: () => DesktopTools.show("screenshots") },
        { title: "Folders & shelf", glyph: "folder_open", keys: "folders portals pinned files shelf browse", fn: () => DesktopTools.show("folders") },
        { title: "File jobs", glyph: "swap_horiz", keys: "files operations queue copy move compress progress cancel jobs", fn: () => DesktopTools.show("operations") },
        { title: "Storage", glyph: "hard_drive", keys: "storage disk space large folders usage size explorer", fn: () => DesktopTools.show("storage") },
        { title: "Dev servers & containers", glyph: "terminal", keys: "dev server servers containers docker podman localhost node next vite memory stop kill running", fn: () => DesktopTools.show("dev") },
        { title: "Saved colours", glyph: "palette", keys: "colour color clipboard palette hex rgb hsl swatches", fn: () => DesktopTools.show("colours") },
        { title: "Meeting", glyph: "video_call", keys: "meeting tray call microphone camera devices notes", fn: () => DesktopTools.show("meeting") },
        { title: "Lock", glyph: "lock", keys: "lock screen", cmd: ["loginctl", "lock-session"] },
        { title: "Suspend", glyph: "bedtime", keys: "sleep suspend", cmd: ["systemctl", "suspend"] },
        { title: "Log out", glyph: "logout", keys: "logout log out exit sign out", cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"], destructive: true },
        { title: "Restart", glyph: "restart_alt", keys: "restart reboot", cmd: ["systemctl", "reboot"], destructive: true },
        { title: "Restart into BIOS settings", glyph: "memory", keys: "bios uefi firmware setup reboot restart boot order", cmd: ["systemctl", "reboot", "--firmware-setup"], destructive: true },
        { title: "Shut down", glyph: "power_settings_new", keys: "shutdown shut down power off poweroff", cmd: ["systemctl", "poweroff"], destructive: true },
        { title: "Draw on the screen", glyph: "draw", keys: "draw on screen annotate ink pen marker highlight presentation scribble", fn: () => DrawState.open = true , delay: true },
        { title: "Passwords", common: true, glyph: "key", keys: "passwords vault login keepass authenticator otp totp 2fa codes generate secret", fn: () => Vault.show(), delay: true },
        { title: "Circle to search", glyph: "gesture", keys: "circle to search lens look up what is this screen google lens ocr", fn: () => Lens.start() , delay: true },
        { title: "Talk to Halo", glyph: "mic", keys: "talk voice speak halo jarvis listen", fn: () => Halo.talk() },
        { title: "Screenshot (region)", common: true, glyph: "screenshot_region", keys: "screenshot capture snip", cmd: [Theme.lumenRoot + "/scripts/screenshot.sh", "region"], delay: true },
        { title: "Translate text on screen", glyph: "translate", keys: "translate screen text ocr language foreign english meaning", fn: () => Lens.startTranslate() , delay: true },
        { title: "Share my theme", glyph: "palette", keys: "share theme export look accent wallpaper pack", cmd: ["sh", "-c", 'f=$("$0" theme-export) && notify-send -a Lumen "Theme saved" "$f — lumen sync theme-import <file> applies it"', Theme.lumenRoot + "/scripts/lumen-sync.sh"] },
        { title: "Export my setup", glyph: "ios_share", keys: "export setup backup settings move new computer lumen sync carry", cmd: ["sh", "-c", 'f=$("$0" export) && notify-send -a Lumen "Setup exported" "$f — lumen sync import <file> on the other computer"', Theme.lumenRoot + "/scripts/lumen-sync.sh"] },
        { title: "Continue on my phone", glyph: "phone_android", keys: "continue phone handoff send video music youtube playing to phone", fn: () => Handoff.toPhone() },
        { title: "Continue on this PC", glyph: "computer", keys: "continue pc computer handoff phone playing video music youtube from phone", fn: () => Handoff.toPc() },
        { title: "Study", glyph: "auto_stories", keys: "study academics courses exams revise college amazecc hub", fn: () => Amazecc.launch("study") },
        { title: "Past papers", glyph: "quiz", keys: "past papers pyq pyqs question papers previous year cat fat exam practice", fn: () => Amazecc.launch("papers") },
        { title: "Lecture plan", glyph: "event_note", keys: "lecture plan lectures topics syllabus missed classes course plan", fn: () => Amazecc.launch("lectures") },
        { title: "Flashcards", glyph: "style", keys: "flashcards cards revise quiz memorise spaced repetition cheat sheet", fn: () => Amazecc.launch("cards") },
        { title: "Find in my notes", glyph: "manage_search", keys: "find notes academics search pdf slides documents", fn: () => Amazecc.launch("find") },
        { title: "Campus events and buses", glyph: "event", keys: "events campus conferences workshops bus buses route stop", fn: () => Amazecc.launch("events") },
        { title: "AI limits", glyph: "hourglass_top", keys: "ai limits claude codex reset usage rate limit ccusage tokens when", fn: () => AiLimits.show() },
        { title: "Find my pointer", glyph: "my_location", keys: "find pointer cursor mouse where lost locate", fn: () => PointerFinder.find(), delay: true },
        { title: "All windows", glyph: "view_cozy", keys: "expose all windows every workspace grid overview mission control", fn: () => Expose.show(), delay: true },
        { title: "Scan a QR code", glyph: "qr_code_scanner", keys: "qr code scan barcode wifi link read", fn: () => HaloExtras.scanQr() },
        { title: "Take meeting notes", glyph: "edit_note", keys: "take meeting notes record call summary transcript minutes", state: () => MeetingNotes.recording, fn: () => MeetingNotes.recording ? MeetingNotes.stop() : MeetingNotes.start() },
        { title: "Live captions", glyph: "closed_caption", keys: "live captions subtitles transcribe video call deaf hear text speech", state: () => Captions.on, fn: () => Captions.toggle() },
        { title: "Mirror", glyph: "photo_camera_front", keys: "mirror webcam camera check myself selfie before call preview", cmd: [Theme.lumenRoot + "/scripts/mirror.sh"] },
        { title: "Turn the screen off", glyph: "desktop_access_disabled", keys: "screen off display off dpms blank monitor off keep awake music", cmd: ["sh", "-c", 'sleep 0.6; hyprctl dispatch "hl.dsp.dpms({ action = [[off]] })"'], delay: true },
        { title: "Bring back lost windows", glyph: "move_selection_left", keys: "lost windows off screen offscreen missing window gone recover rescue", cmd: [Theme.lumenRoot + "/scripts/lost-windows.sh"] },
        { title: "AI usage & reset reminders", glyph: "hourglass_top", keys: "ccusage claude codex ai usage token reset quota limits reminder", fn: () => { Persist.data.aiUsageTools = true; DesktopTools.show("usage"); } },
        { title: "AmazeCC", glyph: "school", keys: "amazecc college vtop vit app attendance timetable marks grades exams cgpa circulars library proctor", fn: () => Amazecc.launch("") },
        { title: "Laundry schedule", glyph: "local_laundry_service", keys: "laundry wash clothes hostel room collection amazecc", fn: () => Amazecc.launch("laundry") },
        { title: "Mess menu", glyph: "restaurant", keys: "mess menu breakfast lunch snacks dinner hostel food amazecc", fn: () => Amazecc.launch("mess") },
        { title: "Grades & GPA simulator", glyph: "school", keys: "grades cgpa sgpa semester history predictor simulator credits amazecc", fn: () => Amazecc.launch("grades") },
        { title: "Scrolling screenshot", glyph: "swipe_down", keys: "scrolling screenshot long screenshot full page capture scroll", cmd: [Theme.lumenRoot + "/scripts/screenshot.sh", "scroll"], delay: true },
        { title: "Record a region", glyph: "screen_record", keys: "record region area recording video stop", cmd: [Theme.lumenRoot + "/scripts/screen-record.sh", "toggle", "region"], delay: true },
        { title: "Picture in picture", glyph: "picture_in_picture", keys: "pip picture in picture float video window on top", state: () => Pip.active, fn: () => Pip.toggle(), delay: true },
        { title: "Choose a wallpaper", glyph: "wallpaper", keys: "wallpaper background picker choose change", fn: () => Wallpapers.show() },
        { title: "Record screen", glyph: "screen_record", keys: "record screen recording video", cmd: [Theme.lumenRoot + "/scripts/screen-record.sh", "toggle", "screen"], delay: true },
        { title: "Colour picker", glyph: "colorize", keys: "color colour picker eyedropper hex", fn: () => DesktopTools.pickColour(), delay: true },
        { title: "Dark theme", glyph: "dark_mode", keys: "theme dark", cmd: [Theme.lumenRoot + "/bin/lumen", "theme", "dark"] },
        { title: "Midnight theme", glyph: "nights_stay", keys: "theme midnight blue", cmd: [Theme.lumenRoot + "/bin/lumen", "theme", "midnight"] },
        { title: "Dusk theme", glyph: "wb_twilight", keys: "theme dusk warm dark brown", cmd: [Theme.lumenRoot + "/bin/lumen", "theme", "dusk"] },
        { title: "Paper theme", glyph: "menu_book", keys: "theme paper warm light cream sepia", cmd: [Theme.lumenRoot + "/bin/lumen", "theme", "paper"] },
        { title: "OLED theme", glyph: "contrast", keys: "theme oled black amoled", cmd: [Theme.lumenRoot + "/bin/lumen", "theme", "oled"] },
        { title: "Light theme", glyph: "light_mode", keys: "theme light day", cmd: [Theme.lumenRoot + "/bin/lumen", "theme", "light"] },
        { title: "Accent: Ion", glyph: "palette", keys: "accent colour color ion cyan blue", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "ion"] },
        { title: "Accent: Ember", glyph: "palette", keys: "accent colour color ember amber orange", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "ember"] },
        { title: "Accent: Iris", glyph: "palette", keys: "accent colour color iris violet purple", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "iris"] },
        { title: "Accent: Jade", glyph: "palette", keys: "accent colour color jade green mint", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "jade"] },
        { title: "Accent: Sky", glyph: "palette", keys: "accent colour color sky blue", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "sky"] },
        { title: "Accent: Orchid", glyph: "palette", keys: "accent colour color orchid pink magenta purple", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "orchid"] },
        { title: "Accent: Rose", glyph: "palette", keys: "accent colour color rose red pink", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "rose"] },
        { title: "Accent: Lime", glyph: "palette", keys: "accent colour color lime green yellow", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "lime"] },
        { title: "Accent from wallpaper", glyph: "wallpaper", keys: "accent colour color wallpaper match adaptive", cmd: [Theme.lumenRoot + "/bin/lumen", "accent", "wallpaper"] },

        // Live system actions — they run here, no terminal needed
        { title: "Mute microphone", glyph: "mic_off", keys: "mute mic microphone unmute", state: () => Audio.micMuted, fn: () => Audio.toggleMicMute() },
        { title: "Next sound output", glyph: "speaker_group", keys: "switch sound output device speakers headphones next audio", when: () => Audio.sinks.length > 1, fn: () => Audio.nextSink() },
        { title: "Close every window here", glyph: "tab_close", keys: "close all windows workspace clear everything", when: () => root.windowsHere().length > 1, destructive: true, fn: () => root.windowsHere().forEach(a => Hypr.closeWindow(a)) },
        { title: "Empty the trash", glyph: "delete_sweep", keys: "empty trash bin wastebasket delete free space", cmd: ["gio", "trash", "--empty"], destructive: true },
        { title: "Mute sound", glyph: "volume_off", keys: "mute sound audio volume unmute speaker", state: () => Audio.muted, fn: () => Audio.toggleMute() },
        { title: "Wi-Fi", glyph: "wifi", keys: "wifi wi-fi wireless network internet on off", state: () => Network.wifiEnabled, fn: () => Network.setWifiEnabled(!Network.wifiEnabled) },
        { title: "Bluetooth", glyph: "bluetooth", keys: "bluetooth bt on off", state: () => Bluetooth.enabled, fn: () => Bluetooth.setEnabled(!Bluetooth.enabled) },
        { title: "Airplane mode", glyph: "flight", keys: "airplane flight mode radios", state: () => Airplane.on, fn: () => Airplane.toggle() },
        { title: "Game mode", glyph: "sports_esports", keys: "game mode gaming effects off fps", state: () => GameMode.on, fn: () => GameMode.toggle() },
        { title: "Keyboard backlight", glyph: "keyboard", keys: "keyboard backlight keys light brightness", when: () => KbdLight.available, fn: () => KbdLight.cycle() },
        { title: "WARP", glyph: "cloud", keys: "warp cloudflare vpn 1.1.1.1", when: () => Warp.available, state: () => Warp.connected, fn: () => Warp.toggle() },
        { title: "VPN", glyph: "vpn_key", keys: "vpn wireguard openvpn tunnel", when: () => Vpn.available, state: () => Vpn.active, fn: () => Vpn.toggle() },
        { title: "Caffeine (keep awake)", glyph: "coffee", keys: "caffeine awake keep awake no sleep inhibit", state: () => Caffeine.on, fn: () => Caffeine.toggle() },
        ...SoundPresets.options.map(o => ({ title: "Sound: " + o.label, glyph: "graphic_eq", keys: "sound preset equaliser equalizer eq " + o.label, when: () => Audio.ready && SoundPresets.current !== o.id, fn: () => SoundPresets.set(o.id) })),
        { title: "Arrange desktop widgets", glyph: "widgets", keys: "desktop widgets wallpaper clock weather calendar customise arrange", delay: true, fn: () => Desktop.edit() },
        { title: "Desktop widgets", glyph: "widgets", keys: "desktop widgets wallpaper show hide", state: () => Desktop.on, fn: () => Persist.data.desktopWidgets = !Desktop.on },
        { title: "Night light", glyph: "nightlight", keys: "night light warm blue light filter", state: () => NightLight.enabled, fn: () => NightLight.toggle() },
        { title: "Do Not Disturb", glyph: "do_not_disturb_on", keys: "dnd do not disturb quiet silence notifications focus", state: () => Notifications.dnd, fn: () => Notifications.setDnd(!Notifications.dnd) },
        { title: "Focus: Deep work", glyph: "psychology", keys: "focus deep work pomodoro concentrate", fn: () => Focus.set("deep") },
        { title: "Focus: Study", glyph: "school", keys: "focus study learn pomodoro", fn: () => Focus.set("study") },
        { title: "Focus: Work", glyph: "work", keys: "focus work mode", fn: () => Focus.set("work") },
        { title: "Your games", glyph: "sports_esports", keys: "games library play steam heroic lutris covers", fn: () => { if (!Games.open) Games.toggle(); } },
        { title: "Game stats", glyph: "speed", keys: "game stats overlay hud fps gpu temperature corner", state: () => Persist.data.gameHud, fn: () => { Persist.data.gameHud = !Persist.data.gameHud; } },
        { title: "Focus: Game", glyph: "sports_esports", keys: "focus game gaming mode performance", fn: () => Focus.set("game") },
        { title: "Focus: Sleep", glyph: "bedtime", keys: "focus sleep night bedtime", fn: () => Focus.set("sleep") },
        { title: "Focus off", glyph: "do_not_disturb_off", keys: "focus off normal", fn: () => Focus.set("off") },
        { title: "Performance mode", glyph: "bolt", keys: "power performance profile fast", fn: () => { PowerProfiles.profile = PowerProfile.Performance; } },
        { title: "Balanced power", glyph: "balance", keys: "power balanced profile", fn: () => { PowerProfiles.profile = PowerProfile.Balanced; } },
        { title: "Battery saver", glyph: "battery_saver", keys: "power saver battery eco profile", fn: () => { PowerProfiles.profile = PowerProfile.PowerSaver; } },
        { title: "Window glass", glyph: "blur_on", keys: "glass transparency blur windows", cmd: [Theme.lumenRoot + "/bin/lumen", "transparency", "toggle"] },
        { title: "Copy text from screen", glyph: "document_scanner", keys: "ocr copy text screen read", cmd: [Theme.lumenRoot + "/scripts/screen-text.sh"], delay: true },
        { title: "Add a wallpaper", glyph: "add_photo_alternate", keys: "add wallpaper own picture video live background import", fn: () => Wallpapers.add() },
        { title: "Shuffle wallpaper", glyph: "shuffle", keys: "wallpaper random shuffle background", fn: () => Wallpapers.random() },
        { title: "Control centre", glyph: "tune", keys: "control centre center quick settings", fn: () => Sidebar.show("controls") },
        { title: "Notifications", glyph: "notifications", keys: "notifications history", fn: () => Sidebar.show("notifications") },
        { title: "Planner", glyph: "event_note", keys: "planner calendar agenda todo notes weather", fn: () => { Planner.open = true; } },
        { title: "Lumen Halo", glyph: "auto_awesome", keys: "halo ai assistant ask chat claude ollama", fn: () => Ai.show() },
        { title: "About this computer", glyph: "monitor_heart", keys: "system inspector cpu gpu memory ram disk temperature hardware stats", fn: () => SettingsState.launch("system") },
        { title: "Update everything", glyph: "system_update", keys: "update upgrade apps software system packages everything all", fn: () => { SettingsState.launch("updates"); if (Updates.count > 0) Updates.install(); else Updates.check(); } },
        { title: "Security", glyph: "shield", keys: "security firewall updates ssh secure boot encryption", fn: () => SettingsState.launch("security") },
        { title: "Find my phone", glyph: "phone_in_talk", keys: "find my phone ring locate lost link", fn: () => Link.connected ? Link.ring() : SettingsState.launch("findmy") },
        { title: "Server terminal", glyph: "dns", keys: "server terminal ssh connect remote", when: () => Server.chosen, fn: () => Server.terminal() },
        { title: "Server files", glyph: "folder_open", keys: "server files sftp folder remote browse", when: () => Server.chosen, fn: () => Server.files("") },
        { title: "Back up to the server", glyph: "backup", keys: "server backup copy now", when: () => Server.chosen, fn: () => Server.backUp() },
        { title: "Shared folder", glyph: "folder_shared", keys: "shared folder sync phone server laptop syncthing", when: () => !!Server.kept.syncId, fn: () => Server.openShared() },
        { title: "Send a file to my phone", glyph: "upload_file", keys: "send file phone share transfer link", fn: () => Link.connected ? Link.pickAndSend() : SettingsState.launch("phone") },
        { title: "Send clipboard to my phone", glyph: "content_paste_go", keys: "send clipboard phone copy link", fn: () => Link.connected ? Link.sendClipboard() : SettingsState.launch("phone") },
        { title: "Send a screenshot to my phone", glyph: "screenshot_region", keys: "screenshot phone send share link", fn: () => Link.connected ? Link.screenshotToPhone() : SettingsState.launch("phone") },
        { title: "Lumen Link", glyph: "phonelink", keys: "phone link kde connect pair connect android iphone", fn: () => SettingsState.launch("phone") },
        { title: "Settings", glyph: "settings", keys: "settings preferences options configure lumen", common: true, fn: () => SettingsState.launch("") },
        { title: "Keyboard shortcuts", glyph: "keyboard", keys: "shortcuts keybinds cheatsheet keys help", fn: () => CheatsheetState.open = true },
    ]
    function windowsHere() {
        const id = Hyprland.focusedWorkspace?.id;
        return Hyprland.toplevels.values.filter(t => t.workspace?.id === id).map(t => t.lastIpcObject?.address ?? ("0x" + t.address));
    }
    // Settings pages as search results ("settings network", "bluetooth settings", "wifi")
    // "Sound settings"; a tab names its section too when they differ ("Halo settings · Models")
    function settingsTitle(pg) {
        const s = SettingsState.sections.find(s => s.pages.includes(pg.id));
        return !s || s.pages.length === 1 || s.label === pg.label ? pg.label + " settings" : s.label + " settings · " + pg.label;
    }
    readonly property var settingsActions: SettingsState.pages.map(pg => ({
        title: settingsTitle(pg), label: pg.label, setting: true, glyph: pg.icon, keys: "settings preferences " + pg.label + " " + pg.keys, fn: () => SettingsState.launch(pg.id) }))

    // Project folders, the one you worked in last first
    property var projects: []
    Process {
        id: projectScan
        command: [Theme.lumenRoot + "/scripts/projects.sh"]
        stdout: StdioCollector { onStreamFinished: root.projects = text.split("\n").filter(Boolean) }
    }
    function openProject(dir) {
        // Your editor (Settings → Apps; else the first one installed) + a terminal in the folder
        const mine = Theme.tokens.prefs?.app_editor ?? "";
        const editors = (mine ? [mine] : []).concat(["code", "codium", "zed", "kate"]).map(e => e + " .");
        Quickshell.execDetached(["sh", "-c", 'cd "$1" && shift && exec "$@"', "sh", dir, Theme.lumenRoot + "/bin/lumen-launch"].concat(editors));
        if (mine !== "nvim") Quickshell.execDetached(["kitty", "--directory", dir]);      // Neovim has its own
    }
    readonly property string termRun: Theme.lumenRoot + "/scripts/term-run.sh"
    function boxDo(c, what) {
        if (what === "logs") Quickshell.execDetached(["kitty", root.termRun, c.tool, "logs", "--tail", "200", "-f", c.id]);
        else if (what === "shell") Quickshell.execDetached(["kitty", root.termRun, c.tool, "exec", "-it", c.id, "sh"]);
        else Quickshell.execDetached(["sh", "-c", 'if e=$("$1" "$2" "$3" 2>&1 >/dev/null); then notify-send -a Lumen "$4" "$5"; else notify-send -a Lumen "$4 did not $2" "$e"; fi',
                                      "sh", c.tool, what, c.id, c.name, ({ start: "Started", stop: "Stopped", restart: "Restarted" })[what]]);
    }
    readonly property var projectTools: [
        { id: "work", also: "workspace", label: "everything", title: n => "Work on " + n, menu: "Neovim, Claude and its server", icon: "space_dashboard", argv: d => [Theme.lumenRoot + "/scripts/work.sh", "open", d] },
        { id: "copy", also: "worktree", label: "a copy", title: n => "Claude on a copy of " + n, menu: "Claude on its own copy", icon: "fork_right", argv: d => ["kitty", "--directory", d, Theme.lumenRoot + "/scripts/work.sh", "copy", d, "claude"] },
        { id: "nvim", also: "neovim", label: "Neovim", icon: "edit_note", argv: d => ["kitty", "--directory", d, root.termRun, "nvim", "."] },
        { id: "claude", also: "", label: "Claude", icon: "smart_toy", argv: d => ["kitty", "--directory", d, root.termRun, "claude"] },
        { id: "codex", also: "", label: "Codex", icon: "code_blocks", argv: d => ["kitty", "--directory", d, root.termRun, "codex"] },
        { id: "zed", also: "", label: "Zed", icon: "code", argv: d => ["sh", "-c", 'cd "$1" && exec "$2" "zed ." "zeditor ."', "sh", d, Theme.lumenRoot + "/bin/lumen-launch"] },
        { id: "terminal", also: "term", label: "a terminal", icon: "terminal", argv: d => ["kitty", "--directory", d] }
    ]
    function projectHits(want, least, most) {
        return root.projects.map((d, i) => ({ d, i, s: want ? Fuzzy.score(want, d.split("/").pop()) : 1 }))
            .filter(x => x.s >= least).sort((a, b) => b.s - a.s || a.i - b.i).slice(0, most).map(x => x.d);
    }
    function projectRow(dir, tool) {
        const name = dir.split("/").pop(), where = dir.replace(Quickshell.env("HOME"), "~");
        return { kind: "project", group: "Projects", path: dir, title: tool ? (tool.title ? tool.title(name) : name + " in " + tool.label) : name, subtitle: where, glyph: tool ? tool.icon : "folder_code",
                 badge: "Open", run: () => tool ? Quickshell.execDetached(tool.argv(dir)) : root.openProject(dir) };
    }

    // "ports", "port 3000", "kill 3000" → { want, end }
    function portQuery(q) {
        let m = /^(?:ports?|localhost)(?:[\s:]+(\S*))?$/i.exec(q);
        if (m) return { want: (m[1] ?? "").toLowerCase(), end: false };
        m = /^(?:kill|end|stop|free)\s+(?:port\s*)?:?(\d{2,5})$/i.exec(q);
        return m ? { want: m[1], end: true } : null;
    }
    readonly property var boxQuery: /^(?:podman|docker|containers?)(?:\s+(.*))?$/i

    // The names in ~/.ssh/config, for "ssh …" (names only; nothing else is read from it)
    property var sshHosts: []
    Process {
        id: sshScan
        command: ["sh", "-c", 'awk \'tolower($1) == "host" { for (i = 2; i <= NF; i++) if ($i !~ /[*?!]/ && $i !~ /^-/) print $i }\' "$HOME/.ssh/config" 2>/dev/null']
        stdout: StdioCollector { onStreamFinished: root.sshHosts = [...new Set(text.split("\n").filter(Boolean))] }
    }

    // Keep the calculator fed as the query changes
    Connections {
        target: Overview
        function onQueryChanged() {
            if (Overview.mode !== "search") return;
            Calc.evaluate(Overview.query.trim());
            if (/^(kill|end|top)\b/i.test(Overview.query.trim())) SearchMore.refreshProcs();
            if (root.portQuery(Overview.query.trim())) SearchMore.refreshPorts();
            if (root.boxQuery.test(Overview.query.trim())) SearchMore.refreshContainers();
            const fq = /^f\s+(.+)$/i.exec(Overview.query.trim());
            if (fq) SearchMore.find(fq[1].trim());
            const tr = root.translateQuery(Overview.query);
            if (tr) Translator.soon(tr);
            const tq = root.timeQuery(Overview.query);
            if (tq) SearchMore.findTimes(tq);
            const sq = /^s\s+(.+)$/i.exec(Overview.query.trim());
            if (sq) Study.find(sq[1].trim());
        }
        function onModeChanged() {
            if (Overview.mode === "clipboard") { Clipboard.filter = "all"; Clipboard.refresh(); }
            if (Overview.mode === "emoji") Emoji.ensure();
        }
        function onOpenChanged() {
            if (!Overview.open) return;
            projectScan.running = true;
            sshScan.running = true;
            Layouts.refresh();
            Games.refresh();
            Notes.refresh();                // "n …" searches today's notes
            SearchMore.refresh();           // recent files, tmux sessions
            if (Overview.mode === "clipboard") Clipboard.refresh();
            if (Overview.mode === "emoji") Emoji.ensure();
        }
    }

    // "tr good morning to tamil", "translate where is the station into french"
    function translateQuery(q) { const m = /^(?:tr|translate)\s+(\S.*)$/i.exec(q.trim()); return m ? Translator.parse(m[1]) : null; }
    // straight to a site's own search: "yt lofi", "gh quickshell", "wiki pipewire"
    readonly property var sites: ({
        yt: ["YouTube", "smart_display", "https://www.youtube.com/results?search_query=%s"], gh: ["GitHub", "code", "https://github.com/search?q=%s"],
        wiki: ["Wikipedia", "menu_book", "https://en.wikipedia.org/w/index.php?search=%s"], maps: ["Google Maps", "map", "https://www.google.com/maps/search/%s"],
        img: ["Images", "image_search", "https://duckduckgo.com/?iax=images&ia=images&q=%s"], reddit: ["Reddit", "forum", "https://www.reddit.com/search/?q=%s"],
        so: ["Stack Overflow", "integration_instructions", "https://stackoverflow.com/search?q=%s"], amazon: ["Amazon", "shopping_cart", "https://www.amazon.in/s?k=%s"]
    })
    function gameRow(g) {
        return { kind: "game", title: g.name, subtitle: g.store, icon: g.icon ? "file://" + g.icon : "", glyph: "sports_esports", badge: "Game", run: () => Games.play(g) };
    }
    function layoutRow(l) {
        return { kind: "layout", title: Layouts.label(l), subtitle: l.windows + (l.windows === 1 ? " window" : " windows"), glyph: "dashboard", badge: "Layout", run: () => Layouts.open(l) };
    }

    // "time in tokyo", "time tokyo", "tokyo time" → "tokyo"
    function timeQuery(q) { const m = /^(?:what(?:'s| is) the )?time\s+(?:in\s+)?([a-z\u00c0-\u024f][a-z\u00c0-\u024f ]+)$/i.exec(q.trim()) ?? /^([a-z\u00c0-\u024f][a-z\u00c0-\u024f ]+?)\s+time$/i.exec(q.trim()); return m ? m[1].trim() : ""; }

    // after the launcher has faded away (things that capture the screen)
    property var laterFn: null
    function later(fn) { laterFn = fn; laterTimer.restart(); }
    Timer { id: laterTimer; interval: 450; onTriggered: { const f = root.laterFn; root.laterFn = null; if (f) f(); } }
    function exec(cmd, delay) {
        // Capture tools must start after the overlay is gone
        if (delay) Quickshell.execDetached(["sh", "-c", "sleep 0.45; exec \"$0\" \"$@\"", ...cmd]);
        else Quickshell.execDetached(cmd);
    }

    readonly property var results: {
        const q = Overview.query.trim();
        switch (Overview.mode) {
        case "clipboard": return clipboardResults(q);
        case "emoji": return Emoji.search(q).map(e => ({
            kind: "emoji", title: e.name, emoji: e.ch, badge: "", subtitle: "",
            run: () => Emoji.copy(e.ch) }));
        default: return q === "" ? [] : searchResults(q);
        }
    }

    function clipboardResults(q) {
        const ql = q.toLowerCase();
        const pins = Clipboard.pins
            .map((p, i) => ({ p, i, kind: p.kind === "image" ? "image" : Clipboard.kindOf({ text: p.text }) }))
            .filter(({ p, kind }) => Clipboard.inFilter(kind) && (!q || (p.text ?? "").toLowerCase().includes(ql)))
            .map(({ p, i, kind }) => ({
                kind: "clipPin", group: "Pinned", pinIndex: i, clipKind: kind,
                title: kind === "image" ? "Image" : kind === "secret" ? "•".repeat(Math.min(24, p.text.length)) : p.text.replace(/\s+/g, " ").slice(0, 200),
                subtitle: Clipboard.labels[kind] || "Pinned", thumb: p.kind === "image" ? "file://" + p.file : "",
                swatch: kind === "color" ? p.text.trim() : "",
                glyph: Clipboard.glyphs[kind] ?? "push_pin", badge: "",
                run: mode => kind === "link" && mode === "open" ? Quickshell.execDetached(["xdg-open", p.text.trim()]) : Clipboard.usePin(p, mode) }));
        const hist = Clipboard.entries
            .map(e => ({ e, kind: Clipboard.kindOf(e) }))
            .filter(({ e, kind }) => Clipboard.inFilter(kind) && (!q || (kind !== "secret" && e.text.toLowerCase().includes(ql))))
            .filter(({ e }) => e.isImage || !Clipboard.isPinnedText(e.text))
            .slice(0, 60)
            .map(({ e, kind }) => ({
                kind: "clipboard", group: "Recent", id: e.id, entry: e, clipKind: kind,
                title: e.isImage ? "Image" : kind === "secret" ? "•".repeat(Math.min(24, e.text.length)) : e.text.replace(/\s+/g, " ").slice(0, 200),
                subtitle: e.isImage ? e.text.replace(/^\[\[ binary data |\]\]$/g, "") : (Clipboard.labels[kind] ?? ""),
                thumb: e.isImage ? "file://" + e.thumb + "?v=" + Clipboard.thumbVersion : "",
                swatch: kind === "color" ? e.text.trim() : "",
                glyph: Clipboard.glyphs[kind] ?? "content_paste", badge: kind === "link" ? "⇧↵ open" : "",
                run: mode => kind === "link" && mode === "open" ? Quickshell.execDetached(["xdg-open", e.text.trim()]) : Clipboard.use(e.id, mode) }));
        return pins.concat(hist);
    }

    // ── right-click (or the Menu key) on a result: what else it can do ──
    readonly property var settingsFor: ({ "Bluetooth": "bluetooth", "Night light": "display", "Wi-Fi": "network", "Airplane mode": "network",
                                          "Mute sound": "sound", "Dark theme": "appearance", "Do not disturb": "notifications", "Caffeine": "power" })
    function actionsFor(r) {
        if (!r) return [];
        const a = [];
        const copy = t => () => Quickshell.execDetached(["wl-copy", "--", String(t)]);
        switch (r.kind) {
        case "app": {
            const e = r.entry;
            a.push({ label: "Open", icon: "open_in_new", run: () => r.run() });
            a.push({ label: "Open on a new workspace", icon: "add_box", run: () => { Hypr.workspace("empty"); r.run(); } });
            for (const act of [...(e?.actions ?? [])].slice(0, 5)) a.push({ label: act.name, icon: "chevron_right", run: () => Apps.launchAction(e, act) });
            if (e?.command?.length) a.push({ label: "Copy the command", icon: "terminal", run: copy(e.command.join(" ")) });
            break;
        }
        case "window": {
            const addr = r.address ?? "";
            a.push({ label: "Go to it", icon: "select_window", run: () => r.run() });
            if (addr) {
                a.push({ label: "Bring it here", icon: "move_down", run: () => Hypr.moveToWorkspace(addr, Hyprland.focusedWorkspace?.id ?? 1, true) });
                a.push({ label: "Close it", icon: "close", run: () => Hypr.closeWindow(addr) });
            }
            break;
        }
        case "clipboard":
            a.push({ label: "Paste", icon: "content_paste", run: () => r.run() });
            a.push({ label: "Copy", icon: "content_copy", run: () => Clipboard.use(r.id, "copy") });
            a.push({ label: "Copy as plain text", icon: "format_clear", run: () => Clipboard.use(r.id, "plain") });
            a.push({ label: "Pin", icon: "keep", run: () => Clipboard.pin(r.entry) });
            a.push({ label: "Delete", icon: "delete", run: () => Clipboard.remove(r.id) });
            break;
        case "project":
            a.push({ label: "Editor and terminal", icon: "folder_code", run: () => root.openProject(r.path) });
            for (const t of projectTools) a.push({ label: t.menu ?? "Open in " + t.label, icon: t.icon, run: () => Quickshell.execDetached(t.argv(r.path)) });
            a.push({ label: "Show the folder", icon: "folder_open", run: () => Quickshell.execDetached(["xdg-open", r.path]) });
            a.push({ label: "Copy the path", icon: "content_copy", run: copy(r.path) });
            break;
        case "port":
            a.push({ label: "Open in the browser", icon: "open_in_new", run: () => Quickshell.execDetached(["xdg-open", "http://localhost:" + r.port]) });
            a.push({ label: "Copy the address", icon: "content_copy", run: copy("http://localhost:" + r.port) });
            if (r.path && r.path !== "/") a.push({ label: "Terminal in its folder", icon: "terminal", run: () => Quickshell.execDetached(["kitty", "--directory", r.path]) });
            // ending it: "kill <port>", which asks twice
            break;
        case "container":
            a.push({ label: "Logs", icon: "subject", run: () => root.boxDo(r.box, "logs") });
            if (r.box.running) {
                a.push({ label: "Shell", icon: "terminal", run: () => root.boxDo(r.box, "shell") });
                a.push({ label: "Restart", icon: "restart_alt", run: () => root.boxDo(r.box, "restart") });
                a.push({ label: "Stop", icon: "stop", run: () => root.boxDo(r.box, "stop") });
            } else a.push({ label: "Start", icon: "play_arrow", run: () => root.boxDo(r.box, "start") });
            break;
        case "file":
            a.push({ label: "Open", icon: "open_in_new", run: () => r.run() });
            a.push({ label: "Show in its folder", icon: "folder_open", run: () => Quickshell.execDetached([Theme.lumenRoot + "/scripts/doctor.sh", "reveal", r.path]) });
            a.push({ label: "Copy the path", icon: "content_copy", run: copy(r.path) });
            break;
        case "process":
            // ending one stays on Enter, which asks twice (never destroy on one action)
            a.push({ label: "Copy the PID", icon: "content_copy", run: copy(r.pid) });
            break;
        case "calc":
        case "web":
            a.push({ label: r.badge || "Open", icon: "check", run: () => r.run() });
            a.push({ label: "Copy", icon: "content_copy", run: copy(r.title.replace(/^≈\s*/, "")) });
            break;
        default:
            if (r.shellCmd) {
                const all = Persist.data.savedCommands ?? [];
                a.push({ label: "Run it", icon: "play_arrow", run: () => r.run() });
                if (all.includes(r.shellCmd)) a.push({ label: "Forget this shortcut", icon: "bookmark_remove", run: () => Persist.data.savedCommands = all.filter(c => c !== r.shellCmd) });
                else a.push({ label: "Save as a shortcut", icon: "bookmark_add", run: () => Persist.data.savedCommands = all.concat([r.shellCmd]).slice(-50) });
                a.push({ label: "Open in a terminal", icon: "terminal", run: () => Quickshell.execDetached(["kitty", "--hold", "sh", "-c", r.shellCmd]) });
                break;
            }
            a.push({ label: r.on === true ? "Turn off" : r.on === false ? "Turn on" : r.kind === "action" && !r.badge ? "Do it" : (r.badge || "Open"),
                     icon: r.on === true ? "toggle_off" : r.on === false ? "toggle_on" : "play_arrow", run: () => r.run() });
            if (settingsFor[r.title]) a.push({ label: "Settings for it", icon: "settings", run: () => SettingsState.launch(settingsFor[r.title]) });
            a.push({ label: "Copy the name", icon: "content_copy", run: copy(r.title) });
        }
        return a;
    }

    function searchResults(q) {
        const out = [];

        if (q.startsWith(">")) {
            const cmd = q.slice(1).trim();
            if (cmd) out.push({ kind: "command", group: "Commands", title: cmd, subtitle: "Run command · right-click to save it as a shortcut", glyph: "terminal", badge: "Run",
                                shellCmd: cmd, run: () => Quickshell.execDetached(["sh", "-c", cmd]) });
            return out;
        }
        // Commands with an argument
        {
            let m;
            // "awake 2h", "caffeine 45m", "stay awake 1.5 hours", "awake off"
            if ((m = /^(?:caffeine|awake|stay awake|keep awake|no sleep)(?:\s+(?:for\s+)?(\d+(?:\.\d+)?)\s*(m|min|mins|minutes?|h|hr|hrs|hours?)?|\s+(off|stop))?$/i.exec(q))) {
                if (m[3]) out.push({ kind: "command", group: "Commands", title: "Caffeine off", glyph: "bedtime", badge: "Run", run: () => Caffeine.stop(false) });
                else {
                    const timed = !!m[1], n = timed ? Number(m[1]) : 0;       // (`m` is reused below: rows must not read it later)
                    const mins = Math.round(m[2] && /^h/i.test(m[2]) ? n * 60 : (m[2] ? n : n * 60));
                    if (!m[1] || (mins >= 1 && mins <= 1440))
                        out.push({ kind: "command", group: "Commands", title: "Stay awake " + Caffeine.nice(m[1] ? mins : 0), glyph: "coffee", badge: "Run", run: () => Caffeine.start(timed ? mins : 0) });
                }
            }
            if ((m = /^(?:vol|volume)\s+(\d{1,3})%?$/i.exec(q))) {
                const v = Math.min(100, +m[1]);
                out.push({ kind: "command", group: "Commands", title: "Set volume to " + v + "%", glyph: "volume_up", badge: "Set",
                           run: () => { if (Audio.sink?.audio) { Audio.sink.audio.muted = false; Audio.setVolume(v / 100); } } });
            }
            if ((m = /^(?:bright|brightness)\s+(\d{1,3})%?$/i.exec(q))) {
                const v = Math.max(1, Math.min(100, +m[1]));
                out.push({ kind: "command", group: "Commands", title: "Set brightness to " + v + "%", glyph: "brightness_6", badge: "Set", run: () => Brightness.set(v / 100) });
            }
            if ((m = /^(?:open\s+)?(?:projects?|proj)(?:\s+(.*))?$/i.exec(q))) {
                const want = (m[1] ?? "").trim(), hits = projectHits(want, 1, 6);
                out.push(...hits.map(d => projectRow(d, null)));
                if (!hits.length) out.push({ kind: "none", group: "Projects", title: "No project matches “" + want + "”", subtitle: "Projects are folders in ~/Projects", glyph: "folder_off", badge: "", run: () => {} });
            }
            // "claude lumen", "nvim lumen": that program, in that project
            if ((m = /^(work|workspace|copy|worktree|claude|codex|nvim|neovim|zed|term|terminal)\s+(?:in\s+)?(\S.*)$/i.exec(q))) {
                const want = m[2].trim(), word = m[1].toLowerCase();
                const tool = projectTools.find(t => t.id === word || t.also === word);
                out.push(...projectHits(want, 400, 5).map(d => projectRow(d, tool)));
            }
            const pq = portQuery(q);
            if (pq) {
                const rows = SearchMore.ports.filter(p => pq.end ? String(p.port) === pq.want : String(p.port).startsWith(pq.want) || p.name.toLowerCase().includes(pq.want)).slice(0, 8);
                const where = p => (p.dir && p.dir !== "/" && p.dir !== Quickshell.env("HOME") ? p.dir.split("/").pop() + " · " : "") + (p.open ? "Others on your network can reach it" : "This computer only");
                out.push(...rows.map(p => ({ kind: "port", group: "Ports", title: (pq.end ? "End " : "") + p.name + " on " + p.port, subtitle: where(p), glyph: "lan",
                    badge: pq.end ? "End" : "Open", destructive: pq.end, port: p.port, pid: p.pid, path: p.dir,
                    run: () => Quickshell.execDetached(pq.end ? ["kill", "-TERM", String(p.pid)] : ["xdg-open", "http://localhost:" + p.port]) })));
                if (!rows.length) out.push({ kind: "none", group: "Ports", title: pq.want ? "Nothing of yours is listening on " + pq.want : "Nothing of yours is listening", subtitle: "", glyph: "lan", badge: "", run: () => {} });
            }
            if ((m = boxQuery.exec(q))) {
                const want = (m[1] ?? "").trim().toLowerCase();
                const rows = SearchMore.containers.filter(c => (c.name + " " + c.image).toLowerCase().includes(want)).slice(0, 8);
                out.push(...rows.map(c => ({ kind: "container", group: "Containers", title: c.name, subtitle: c.image + " · " + c.status, glyph: "deployed_code",
                    badge: c.running ? "Logs" : "Start", box: c, run: () => root.boxDo(c, c.running ? "logs" : "start") })));
            }
            if ((m = /^ssh(?:\s+(\S*))?$/i.exec(q))) {
                const want = (m[1] ?? "").toLowerCase();
                out.push(...sshHosts.filter(h => h.toLowerCase().includes(want)).slice(0, 8).map(h => ({ kind: "command", group: "SSH", title: h, subtitle: "", glyph: "dns", badge: "Connect",
                    run: () => Quickshell.execDetached(["kitty", root.termRun, "ssh", "--", h]) })));
            }
            if ((m = /^(?:kill|quit|close|force quit)\s+(.+)$/i.exec(q))) {
                const want = m[1].trim(), force = /^force/i.test(q) || /^kill/i.test(q);
                const wins = Hyprland.toplevels.values.filter(t => Fuzzy.score(want, t.lastIpcObject?.class ?? "") >= 600 || Fuzzy.score(want, t.title ?? "") >= 700);
                for (const t of wins.slice(0, 4)) {
                    const cls = t.lastIpcObject?.class ?? "", addr = t.lastIpcObject?.address ?? ("0x" + t.address);
                    const e = Apps.entryFor(cls);
                    out.push({ kind: "command", group: "Commands", title: (force ? "Force quit " : "Close ") + (e?.name ?? cls), subtitle: t.title,
                               icon: e ? Apps.iconFor(e) : "", glyph: force ? "dangerous" : "close", badge: force ? "Kill" : "Close",
                               destructive: force, run: () => force ? Hypr.killWindow(addr) : Hypr.closeWindow(addr) });
                }
                if (/^kill\s/i.test(q) && /^[\w.+-]{2,}$/.test(want) && !portQuery(q))
                    out.push({ kind: "command", group: "Commands", title: "End every “" + want + "” process", subtitle: "pkill -x " + want + " · press Enter twice",
                               glyph: "dangerous", badge: "Kill", destructive: true, run: () => Quickshell.execDetached(["pkill", "-x", "-u", Quickshell.env("USER"), "--", want]) });
            }
            // a site's own search
            if ((m = /^([a-z]+)\s+(\S.*)$/i.exec(q)) && root.sites[m[1].toLowerCase()]) {
                const site = root.sites[m[1].toLowerCase()], what = m[2];
                out.push({ kind: "web", title: site[0] + ": " + what, subtitle: "", glyph: site[1], badge: "Web",
                           run: () => Quickshell.execDetached(["xdg-open", site[2].replace("%s", encodeURIComponent(what))]) });
            }
            const tr = root.translateQuery(q);
            if (tr) {
                const here = Translator.key === Translator.keyOf(tr), answer = here ? Translator.result : "";
                out.push({ kind: "calc", group: tr.title, title: answer || (here && Translator.error ? Translator.error : "Translating…"), subtitle: tr.text, glyph: "translate",
                           badge: answer ? "Copy" : "", run: () => { if (answer) Quickshell.execDetached(["wl-copy", "--", answer]); } });
            }
            if (/^games?$/i.test(q)) {
                out.push(...Games.list.slice(0, 12).map(g => root.gameRow(g)));
                if (!Games.list.length) out.push({ kind: "command", title: "No games installed", subtitle: "Steam, Heroic and Lutris games show up here", glyph: "sports_esports", badge: "", run: () => {} });
            }
            if (/^layouts?$/i.test(q) && Layouts.list.length) out.push(...Layouts.list.map(l => root.layoutRow(l)));
            const saveAs = /^(?:save|snapshot)\s+(?:workspace\s+|setup\s+)?(.+)$/i.exec(q);
            if ((m = saveAs))
                out.push({ kind: "command", group: "Window layouts", title: "Save what's open as “" + m[1].trim() + "”", subtitle: "Apps and their places",
                           glyph: "bookmark_add", badge: "Save", run: () => Layouts.save(saveAs[1]) });
            if ((m = /^(?:restore|load)\s*(.*)$/i.exec(q))) {
                const want = m[1].trim();
                const hits = Layouts.list.map(x => ({ x, s: want ? Fuzzy.score(want, Layouts.label(x)) : 1 })).filter(y => y.s > 0).sort((a, b) => b.s - a.s).slice(0, 6);
                for (const h of hits)
                    out.push({ kind: "command", group: "Window layouts", title: Layouts.label(h.x), subtitle: h.x.windows + " windows · " + h.x.apps.slice(0, 4).join(", "),
                               glyph: "bookmark", badge: "Open", run: () => Layouts.open(h.x) });
                if (!hits.length) out.push({ kind: "command", group: "Window layouts", title: want ? "No layout called “" + want + "”" : "No layouts yet",
                                              subtitle: "Save one: type “save <name>”", glyph: "bookmark_border", badge: "", run: () => {} });
            }
            // WhatsApp: "wa arya", "whatsapp unread" — chat names only, never message text
            if (WhatsApp.enabled && (m = /^(?:whatsapp|wa)(?:\s+(.*))?$/i.exec(q))) out.push(...root.chatResults((m[1] ?? "").trim()));
            // Lumen Link: "unlink" (unpair the phone), "link" (Settings → Phone)
            if (/^(?:unlink|unpair|disconnect phone|unlink phone)$/i.test(q))
                for (const d of Link.paired)
                    out.push({ kind: "command", group: "Lumen Link", title: "Unlink " + d.name, subtitle: "Unpairs it — link again any time from the island or Settings",
                               glyph: "link_off", badge: "Unlink", destructive: true, run: () => Link.unlink(d.id) });
            // Notes: "n dbms", "note lab", "notes" — titles and previews; Enter on the first line makes one
            if ((m = /^(?:n|note|notes)(?:\s+(.*))?$/i.exec(q))) {
                const want = (m[1] ?? "").trim();
                if (want) out.push({ kind: "command", group: "Notes", title: "New note “" + want + "”", subtitle: "Opens it in Notes, ready to write",
                                     glyph: "note_add", badge: "Create", run: () => Notes.launch("+new:" + want) });
                const hits = Notes.all.map(n => ({ n, s: want ? Math.max(Fuzzy.score(want, n.title), n.preview.toLowerCase().includes(want.toLowerCase()) ? 500 : 0) : 1 }))
                    .filter(y => y.s > 0).sort((a, b) => b.s - a.s || b.n.mtime - a.n.mtime).slice(0, 7);
                for (const h of hits)
                    out.push({ kind: "command", group: "Notes", title: h.n.title, subtitle: h.n.preview || "Empty note", glyph: Notes.isPinned(h.n.file) ? "keep" : "description",
                               badge: "Open", run: () => Notes.launch(h.n.file) });
                if (!want) out.push({ kind: "command", group: "Notes", title: "All notes", subtitle: "Super+O", glyph: "edit_note", badge: "Open", run: () => Notes.launch("") });
            }
            // AmazeCC: "class", "today", "timetable", "attendance", "exams"
            if (Amazecc.cfg.enabled && Amazecc.ready) {
                if (/^(?:class(?:es)?|today|timetable|tt)$/i.test(q)) {
                    for (const c of Amazecc.today)
                        out.push({ kind: "command", group: "Today's classes", title: c.title, glyph: c.kind === "lab" ? "science" : "school", badge: Amazecc.isCurrent(c) ? "Now" : "",
                                   subtitle: Amazecc.clockLabel(c.start) + "–" + Amazecc.clockLabel(c.end) + (c.venue ? " · " + c.venue : "") + (c.end <= Amazecc.nowMin ? " · done" : ""),
                                   run: () => { Planner.open = true; } });
                    if (!Amazecc.today.length) out.push({ kind: "command", group: "Today's classes", title: "No classes today", glyph: "event_available", badge: "",
                                                          subtitle: Amazecc.nextDay ? "Next: " + Amazecc.nextDay.first.title + " · " + Qt.formatDate(Amazecc.nextDay.date, "dddd") : "", run: () => { Planner.open = true; } });
                }
                if (/^(?:att|attendance)$/i.test(q))
                    for (const c of Amazecc.courses.filter(c => c.pct !== null).sort((a, b) => a.pct - b.pct))
                        out.push({ kind: "command", group: "Attendance", title: Amazecc.courseName(c) + " · " + c.pct + "%", glyph: Amazecc.attendanceTone(c) === "error" ? "error" : Amazecc.attendanceTone(c) === "warning" ? "warning" : "check_circle",
                                   subtitle: c.attended + " of " + c.total + " · " + (c.pct < Amazecc.cfg.threshold ? "attend the next " + Amazecc.needed(c) : "can miss " + Amazecc.skippable(c)) + Amazecc.trendText(c),
                                   badge: "", run: () => { Planner.open = true; } });
                if ((m = /^(?:skip|bunk|miss)(?:\s+(.*))?$/i.exec(q))) {
                    const day = Amazecc.parseDay(m[1] ?? "today");
                    const impact = day ? Amazecc.skipImpact(day) : [];
                    const label = day ? Qt.formatDate(day, "dddd d MMM") : "";
                    for (const x of impact)
                        out.push({ kind: "command", group: "If you skip " + label, title: Amazecc.courseName(x.course) + " · " + x.before + "% → " + x.after.toFixed(1) + "%",
                                   glyph: x.below ? "error" : x.after < Amazecc.cfg.threshold + 5 ? "warning" : "check_circle", badge: x.below ? "Don't" : "",
                                   subtitle: (x.n === 1 ? "1 class" : x.n + " classes") + " · " + (x.below ? (x.wasBelow ? "already under " : "drops under ") + Amazecc.cfg.threshold + "%"
                                             : "stays above " + Amazecc.cfg.threshold + "% · could still miss " + Math.max(0, Amazecc.skippable(x.course) - x.n) + " more"),
                                   run: () => { Planner.open = true; } });
                    if (day && !impact.length) out.push({ kind: "command", group: "If you skip " + label, title: "No classes that day", glyph: "event_available", badge: "", run: () => {} });
                    if (!day) out.push({ kind: "command", group: "Skip", title: "Which day? “skip fri”, “skip tomorrow”", glyph: "help", badge: "", run: () => {} });
                }
                if (/^(?:marks?|grades?|fat ?targets?|targets?)$/i.test(q))
                    for (const m of Amazecc.marks) {
                        const t = Amazecc.targets(m);
                        if (!t) continue;
                        out.push({ kind: "command", group: "FAT targets · pass: 40 in the FAT + 50 total · above E: relative to class", title: m.title + " · " + Amazecc.fmt(t.earned) + " / " + t.weighed,
                                   glyph: "grading", badge: "",
                                   subtitle: Amazecc.targetLine(m) + "  ·  " + Math.round(t.rate * 100) + "% so far",
                                   run: () => { Ai.show(); Ai.send("What do I need in the " + m.title + " FAT for each grade?"); } });
                    }
                if (/^(?:revise|revision|study)$/i.test(q))
                    for (const e of Amazecc.exams.filter(e => e.when > Date.now()).slice(0, 8))
                        out.push({ kind: "command", group: "Make a revision note", title: e.kind + " · " + e.title, glyph: "checklist", badge: "Create",
                                   subtitle: Planner.whenLabel(e.when, !e.timed) + " · modules, past papers, weak spots — in Notes, on your phone too",
                                   run: () => Amazecc.revisionNote(e) });
                if (/^(?:exams?|cat)$/i.test(q) || /^fat$/i.test(q))
                    for (const e of Amazecc.exams.filter(e => e.when > Date.now() - 3 * 3600000).slice(0, 8))
                        out.push({ kind: "command", group: "Exams", title: e.kind + " · " + e.title, glyph: "edit_note", badge: "",
                                   subtitle: Planner.whenLabel(e.when, !e.timed) + [e.venue, e.seat].filter(x => x).map(x => " · " + x).join(""), run: () => { Planner.open = true; } });
            }
            const word = /^(?:define|meaning of|what does)\s+([a-z' -]{2,40}?)(?:\s+mean)?$/i.exec(q);
            if ((m = word))
                out.push({ kind: "command", group: "Halo", title: "Define “" + m[1].trim() + "”", subtitle: Ai.configured ? "Meaning, part of speech and an example — in Halo" : "Set up Halo first (Settings → Halo)",
                           glyph: "dictionary", badge: "Ask", run: () => { Ai.show(); Ai.send("ai: Define the word \"" + word[1].trim() + "\": part of speech, a one-line meaning, one example sentence. Short."); } });
            const asked = /^(?:ask|ai)\s+(.+)$/i.exec(q);
            if ((m = asked))
                out.push({ kind: "command", group: "Halo", title: "Ask Halo: " + m[1], subtitle: Ai.configured ? "Answers in the AI panel" : "Set up AI first (Settings → Halo → Models)",
                           glyph: "auto_awesome", badge: "Ask", run: () => { Ai.show(); Ai.send(asked[1]); } });
            // processes: "kill firefox", "top" — the busiest first; ending one asks twice
            {
                const pm = /^(?:kill|end|top)\s*(.*)$/i.exec(q);
                if (pm) {
                    const want = pm[1].trim().toLowerCase();
                    const mb = b => b >= 1073741824 ? (b / 1073741824).toFixed(1) + " GB" : Math.round(b / 1048576) + " MB";
                    out.push(...SearchMore.procs.filter(p => !want || p.name.toLowerCase().includes(want)).slice(0, 8).map(p => ({
                        kind: "process", group: "Processes", title: p.name, subtitle: "PID " + p.pid + " · CPU " + p.cpu.toFixed(0) + "% · " + mb(p.mem),
                        glyph: "memory", badge: "End", destructive: true, pid: p.pid,
                        run: () => Quickshell.execDetached(["kill", "-TERM", p.pid]) })));
                }
            }
            const tq = root.timeQuery(q);
            if (tq && SearchMore.timesQuery === tq)
                out.push(...SearchMore.times.map(t => {
                    const d = new Date(t.time), h = t.hours, days = Math.round((new Date(d).setHours(0, 0, 0, 0) - new Date().setHours(0, 0, 0, 0)) / 86400000);
                    const gap = Math.floor(Math.abs(h)) + (Math.abs(h) % 1 ? ":" + String(Math.round(Math.abs(h) % 1 * 60)).padStart(2, "0") : "") + " h " + (h > 0 ? "ahead" : "behind");
                    const time = Qt.formatTime(d, Theme.timeFormatFull);
                    return { kind: "calc", group: "Time", title: time, subtitle: t.place + (h === 0 ? " · same time as here" : " · " + (days ? (days > 0 ? "tomorrow, " : "yesterday, ") : "") + gap),
                             glyph: "schedule", badge: "Copy", run: () => Quickshell.execDetached(["wl-copy", time]) };
                }));
            if (out.length) return out;
        }
        // Timers: "timer 5m", "25 min timer", "t 90s", "stopwatch"
        {
            let m = /^(?:timer|t)\s+(.+)$/i.exec(q) ?? /^(.+?)\s+timer$/i.exec(q);
            const ms = m ? Countdown.parse(m[1]) : 0;
            if (ms > 0) out.push({ kind: "timer", group: "Timer", title: "Start a " + Countdown.fmt(ms) + " timer", subtitle: "Shown in the island · click it to pause",
                                  glyph: "timer", badge: "Start", run: () => Countdown.startTimer(ms, "") });
            if (/^stop ?watch$/i.test(q)) out.push({ kind: "timer", group: "Timer", title: "Start a stopwatch", subtitle: "Shown in the island · right-click it to stop",
                                  glyph: "avg_pace", badge: "Start", run: () => Countdown.startStopwatch() });
            if (out.length) return out;
        }
        // Plain names can list chats too, lower down (Settings → WhatsApp → search)
        const chatHits = WhatsApp.enabled && WhatsApp.cfg.searchNames && q.length >= 2 ? root.chatResults(q).filter(r => r.kind === "chat") : [];
        const webOnly = q.startsWith("?");
        const text = webOnly ? q.slice(1).trim() : q;

        if (!webOnly) {
            if (Calc.result !== "")
                out.push({ kind: "calc", group: Calc.money ? "Money" : "Calculator", title: Calc.result,
                           subtitle: [Calc.words(Calc.result), Calc.expression.replace(/\s+to INR$/, "")].filter(x => x).join(" · "),
                           glyph: Calc.money ? "currency_rupee" : "calculate", badge: "Copy",
                           run: () => Quickshell.execDetached(["wl-copy", Calc.result.replace(/^≈\s*/, "")]) });

            // Apps, windows, actions and settings are one list, best match first.
            // No headings: the badge on each row says what it is. What you've
            // chosen for these letters before moves up (Picks).
            const found = [];
            const names = Games.list.map(g => g.name.toLowerCase());
            found.push(...Games.list.map(g => ({ match: Fuzzy.score(text, g.name), row: root.gameRow(g) })).filter(x => x.match >= 600));
            found.push(...Layouts.list.map(l => ({ match: Fuzzy.score(text, Layouts.label(l)), row: root.layoutRow(l) })).filter(x => x.match >= 700));
            // (a game's own shortcut would be the same thing twice)
            found.push(...Apps.search(text).filter(r => !names.includes(r.entry.name.toLowerCase())).slice(0, 12).map(r => ({ match: r.score, row: { kind: "app", title: r.entry.name,
                           subtitle: [r.entry.genericName, r.entry.comment].find(x => x && x !== r.entry.name) ?? "",
                           icon: Apps.iconFor(r.entry), badge: "App", entry: r.entry,
                           run: () => Apps.launch(r.entry) } })));
            found.push(...Apps.searchActions(text).map(r => ({ match: r.score, row: { kind: "action", title: r.action.name, subtitle: r.entry.name,
                           icon: Apps.iconFor(r.entry), badge: "App", run: () => Apps.launchAction(r.entry, r.action) } })));

            const wins = Hyprland.toplevels.values
                .map(t => ({ t, s: Math.max(Fuzzy.score(text, t.title), Fuzzy.score(text, t.lastIpcObject?.class ?? "")) }))
                .filter(x => x.s >= 600)
                .sort((a, b) => b.s - a.s)
                .slice(0, 3);
            found.push(...wins.map(w => {
                const cls = w.t.lastIpcObject?.class ?? "";
                const entry = Apps.entryFor(cls);
                return { match: w.s, row: { kind: "window", title: w.t.title || cls, address: w.t.lastIpcObject?.address ?? ("0x" + w.t.address),
                         subtitle: `${entry?.name ?? cls} · workspace ${w.t.workspace?.id ?? "?"}`,
                         icon: entry ? Apps.iconFor(entry) : "", glyph: "select_window", badge: "Window",
                         run: () => Hypr.focusWindow(w.t.lastIpcObject?.address ?? ("0x" + w.t.address)) } };
            }));

            const acts = actions.concat(settingsActions)
                .filter(a => !a.when || a.when())
                // (a hidden keyword counts less than a name you can see, and the
                // word "settings" isn't what makes a settings page a match)
                .map(a => {
                    const name = a.setting ? Math.max(Fuzzy.score(text, a.label), Fuzzy.score(text, a.title.replace(/ settings\b/, "")) - 40) : Fuzzy.score(text, a.title), key = Fuzzy.score(text, a.keys);
                    // (a page about a thing comes after the thing itself)
                    return { a, s: (a.setting ? 0.92 : 1) * Math.max(name >= 600 ? name : 0, key >= 600 ? key * (a.setting ? 0.65 : 0.8) : 0) + (a.common && name >= 600 ? 60 : 0) + (name === 1000 ? 100 : 0) };
                })
                .filter(x => x.s > 0)
                .sort((a, b) => b.s - a.s)
                .slice(0, 5);
            found.push(...acts.map(x => {
                const st = x.a.state ? x.a.state() : null;
                return { match: x.s, row: { kind: "action", title: x.a.title,
                         subtitle: x.a.destructive ? "Press Enter twice to confirm" : st === null ? "" : st ? "On — Enter turns it off" : "Off — Enter turns it on",
                         glyph: x.a.glyph, badge: x.a.setting ? "Settings" : st === null ? "" : st ? "On" : "Off", destructive: x.a.destructive ?? false,
                         on: st,
                         run: () => x.a.fn ? (x.a.delay ? root.later(x.a.fn) : x.a.fn()) : root.exec(x.a.cmd, x.a.delay) } };
            }));

            const best = Math.max(0, ...found.map(x => x.match));
            let pages = 0;       // settings pages: two are enough
            out.push(...found.map(x => ({ row: x.row, match: x.match, up: Picks.boost(x.row, text) }))
                .filter(x => x.match >= best * 0.7 || x.up > 60)
                .sort((a, b) => b.match + b.up - a.match - a.up)
                .filter(x => x.row.badge !== "Settings" || ++pages <= 2)
                .slice(0, 7).map(x => x.row));
        }

        // Just "=" (the calculator key): say what it can do instead of a web search
        if (/^=\s*$/.test(text))
            return [{ kind: "calc", group: "Calculator", title: "Type a calculation", glyph: "calculate", badge: "",
                      subtitle: "Maths, units (5 ft to cm), percentages, and money in ₹ ($100, 2 lakh / 12)", run: () => {} }];
        // your Academics folder, names and contents: "s <words>" ("s deadlock")
        {
            const sm = /^s\s+(.+)$/i.exec(q);
            if (sm) {
                const rows = Study.findQuery === sm[1].trim() ? Study.found : [];
                out.push(...rows.slice(0, 12).map(f => ({ kind: "file", group: "Academics", title: f.name.replace(/\.ocr\.txt$/, " (photo)"),
                    subtitle: (f.course || "Academics").replace(/^[A-Z0-9]+ - /, "") + (f.page ? " · page " + f.page : "") + (f.snippet ? " · …" + f.snippet.slice(0, 80) + "…" : ""),
                    glyph: /\.pdf$/i.test(f.name) ? "picture_as_pdf" : "description", badge: "Open", path: f.path, run: () => Study.openAt(f.path, f.page ?? 0) })));
                if (!rows.length) out.push({ kind: "command", group: "Academics", title: "Searching your notes…", glyph: "manage_search", badge: "",
                                             subtitle: "Names and contents containing “" + sm[1].trim() + "”", run: () => {} });
                out.push({ kind: "action", group: "Academics", title: "Open in Find notes", glyph: "manage_search", badge: "", subtitle: "", run: () => Amazecc.launch("find:" + sm[1].trim()) });
                return out;
            }
        }
        // past papers for a course: "pyq dbms", "papers os"; revise: "revise moc"
        {
            const pm = /^(pyqs?|papers?|past papers?)\s+(.+)$/i.exec(q), rm = /^(revise|study)\s+(.+?)(?:\s+(\d+)\s*(?:m|min|mins|minutes)?)?$/i.exec(q);
            const c = pm ? Study.match(pm[2]) : rm ? Study.match(rm[2]) : null;
            if (c && pm) {
                out.push(...Study.papersFor(c.code).filter(p => p.exists).slice(0, 12).map(p => ({ kind: "file", group: "Past papers · " + c.title, title: p.exam + (p.year ? " " + p.year : "") + (p.slot ? " · slot " + p.slot : ""),
                    subtitle: (p.done ? "done · " : "") + p.source, glyph: p.done ? "check_circle" : "quiz", badge: "Open", path: p.path, run: () => Quickshell.execDetached(["xdg-open", p.path]) })));
                out.push({ kind: "action", group: "Past papers · " + c.title, title: "All past papers for " + c.title, glyph: "quiz", badge: "", subtitle: "", run: () => Amazecc.launch("papers:" + c.code) });
                return out;
            }
            if (c && rm) {
                const mins = parseInt(rm[3] ?? "45");
                out.push({ kind: "action", group: "Study", title: "Revise " + c.title + " for " + mins + " min", glyph: "timer", badge: "Start",
                           subtitle: "Study focus, a timer and the course folder; logged in Study", run: () => Study.startSession(c.code, mins) });
            }
        }
        // files anywhere in your home folder: "f <name>"
        {
            const fm = /^f\s+(.+)$/i.exec(q);
            if (fm) {
                const home = Quickshell.env("HOME") ?? "";
                const rows = SearchMore.findQuery === fm[1].trim() ? SearchMore.found : [];
                out.push(...rows.map(f => ({ kind: "file", group: "Files", title: f.name, subtitle: f.path.replace(home, "~").replace(/\/[^/]*$/, "") || "~",
                                             glyph: f.dir ? "folder" : "description", badge: "Open", path: f.path, run: () => Quickshell.execDetached(["xdg-open", f.path]) })));
                if (!rows.length) out.push({ kind: "command", group: "Files", title: "Searching your files…", glyph: "search", badge: "", subtitle: "Names containing “" + fm[1].trim() + "”", run: () => {} });
                return out;
            }
        }
        // tmux sessions: "tmux"
        if (/^tmux\b/i.test(q) && SearchMore.hasTmux) {
            out.push(...SearchMore.tmux.map(t => ({ kind: "command", group: "tmux", title: t.name, subtitle: t.windows + (t.windows === 1 ? " window" : " windows") + (t.attached ? " · attached" : ""),
                                                    glyph: "terminal", badge: "Attach", run: () => Quickshell.execDetached(["kitty", "tmux", "attach", "-t", t.name]) })));
            out.push({ kind: "command", group: "tmux", title: "New tmux session", glyph: "add", badge: "Run", run: () => Quickshell.execDetached(["kitty", "tmux", "new-session"]) });
        }
        // recently closed apps: "reopen", "closed", "undo close"
        if (/^(reopen|re-open|closed|undo close|recently closed)/i.test(text.trim()))
            out.unshift(...ClosedWindows.closed.map((c, i) => ({ kind: "action", group: "Recently closed", title: "Reopen " + c.name,
                subtitle: (c.ws ? "On workspace " + c.ws + " · " : "") + Qt.formatTime(new Date(c.at), Theme.clock12h ? "h:mm AP" : "HH:mm"),
                icon: Apps.iconFor(Apps.entryFor(c.cls)), badge: "Open", run: () => ClosedWindows.reopen(i) })));
        // your saved shortcuts ("> command", right-click → Save as a shortcut)
        {
            const lw = text.toLowerCase(), all = Persist.data.savedCommands ?? [];
            const hits = /^(shortcuts?|saved|commands?)$/.test(lw) ? all : lw.length >= 2 ? all.filter(c => c.toLowerCase().includes(lw)) : [];
            out.push(...hits.slice(0, 6).map(c => ({ kind: "command", group: "Shortcuts", title: c, subtitle: "Your shortcut", glyph: "bolt", badge: "Run",
                                                     shellCmd: c, saved: true, run: () => Quickshell.execDetached(["sh", "-c", c]) })));
        }
        // a project by its name alone
        if (text.length >= 3 && !out.some(r => r.kind === "project"))
            out.push(...projectHits(text, 600, 2).map(d => projectRow(d, null)));
        // what you asked Halo to remember, and files you opened lately
        if (text.length >= 3) {
            const lw = text.toLowerCase();
            const mem = (Persist.data.haloMemory ?? []).filter(m => (m.text ?? "").toLowerCase().includes(lw)).slice(0, 3);
            out.push(...mem.map(m => ({ kind: "memory", group: "Halo remembers", title: m.text, glyph: "psychology", badge: "Copy",
                                        run: () => Quickshell.execDetached(["wl-copy", "--", m.text]) })));
            const home = Quickshell.env("HOME") ?? "";
            const files = SearchMore.recent.filter(f => f.name.toLowerCase().includes(lw)).slice(0, 4);
            out.push(...files.map(f => ({ kind: "file", group: "Recent files", title: f.name, subtitle: f.path.replace(home, "~").replace(/\/[^/]*$/, ""),
                                          glyph: "description", badge: "Open", path: f.path, run: () => Quickshell.execDetached(["xdg-open", f.path]) })));
        }
        out.push(...chatHits);
        if (text !== "")
            out.push({ kind: "web", title: `Search the web for “${text}”`, subtitle: "", glyph: "travel_explore", badge: "Web",
                       run: () => Quickshell.execDetached(["xdg-open", webSearchUrl.replace("%s", encodeURIComponent(text))]) });
        return out;
    }

    // WhatsApp chats for Search: conversations seen this session and your
    // contact book. Titles and counts only — message text never appears here.
    function chatResults(want) {
        const out = [];
        const w = want.toLowerCase();
        if (w === "unread") {
            for (const c of Inbox.unreadConversations)
                out.push({ kind: "chat", group: "WhatsApp", title: c.title, subtitle: c.unread + " unread" + (c.isGroup ? " · group" : ""),
                           glyph: "forum", badge: "Open", run: () => Inbox.open(c.key) });
            if (!out.length) out.push({ kind: "chat", group: "WhatsApp", title: "Nothing unread", subtitle: "Since Lumen started", glyph: "mark_chat_read", badge: "", run: () => {} });
            return out;
        }
        const seen = Inbox.conversations.map(c => ({ c, s: w ? Fuzzy.score(want, c.title) : 1 })).filter(x => x.s > 0).sort((a, b) => b.s - a.s).slice(0, 6);
        for (const x of seen)
            out.push({ kind: "chat", group: "WhatsApp", title: x.c.title,
                       subtitle: (x.c.unread ? x.c.unread + " unread · " : "") + (x.c.isGroup ? "Group" : "Chat") + " · " + Notifications.relativeTime(x.c.lastTime, Date.now()),
                       glyph: "forum", badge: "Open", run: () => Inbox.open(x.c.key) });
        const titles = new Set(seen.map(x => x.c.title.toLowerCase()));
        for (const k of (WhatsApp.cfg.contacts ?? []).filter(k => !titles.has(k.name.toLowerCase()) && (!w || Fuzzy.score(want, k.name) > 0)).slice(0, 4))
            out.push({ kind: "chat", group: "WhatsApp", title: k.name, subtitle: "Contact book · open the chat", glyph: "person", badge: "Open",
                       run: () => WhatsApp.openChat(k.name, "") });
        if (!want) out.push({ kind: "command", group: "WhatsApp", title: "Send clipboard to WhatsApp", subtitle: "Pick a chat — it opens with the text typed in",
                              glyph: "content_paste_go", badge: "Send", run: () => Inbox.shareClipboard() });
        out.push({ kind: "command", group: "WhatsApp", title: want && !out.length ? "Message “" + want + "”…" : "Messages", subtitle: "Reply or find a chat (Super+Shift+W)",
                   glyph: "edit_square", badge: "Open", run: () => { const c = want ? Inbox.find(want) : null; Inbox.showPanel(c?.key ?? ""); } });
        return out;
    }
}

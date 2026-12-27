pragma Singleton
// Game mode: what costs frames goes away (animations, blur, shadows, gaps, rounding), the
// computer runs at full power, notifications hold, and with a mouse plugged in the touchpad
// rests and the pointer moves exactly as far as your hand. Each is a choice in Settings → Apps →
// Games. Turning it off puts back what you had.
//
// It comes on by itself when a game's window opens and goes when the game ends:
//   · Steam (Proton), gamescope and Minecraft are known by their window
//   · a fullscreen Windows program, or a fullscreen window that Steam, Heroic or Lutris started
//   · a game started from Lumen's search (services/Games.qml)
// Turned off by hand, it stays off until the next game.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.UPower
import qs.theme

Singleton {
    id: root
    property bool on: false
    property bool byItself: false
    readonly property bool acts: Quickshell.env("LUMEN_SETTINGS_APP") !== "1"      // the Settings app only looks
    readonly property var prefs: Persist.data

    // ── on and off ──
    function toggle() { set(!on, false); }
    function set(v, auto) {
        if (v === on) return;
        if (v) keep();
        on = v;
        byItself = v && auto;
        if (v) apply(); else { declined = running && !auto; restore(true); }
        const does = [prefs.gameEffects ? "effects off" : "", prefs.gamePower ? "full power" : "", prefs.gameQuiet ? "notifications held" : ""].filter(x => x).join(" · ");
        Island.system("sports_esports", v ? "Game mode on" : "Game mode off", v ? does.charAt(0).toUpperCase() + does.slice(1) : "Everything as before");
    }
    // what you had, on disk: a shell that restarts in the middle of a game still puts it back
    function keep() { prefs.gameBefore = { dnd: Notifications.dnd, profile: PowerProfiles.profile }; }
    function apply() {
        if (prefs.gameQuiet) Notifications.setDnd(true, true);
        if (prefs.gamePower && Persist.automates) Power.performance();
        aim();
        effects();
    }
    function effects() {
        if (!on || !prefs.gameEffects) return;
        Hypr.set("{ animations = { enabled = false }, decoration = { blur = { enabled = false }, shadow = { enabled = false }, rounding = 0 }, " +
                 "general = { gaps_in = 0, gaps_out = 0, border_size = 1 } }");
        if (Theme.tokens.prefs?.motion_blur === "on") Hypr.set("{ decoration = { motion_blur = { enabled = false } } }");
    }
    function restore(done) {
        const b = prefs.gameBefore ?? {};
        if (b.dnd !== undefined) {
            Notifications.setDnd(b.dnd, true);
            if (Persist.automates && PowerProfiles.profile === PowerProfile.Performance) PowerProfiles.profile = b.profile;
        }
        if (done) prefs.gameBefore = ({});
        Quickshell.execDetached(["hyprctl", "reload"]);
    }
    // a choice changed in the middle of a game
    readonly property string choices: [prefs.gameEffects, prefs.gamePower, prefs.gameQuiet, prefs.gameMouse].join()
    onChoicesChanged: if (on && acts) { restore(false); again.restart(); }
    Timer { id: again; interval: 400; onTriggered: if (root.on) root.apply() }
    // changing the theme makes Hyprland read its files again, which brings the effects back
    Connections {
        target: Hyprland
        enabled: root.on
        function onRawEvent(event) { if (event.name === "configreloaded") again.restart(); }
    }
    Timer {
        interval: 2500; running: root.acts
        onTriggered: {
            if (root.on || root.prefs.gameBefore?.dnd === undefined) return;
            if (Reload.again) { root.on = true; root.byItself = root.running; root.apply(); }
            else root.restore(true);                    // the computer went down in the middle of a game
        }
    }

    // ── is there a game? ──
    property var found: []              // windows recognised once: { address, name }
    property bool declined: false       // you turned it off during this game
    readonly property var tops: acts ? Hyprland.toplevels.values : []
    function clsOf(t) { return t?.wayland?.appId || t?.lastIpcObject?.class || ""; }
    function isGame(cls) { return /^(steam_app_\d+|gamescope|minecraft.*|com\.mojang.*)$/i.test(cls); }
    readonly property var games: tops.filter(t => isGame(clsOf(t)) || found.includes(t.address))
    readonly property bool running: games.length > 0 || Games.going

    readonly property var fullscreen: Context.fullscreen ? Context.top : null
    onFullscreenChanged: {
        const t = fullscreen, cls = clsOf(t);
        if (!acts || !t || games.includes(t) || /^(mpv|vlc|firefox|librewolf|brave.*|chrom.*|kitty|steam|heroic|lutris)$/i.test(cls)) return;
        if (/\.exe$/i.test(cls)) { found = found.concat(t.address); return; }
        const pid = t.lastIpcObject?.pid ?? 0;
        if (!pid || origin.running) return;
        origin.address = t.address;
        origin.command = ["grep", "-qzE", "^(SteamAppId|SteamGameId|HEROIC_APP_NAME|LUTRIS_GAME_UUID)=.", "/proc/" + pid + "/environ"];
        origin.running = true;
    }
    Process { id: origin; property string address: ""; onExited: code => { if (code === 0) root.found = root.found.concat(address); } }

    // ── a mouse, plugged in or paired (the kernel's own list; a laptop's touchpad isn't on USB or Bluetooth) ──
    property bool mouse: false
    property bool padRests: false
    readonly property bool aims: on && prefs.gameMouse && mouse
    onAimsChanged: {
        if (aims) aim();
        else if (padRests) {
            padRests = false;
            HwKeys.setTouchpad(true, true);
            if (on) Quickshell.execDetached(["hyprctl", "reload"]);     // unplugged in the middle: your own pointer again
        }
    }
    function aim() {
        if (!aims) return;
        if (HwKeys.touchpadOn) { padRests = true; HwKeys.setTouchpad(false, true); }
        else if (padRests) HwKeys.setTouchpad(false, true);             // Hyprland read its files again
        Hypr.set("{ input = { accel_profile = \"flat\" } }");
    }
    function hasMouse(text) {
        return text.split("\n\n").some(d => /^I: Bus=000[35] /m.test(d) && /^H: Handlers=.*\bmouse\d/m.test(d) && !/^N: Name=".*(touchpad|trackpad|keyboard|lumen|virtual)/im.test(d));
    }
    FileView { id: inputs; path: "/proc/bus/input/devices"; preload: root.acts; onLoaded: root.mouse = root.hasMouse(text()) }
    Timer { running: root.on && root.acts; interval: 4000; repeat: true; triggeredOnStart: true; onTriggered: inputs.reload() }

    // ── making room: big games want all the memory there is ──
    function makeRoom() {
        if (!prefs.gameRoom || !Persist.automates) return;
        Voice.warm = false;
        roomy.running = true;
    }
    // the biggest one with a window, which can be asked to close like you would: it still asks about unsaved work
    function windowsOf(pids) { return tops.filter(t => pids.includes(t.lastIpcObject?.pid) && !games.includes(t)); }
    function offerRoom(r) {
        const a = r.apps.find(a => a.mb > 700 && windowsOf(a.pids).length > 0);
        if (!a) return;
        const name = a.app.charAt(0).toUpperCase() + a.app.slice(1);
        Halo.say({ key: "room", icon: "memory", title: (r.free / 1024).toFixed(1) + " GB of memory free", text: name + " holds " + (a.mb / 1024).toFixed(1) + " GB. The game runs better with it closed.",
                   level: "asked", duration: 12000,
                   actions: [{ label: "Close " + name, icon: "close", run: () => { for (const t of windowsOf(a.pids)) t.wayland?.close(); } }] });
    }
    Process {
        id: roomy
        command: [Games.helper, "room"]
        stdout: StdioCollector {
            onStreamFinished: {
                let r; try { r = JSON.parse(text); } catch (e) { return; }
                if (Battery.available && !Battery.pluggedIn) Island.notice("power", "Playing on battery", "Games run slower until you plug in", "warning");
                if (r.free < 4000) root.offerRoom(r);
            }
        }
    }

    // ── a session: which game, and for how long ──
    property string name: ""
    property real since: 0
    property real clock: Date.now()
    readonly property int minutes: since > 0 ? Math.max(0, Math.floor((clock - since) / 60000)) : 0
    Timer { running: root.since > 0; interval: 20000; repeat: true; triggeredOnStart: true; onTriggered: root.clock = Date.now() }
    function spell(m) { return m < 60 ? m + " min" : Math.floor(m / 60) + " h" + (m % 60 ? " " + (m % 60) + " min" : ""); }
    function naming() {
        if (Games.playing) return Games.playing.name;
        const t = games[0], id = /^steam_app_(\d+)$/.exec(clsOf(t))?.[1];
        return Games.list.find(g => g.store === "Steam" && g.id === id)?.name ?? t?.title ?? "";
    }
    onRunningChanged: {
        if (!acts) return;
        if (!running) { over.restart(); return; }
        over.stop();
        if (since > 0) return;                          // a launcher handing over to its game
        since = Date.now(); name = naming();
        if (!on && !declined && prefs.gameAuto) set(true, true);
        makeRoom();
    }
    Timer { running: root.running && root.since > 0 && root.minutes < 3; interval: 15000; repeat: true; onTriggered: root.name = root.naming() || root.name }   // titles settle late
    Timer {
        id: over
        interval: 6000
        onTriggered: {
            root.clock = Date.now();
            const m = root.minutes, n = root.name;
            root.since = 0; root.found = []; root.declined = false;
            if (root.on && root.byItself) root.set(false, true);
            if (m < 1 || !n) return;
            if (Persist.automates) {
                const p = Object.assign({}, root.prefs.gamePlayed);
                p[n] = { minutes: (p[n]?.minutes ?? 0) + m, last: Date.now() };
                root.prefs.gamePlayed = p;
            }
            Island.system("sports_esports", n, "Played " + root.spell(m));
        }
    }

    IpcHandler {
        target: "game"
        enabled: root.acts
        function toggle(): void { root.toggle(); }
        function stats(): void {
            Persist.data.gameHud = !Persist.data.gameHud;
            if (Persist.data.gameHud && !root.on) Island.system("speed", "Game stats on", "In the corner while Game mode is on");
        }
        function state(): string { return JSON.stringify({ on: root.on, byItself: root.byItself, running: root.running, name: root.name, minutes: root.minutes, declined: root.declined }); }
    }
}

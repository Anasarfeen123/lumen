pragma Singleton
// On battery, three steps (the main shell does this, never the Settings app):
//
// Unplugged, at any charge (Settings → Power → On battery; each part a switch):
//   - the screen dims a step (Persist.batteryDim, 15 % by default); plugging in
//     brings your brightness back, unless you've changed it since
//   - animations calm down (Theme.calm: the same short, plain motion as
//     reduced motion)
//   - heavy background jobs wait (`defer`): past papers, the notes index, VTOP
//     syncs (services/Study.qml); AI limits check every 20 min instead of 5
//   - the music visualiser rests (it runs cava)
// Battery saver by itself (unplugged, Persist.batterySaver % or less, 30 by default): the power
// mode goes to Saver (which turns blur off), the laptop's screen runs at 60 Hz and moving
// wallpapers stand still, until you plug in. Not during a game; pick another power mode
// yourself and it stays out of the way until the next time you unplug.
// Low (unplugged, 20 % or less) without that: blur drops to one light pass. Your own
// blur settings come back the moment you plug in or it's charged past 20 %.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.UPower
import qs.theme

Singleton {
    id: root
    readonly property bool active: Battery.low && Persist.automates && !saving
    property var saved: null            // { passes, size } before lightening

    // ── unplugged, at any charge ──
    readonly property bool inShell: Quickshell.env("LUMEN_SETTINGS_APP") !== "1"
    readonly property bool onBattery: inShell && Persist.automates && Battery.available && !Battery.pluggedIn && (Persist.data.batteryAware ?? true)
    readonly property bool calm: onBattery && (Persist.data.batteryCalm ?? true)
    readonly property bool defer: onBattery && (Persist.data.batteryDefer ?? true)
    Binding { target: Theme; property: "calm"; value: root.calm }

    // ── battery saver, by itself ──
    property bool saving: false
    property bool settled: false        // the power mode has become Saver
    property bool declined: false       // you chose another mode meanwhile
    property int mock: -1               // dev: pretend to be unplugged at this %; the real power mode stays
    readonly property int limit: Persist.data.batteryAware ? Persist.data.batterySaver : 0
    readonly property bool unplugged: mock >= 0 || onBattery
    readonly property real charge: mock >= 0 ? mock / 100 : Battery.percentage
    readonly property bool due: unplugged && limit > 0 && charge <= limit / 100 && !GameMode.on && !declined
    readonly property bool over: !unplugged || limit === 0 || GameMode.on || declined
    onDueChanged: decide.restart()
    onOverChanged: decide.restart()
    onUnpluggedChanged: if (!unplugged) declined = false
    Timer { id: decide; interval: 1500; running: true; onTriggered: root.review() }        // also once at the start: the last session may have ended in it
    function review() {
        if (!inShell || !(Persist.automates || mock >= 0 || saving)) return;
        const want = due || (saving && !over);
        if (want && !saving) {
            if (mock < 0) {
                if (Persist.data.batteryBefore < 0) Persist.data.batteryBefore = PowerProfiles.profile;
                settled = Power.saver;
                Power.saverOn();
            }
            saving = true;
            screen(true);
            Island.system("energy_savings_leaf", "Battery saver on", Math.round(charge * 100) + "% left");
        } else if (!want) {
            const was = saving;
            saving = false;
            if (was || !unplugged) screen(false);
            if (GameMode.on) return;                    // it has the power mode; this runs again when the game ends
            const before = Persist.data.batteryBefore;
            if (before >= 0) {
                if (Power.saver && before !== PowerProfile.PowerSaver) PowerProfiles.profile = before;
                Persist.data.batteryBefore = -1;
            }
            if (was) Island.system("battery_charging_full", "Battery saver off", "");
        }
    }
    function screen(calm) { Quickshell.execDetached([Theme.lumenRoot + "/scripts/monitors.py", "eco", calm ? "on" : "off"]); }
    Connections { target: GameMode; function onOnChanged() { decide.restart(); } }
    Connections {
        target: Power
        function onProfileChanged() {
            if (!root.saving || GameMode.on || root.mock >= 0) return;
            if (Power.saver) root.settled = true;
            else if (root.settled) root.declined = true;
        }
    }
    // Hyprland read its files again: they have the full speed and the blur in them
    Connections { target: Hyprland; enabled: root.saving; function onRawEvent(event) { if (event.name === "configreloaded") again.restart(); } }
    Timer { id: again; interval: 600; onTriggered: if (root.saving) { root.screen(true); if (root.mock < 0) Power.applyBlur(); } }
    IpcHandler { target: "lowpowerTest"; enabled: Quickshell.env("LUMEN_DEV") === "1"; function mock(percent: int): void { root.mock = percent; } }

    property real dimmedFrom: -1        // your brightness before the battery step (-1: not dimmed)
    property real dimmedTo: -1
    onOnBatteryChanged: onBattery ? dim() : undim()
    function dim() {
        const step = (Persist.data.batteryDim ?? 15) / 100;
        if (step <= 0 || dimmedFrom >= 0 || Brightness.value <= 0.05) return;
        dimmedFrom = Brightness.value;
        dimmedTo = Math.max(0.05, Brightness.value - step);
        Brightness.set(dimmedTo);
    }
    function undim() {
        if (dimmedFrom < 0) return;
        // only if it's still where we left it: a change of yours stays
        if (Math.abs(Brightness.value - dimmedTo) < 0.03) Brightness.set(dimmedFrom);
        dimmedFrom = -1; dimmedTo = -1;
    }
    Connections { target: Brightness; function onChangedByUser() { root.dimmedFrom = -1; root.dimmedTo = -1; } }
    IpcHandler {
        target: "lowpower"
        function state(): string { return JSON.stringify({ onBattery: root.onBattery, calm: root.calm, defer: root.defer, low: root.active, saving: root.saving, declined: root.declined, dimmedFrom: root.dimmedFrom }); }
    }

    onActiveChanged: active ? lighten() : restore()
    Component.onCompleted: if (active) lighten()

    // blur styles that redraw all the time (Settings → Appearance)
    readonly property bool alwaysMoves: ["aurora", "jar", "shimmer"].includes(Theme.tokens.prefs?.blur_style)
    function lighten() {
        reader.running = true;          // remember yours first, then lighten
    }
    function restore() {
        if (!saved) return;
        Quickshell.execDetached(["hyprctl", "eval", `hl.config({ decoration = { blur = { passes = ${saved.passes}, size = ${saved.size} } } })`]);
        saved = null;
        if (alwaysMoves) Quickshell.execDetached(["hyprctl", "reload"]);        // your blur style again
        Island.system("battery_full", "Visuals back to normal", "");
    }
    Process {
        id: reader
        command: ["sh", "-c", 'hyprctl getoption decoration:blur:passes | sed -n "s/^int: //p"; hyprctl getoption decoration:blur:size | sed -n "s/^int: //p"']
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().split(/\s+/).map(Number);
                if (!root.active || v.length < 2 || isNaN(v[0])) return;
                if (!root.saved) root.saved = { passes: v[0], size: v[1] };
                Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { passes = 1, size = 4 } } })"]);
                if (root.alwaysMoves) Hypr.set('{ decoration = { blur = { variant = "frost" } } }');
                Island.system("battery_saver", "Lighter visuals", "Battery " + Math.round(Battery.percentage * 100) + "% — less blur, the visualiser rests");
            }
        }
    }
}

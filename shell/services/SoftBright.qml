pragma Singleton
// Soften bright windows (Settings → Display → Brightness, off by default):
// between sunset and sunrise, when what's on screen is mostly white, the
// screen is turned down; back to your level when it's dark again.
//
// It looks when the window, its title or the workspace changes (and every few
// seconds only while turned down), so it costs nothing at rest. Moving the
// brightness yourself always wins: it lets go until the next bright window.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

Singleton {
    id: root
    readonly property bool night: Sun.now < Sun.sunrise || Sun.now > Sun.sunset
    readonly property bool on: (Persist.data.softBright ?? false) && night && Brightness.available && !Lock.locked && !GameMode.on
    readonly property bool acts: Persist.automates       // a test session only measures
    readonly property real enter: 0.62                   // mean light of the picture
    readonly property real leave: 0.5
    readonly property real floor: 0.3                    // never lower than this (perceived level)

    property real light: 0
    property bool soft: false
    property bool letGo: false                           // you changed the brightness: leave it for this bright spell
    property real target: -1

    readonly property var win: Hyprland.activeToplevel
    readonly property string where: (win?.address ?? "") + "|" + (win?.title ?? "") + "|" + (Hyprland.focusedWorkspace?.id ?? "")
    onWhereChanged: if (on) { soon.restart(); later.restart(); }
    onOnChanged: on ? soon.restart() : release()
    Timer { id: soon; interval: 250; onTriggered: root.look() }
    Timer { id: later; interval: 1500; onTriggered: root.look() }      // a page that was still loading
    Timer { running: root.on && root.soft; interval: 4000; repeat: true; onTriggered: root.look() }

    function look() {
        if (!on || probe.running) return;
        probe.command = [Theme.lumenRoot + "/scripts/screen-light.py", Hyprland.focusedMonitor?.name ?? ""];
        probe.running = true;
    }
    Process {
        id: probe
        stdout: StdioCollector { onStreamFinished: { const v = parseFloat(text); if (!isNaN(v)) root.judge(v); } }
    }
    function judge(v) {
        light = v;
        if (!on) return;
        if (v < leave) { letGo = false; release(); return; }
        if (v < enter || soft || letGo) return;
        const to = Math.max(floor, Brightness.value * 0.7);
        if (to > Brightness.value - 0.05) return;        // dim already
        soft = true;
        if (!acts) return;
        Persist.data.softBrightFrom = Brightness.value;  // kept, so a restart in between can't leave you in the dark
        target = to;
        Brightness.set(to);
    }
    function release() {
        if (!soft) return;
        soft = false; target = -1;
        const from = Persist.data.softBrightFrom;
        Persist.data.softBrightFrom = -1;
        if (acts && from > 0) Brightness.set(from);
    }
    Connections {
        target: Brightness
        function onValueChanged() {
            if (!root.soft || root.target < 0 || Math.abs(Brightness.value - root.target) < 0.04) return;
            root.soft = false; root.target = -1; root.letGo = true;
            Persist.data.softBrightFrom = -1;
        }
    }
    // the shell went away while the screen was turned down: put it back (once settings and backlight are read)
    Timer {
        running: root.acts; interval: 3000
        onTriggered: {
            const from = Persist.data.softBrightFrom ?? -1;
            if (Brightness.available && !root.soft && from > 0) { Persist.data.softBrightFrom = -1; Brightness.set(from); }
        }
    }
    IpcHandler { target: "softBright"; function state(): string { return JSON.stringify({ on: root.on, light: root.light, soft: root.soft, letGo: root.letGo }); } }
}

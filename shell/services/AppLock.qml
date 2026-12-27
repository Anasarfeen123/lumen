pragma Singleton
// App lock: apps that stay covered until it's you (Verify). They open again
// without asking until you lock the screen, close them, or leave them alone for
// ten minutes. This keeps people beside you out of a window; it isn't encryption,
// and someone who can already use your account's files doesn't need the window.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root
    readonly property var apps: Persist.data.lockedApps ?? []
    property var opened: ({})                   // class → when it was last in front
    readonly property int restMs: 600000

    function classOf(t) { return t?.lastIpcObject?.class || t?.wayland?.appId || ""; }
    function isLocked(cls) { return apps.includes(cls); }
    function isShut(cls) { return cls !== "" && apps.includes(cls) && !opened[cls]; }
    function shut(toplevel) { return apps.length > 0 && isShut(classOf(toplevel)); }
    function openUp(cls) { const o = Object.assign({}, opened); o[cls] = Date.now(); opened = o; }
    // Taking the lock off is for whoever could open it
    function setLocked(cls, on) {
        if (!cls || (!on && isShut(cls))) return;
        if (on) openUp(cls);
        Persist.data.lockedApps = on ? apps.filter(a => a !== cls).concat([cls]) : apps.filter(a => a !== cls);
        Island.system(on ? "lock" : "lock_open", on ? "It asks for you from now on" : "It opens without asking", on ? "After you lock the screen, close it, or leave it for 10 minutes" : "");
        if (on) Verify.probe();
    }
    function shutAll() { opened = ({}); }

    IpcHandler {
        target: "appLock"
        function status(): string { return JSON.stringify({ apps: root.apps, covered: root.covered.length, front: root.classOf(root.front), opened: Object.keys(root.opened) }); }
        function shut(): void { root.shutAll(); }
    }
    readonly property var front: Hyprland.activeToplevel
    // The windows in view that are shut
    readonly property var covered: apps.length === 0 ? [] : Hyprland.toplevels.values.filter(t => shut(t) && inView(t))
    function inView(t) {
        const m = t.monitor, ws = t.lastIpcObject?.workspace?.name ?? "";
        return !!m && (t.workspace?.id === m.activeWorkspace?.id || t.lastIpcObject?.pinned === true
                       || (ws.startsWith("special:") && (m.lastIpcObject?.specialWorkspace?.name ?? "") === ws));
    }
    Connections { target: Lock; function onLockedChanged() { if (Lock.locked) root.shutAll(); } }
    // Where they are, while something is covered (Hyprland doesn't announce a resize)
    Timer { running: root.covered.length > 0 && !Lock.locked; interval: 200; repeat: true; triggeredOnStart: true; onTriggered: { Hyprland.refreshToplevels(); Hyprland.refreshMonitors(); } }
    Timer {
        running: Object.keys(root.opened).length > 0; interval: 30000; repeat: true
        onTriggered: {
            const now = Date.now(), here = root.classOf(root.front), alive = new Set(Hyprland.toplevels.values.map(t => root.classOf(t))), o = {};
            for (const c of Object.keys(root.opened)) {
                const at = c === here ? now : root.opened[c];
                if (alive.has(c) && now - at < root.restMs) o[c] = at;
            }
            root.opened = o;
        }
    }
}

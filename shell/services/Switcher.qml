pragma Singleton
// Alt+Tab window switcher state.
//   Alt+Tab / Alt+Shift+Tab   open, step forward / back (most recent first)
//   Alt+`                     only windows of the focused app
//   release Alt               switch to the selected window; a quick tap goes straight
//                             there and the strip is never drawn
//   Minimised windows come last; picking one brings it back to where you are.
//   Esc cancels · Q closes the selected window · Enter / click switches
// The Alt release comes from a transparent release bind in keybinds.lua
// (switcherCommit); the switcher window's own key-release is a backup.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root
    property bool open: false
    property bool shown: false             // the strip is on screen: only once Alt has been held a moment
    onOpenChanged: if (open) hold.restart(); else { hold.stop(); shown = false; }
    Timer { id: hold; interval: 110; onTriggered: root.shown = root.open }
    property int index: 0
    property var items: []                 // { address, cls, title, workspace, toplevel }
    property bool appMode: false
    property var pending: null             // { dir, sameApp } while the list loads

    function start(dir, sameApp) {
        if (open) { if (!!sameApp === appMode) step(dir); return; }
        if (clients.running) return;
        pending = { dir, sameApp: !!sameApp, commit: false };
        clients.running = true;
    }
    function step(d) { if (items.length) index = (index + d + items.length) % items.length; }
    // Close first, focus a beat later: while the strip holds the keyboard, Hyprland
    // would hand focus back to the previous window as it closes. Not drawn: at once.
    property string target: ""
    function commit() {
        if (!open) { if (clients.running && pending) pending.commit = true; return; }   // Alt was quicker than the list
        const drawn = shown;
        target = items[index]?.address ?? "";
        open = false;
        if (items[index]?.minimised) Hypr.moveToWorkspace(target, Hyprland.focusedWorkspace?.id ?? 1, false);
        if (drawn) focusLater.restart(); else if (target) Hypr.focusWindow(target);
    }
    Timer { id: focusLater; interval: 30; onTriggered: if (root.target) { Hypr.focusWindow(root.target); makeSure.restart(); } }
    // Now and then the hand-back still comes last: look once more, and ask again if so
    Timer {
        id: makeSure
        interval: 60
        onTriggered: if (!root.open && root.target && "0x" + (Hyprland.activeToplevel?.address ?? "") !== root.target) Hypr.focusWindow(root.target)
    }
    function cancel() { open = false; }
    function closeSelected() {
        const it = items[index];
        if (!it) return;
        Hypr.closeWindow(it.address);
        const rest = items.filter((_, i) => i !== index);
        if (rest.length === 0) { open = false; return; }
        items = rest;
        index = Math.min(index, rest.length - 1);
    }

    Process {
        id: clients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list;
                try { list = JSON.parse(text); } catch (e) { return; }
                const small = c => c.workspace?.name === "special:minimized";
                list = list.filter(c => c.mapped && !c.hidden && ((c.workspace?.id ?? -1) > 0 || small(c)))
                           .sort((a, b) => small(a) - small(b) || a.focusHistoryID - b.focusHistoryID);
                // nothing in front (you just minimised it, or an empty workspace): the first is news too
                const inFront = !!Hyprland.activeToplevel && list.some(c => c.address === "0x" + Hyprland.activeToplevel.address && !small(c));
                const p = root.pending ?? { dir: 1, sameApp: false };
                if (p.sameApp && list.length) list = list.filter(c => c.class === list[0].class);
                const tops = Hyprland.toplevels.values;
                root.items = list.map(c => ({
                    address: c.address, cls: c.class, title: c.title, workspace: c.workspace?.name ?? "", minimised: small(c),
                    toplevel: tops.find(t => "0x" + t.address === c.address) ?? null,
                }));
                if (root.items.length === 0) return;
                root.appMode = p.sameApp;
                root.index = p.dir < 0 ? root.items.length - 1 : inFront && root.items.length > 1 ? 1 : 0;
                root.open = true;
                if (p.commit) root.commit();
            }
        }
    }

    GlobalShortcut { appid: "lumen"; name: "switcherNext"; description: "Switch windows"; onPressed: root.start(1, false) }
    GlobalShortcut { appid: "lumen"; name: "switcherPrev"; description: "Switch windows (back)"; onPressed: root.start(-1, false) }
    GlobalShortcut { appid: "lumen"; name: "switcherApp"; description: "Switch windows of this app"; onPressed: root.start(1, true) }
    GlobalShortcut { appid: "lumen"; name: "switcherCommit"; description: "Switcher: Alt released"; onReleased: root.commit(); onPressed: root.commit() }

    IpcHandler {
        target: "switcher"
        function next(): void { root.start(1, false); }
        function prev(): void { root.start(-1, false); }
        function commit(): void { root.commit(); }
        function cancel(): void { root.cancel(); }
    }
}

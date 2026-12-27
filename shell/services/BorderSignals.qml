pragma Singleton
// Borders that say something (Settings → Appearance → Windows): red around a terminal with something
// running as admin in it, green while Claude or Codex works there, amber when one wants you. Here each
// window gets a tag; the colours are hypr/rules.lua's. Hyprland 0.57 and later.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

Singleton {
    id: root
    readonly property bool on: Persist.data.borderSignals
    property var admins: ({})                   // window address → true
    property var marked: ({})                   // window address → its tag, as Hyprland was told

    readonly property var terminals: Hyprland.toplevels.values.filter(t => Clipboard.terminals.includes(t.lastIpcObject?.class ?? "") && Agents.windowPid(t) > 0)
    readonly property var wished: {
        const out = {};
        if (!on) return out;
        for (const t of terminals) {
            const pid = Agents.windowPid(t), here = Agents.list.filter(a => a.pids.includes(pid));
            const tag = admins[t.address] ? "lumen-admin" : here.some(a => Agents.wants(a)) ? "lumen-wants" : here.some(a => a.state === "working") ? "lumen-working" : "";
            if (tag) out[t.address] = tag;
        }
        return out;
    }
    onWishedChanged: Qt.callLater(tell)
    function tag(address, change) { Hyprland.dispatch(`hl.dsp.window.tag({ tag = "${change}", window = "address:0x${address}" })`); }
    function tell() {
        const open = Hyprland.toplevels.values.map(t => t.address);
        for (const a in marked) if (marked[a] !== wished[a] && open.includes(a)) tag(a, "-" + marked[a]);
        for (const a in wished) if (marked[a] !== wished[a]) tag(a, "+" + wished[a]);
        marked = Object.assign({}, wished);
    }
    // a shell that starts again doesn't know what the last one marked
    Component.onCompleted: Quickshell.execDetached(["hyprctl", "eval", 'for _, w in ipairs(hl.get_windows()) do for _, t in ipairs({ "lumen-admin", "lumen-wants", "lumen-working" }) do hl.dispatch(hl.dsp.window.tag({ tag = "-" .. t, window = w })) end end'])

    // Looks when a terminal's title changes to something else (the command it runs), or one opens or is
    // gone to; and every few seconds only while something does run as admin, to see it end
    property var titles: ({})
    Connections {
        target: Hyprland
        enabled: root.on
        function onRawEvent(ev) {
            if (ev.name === "windowtitlev2") {
                const at = ev.data.indexOf(","), a = ev.data.slice(0, at), words = ev.data.slice(at + 1).replace(/^[^\w~\/]+/, "");
                if (!root.terminals.some(t => t.address === a) || root.titles[a] === words) return;     // a spinner turning isn't news
                root.titles[a] = words;
                look.start();
            } else if (ev.name === "activewindowv2" || ev.name === "openwindow") look.start();
        }
    }
    onOnChanged: if (on) look.start()
    Timer { id: look; interval: 700; onTriggered: if (root.on && root.terminals.length && !probe.running) probe.running = true }
    Timer { interval: 3000; repeat: true; running: root.on && Object.keys(root.admins).length > 0; onTriggered: look.start() }
    Process {
        id: probe
        // the windows with a root process somewhere under them
        command: ["sh", "-c", 'ps -eo pid=,ppid=,euid= | awk -v want="$1" \'{ up[$1] = $2; if ($3 == 0) root[$1] = 1 } END { n = split(want, w, " "); for (i = 1; i <= n; i++) mine[w[i]] = 1; for (p in root) for (q = up[p]; q > 1; q = up[q]) if (q in mine) { hit[q] = 1; break } for (q in hit) print q }\'',
                  "sh", root.terminals.map(t => Agents.windowPid(t)).join(" ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const pids = text.split("\n").filter(Boolean).map(Number), next = {};
                for (const t of root.terminals) if (pids.includes(Agents.windowPid(t))) next[t.address] = true;
                if (JSON.stringify(next) !== JSON.stringify(root.admins)) root.admins = next;
            }
        }
    }
}

pragma Singleton

// Default output/input from PipeWire. Event-driven: properties update when
// PipeWire changes, whatever caused the change (keys, apps, pavucontrol).
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property bool ready: sink?.ready ?? false

    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property bool micMuted: source?.audio?.muted ?? false
    readonly property string deviceName: sink?.description || sink?.nickname || sink?.name || ""

    // Real output devices (not app streams), for the output picker
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio && !preset(n))
    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio && !preset(n))
    function preset(n) { return /^lumen-preset-/.test(n.name ?? ""); }        // services/SoundPresets.qml's own nodes
    function setSource(node) { Pipewire.preferredDefaultAudioSource = node; }
    // Apps playing sound right now (playback streams), for per-app volume
    // (properties only arrive once a node is tracked, so track every stream)
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream)
    readonly property var apps: streams.filter(n => n.audio && !preset(n) && (n.properties?.["media.class"] ?? "") === "Stream/Output/Audio")
    // Every stream, not a filtered list: a filter on properties that arrive
    // late keeps binding and unbinding nodes, and Quickshell's PipeWire code
    // crashed unbinding one (2026-11-01). The log noise it would have saved
    // isn't worth that.
    PwObjectTracker { objects: [root.sink, root.source].concat(root.sinks).concat(root.sources).concat(root.streams) }
    // One entry per app (Firefox often has several streams); system noise hidden
    readonly property var appGroups: {
        const out = [];
        for (const n of apps) {
            const p = n.properties ?? {};
            const name = p["application.name"] || n.description || n.name || "App";
            if (/speech-dispatcher|sd_dummy/i.test(name + (p["application.process.binary"] ?? ""))) continue;
            let g = out.find(x => x.name === name);
            if (!g) { g = { name, binary: p["application.process.binary"] ?? "", iconName: p["application.icon-name"] ?? "", nodes: [] }; out.push(g); }
            g.nodes.push(n);
        }
        return out;
    }
    // The sound of one window's app: by its process, else by name (browsers and Flatpaks
    // play from a helper process). `cls` is the window's class, `name` the app's name.
    function groupFor(cls, name, pid) {
        const squash = t => String(t ?? "").toLowerCase().replace(/\.(desktop|exe)$/, "").replace(/[^a-z0-9]/g, "");
        const want = [cls, String(cls ?? "").split(".").pop(), name].map(squash).filter(x => x.length > 2);
        return appGroups.find(g => pid && g.nodes.some(n => String(n.properties?.["application.process.id"] ?? "") === String(pid)))
            ?? appGroups.find(g => [g.name, g.binary, g.iconName].map(squash).some(x => x !== "" && want.includes(x))) ?? null;
    }
    // one step up or down, shown in the island like the volume keys
    function nudgeApp(g, step, name) {
        if (!g) return;
        const v = Math.max(0, Math.min(1, groupVolume(g) + step));
        setGroupVolume(g, v);
        Island.osd("app", v <= 0 ? "volume_off" : v < 0.5 ? "volume_down" : "volume_up", v, name || g.name);
    }
    function groupVolume(g) { return g.nodes.reduce((m, n) => Math.max(m, n.audio?.volume ?? 0), 0); }
    function groupMuted(g) { return g.nodes.every(n => n.audio?.muted ?? false); }
    function setGroupVolume(g, v) { for (const n of g.nodes) if (n.audio) { n.audio.muted = false; n.audio.volume = Math.max(0, Math.min(1, v)); } }
    function toggleGroupMute(g) { const m = !groupMuted(g); for (const n of g.nodes) if (n.audio) n.audio.muted = m; }

    function appName(node) {
        const p = node?.properties ?? {};
        return p["application.name"] || p["media.name"] || node?.description || node?.name || "App";
    }
    function appIconName(node) {
        const p = node?.properties ?? {};
        return p["application.icon-name"] || p["application.process.binary"] || p["application.name"] || "";
    }

    function label(node) { return node?.description || node?.nickname || node?.name || "Unknown"; }
    function nextSink() {
        if (sinks.length < 2) return;
        const n = sinks[(sinks.findIndex(s => s.id === sink?.id) + 1) % sinks.length];
        setSink(n);
        return label(n);
    }
    function setSink(node) { Pipewire.preferredDefaultAudioSink = node; }

    function setVolume(v) {
        if (sink?.audio) sink.audio.volume = Math.max(0, Math.min(1, v));
    }
    function nudge(delta) {
        if (sink?.audio) { sink.audio.muted = false; setVolume(volume + delta); }
    }
    function toggleMute() { if (sink?.audio) sink.audio.muted = !sink.audio.muted; }
    function toggleMicMute() { if (source?.audio) source.audio.muted = !source.audio.muted; }

    // Explicit, short microphone check. The meter keeps no recording and
    // stops when Tools closes, changes page, or its ten seconds are up.
    property bool micTesting: false
    readonly property real micLevel: micTesting ? Math.min(1, Math.max(0, micPeak.peak)) : 0
    function testMic() { if (source) { micTesting = true; micTestEnd.restart(); } }
    PwNodePeakMonitor { id: micPeak; node: root.source; enabled: root.micTesting }
    Timer { id: micTestEnd; interval: 10000; onTriggered: root.micTesting = false }
}

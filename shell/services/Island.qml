pragma Singleton

// Island controller — decides WHAT the island shows. Views only render it.
//
// Two kinds of content (DESIGN.md §8.2):
//   persistent  derived from system state, shown while true
//               critical battery > recording
//               (music is NOT persistent: it announces itself briefly, then the
//               clock returns with an equalizer — see content/Idle.qml)
//   transient events with a lifetime (OSD, notification, system, …)
//
// Transient rules
//   • lower `priority` number wins; a higher-priority event replaces the
//     current one, which is re-queued if it is `queueable`
//   • an event with the same `key` as the current one updates it in place
//     (volume key bursts don't re-animate)
//   • hovering or pinning pauses the dismiss timer
//   • queued events go stale: anything older than its duration + 4 s is
//     dropped instead of replayed (notifications live on in history)
//
// Glances: small confirmations ("Wi-Fi on", "Clipboard sent", "Charging")
// don't take the island over. system() shows them as an icon beside the
// clock for a moment (content/Idle.qml); hovering the island reads it, and the
// Now timeline keeps it. Warnings and errors stay cards, and notice() is a
// card for things you need to read (a reminder, an instruction, why nothing
// happened).
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    // Priorities (lower = more important). User feedback beats ambient info.
    readonly property QtObject priority: QtObject {
        readonly property int osd: 1          // volume / brightness / mic — direct response to input
        readonly property int notification: 2
        readonly property int system: 3
        readonly property int screenshot: 4
        readonly property int nowPlaying: 5
        readonly property int workspace: 6
    }

    property var active: null
    property real activeSince: 0         // when the card now showing appeared
    onActiveChanged: activeSince = Date.now()
    property var queue: []
    property bool hovered: false        // hover *intent* (delayed) — drives expansion
    property bool pointerInside: false  // raw — pauses the dismiss timer immediately
    property bool pinned: false
    property bool ready: false

    // Where the focused island currently is — the overview's search field
    // starts from exactly this shape so the island appears to become it.
    property real shapeWidth: 120
    property real shapeY: 8

    // ── which screen ──
    // Settings → Bar & Island, with more than one: the screen you're using, every
    // screen, or always the same one. A card stays on the screen it came up on while
    // you move to another; resting on any screen's island opens it there. A card
    // doesn't cover a fullscreen game or film when another screen is free.
    readonly property string choice: Persist.data.islandScreen ?? "focused"
    readonly property bool everywhere: choice === "all"
    readonly property var screenNames: Hyprland.monitors.values.map(m => m.name)
    readonly property string home: screenNames.includes(choice) ? choice : (Hyprland.focusedMonitor?.name ?? screenNames[0] ?? "")
    property string holder: ""
    readonly property bool held: active !== null || pinned || hovered || timelineOpen
    readonly property string screen: held && screenNames.includes(holder) ? holder : home
    function pickScreen(kind) {
        const busy = m => m?.activeWorkspace?.hasFullscreen ?? false, all = Hyprland.monitors.values, at = all.find(m => m.name === home);
        if (kind === "osd" || choice === home || !busy(at)) return home;       // volume keys answer where you are
        return all.find(m => !busy(m))?.name ?? home;
    }
    // The pointer rests on another screen's island: it opens there
    function claim(name) {
        if (active !== null || pinned || timelineOpen) return false;
        holder = name; pointerInside = true;
        return true;
    }

    // ── persistent sources (fed by IslandSources) ──
    property bool recording: false
    property date recordingSince: new Date()
    property bool recordingPaused: false
    property real recordingPausedAt: 0           // when the current pause began (ms)
    property real recordingPausedTotal: 0        // paused time so far (ms), left out of the clock
    property bool criticalBattery: false
    property bool criticalDismissed: false
    property bool mediaPlaying: false
    property bool mediaPresent: false
    // The player quit: don't leave its card up with nothing in it
    onMediaPresentChanged: {
        if (mediaPresent) return;
        queue = queue.filter(e => e.kind !== "nowPlaying");
        if (active?.kind === "nowPlaying") advance();
    }

    readonly property string persistentKind:
        (criticalBattery && !criticalDismissed) ? "critical"
        : recording ? "recording"
        : Countdown.active ? "timer"
        : "idle"

    readonly property string kind: active?.kind ?? persistentKind
    readonly property var info: active?.data ?? ({})

    // The exact view to render
    readonly property string variant: {
        if (timelineOpen) return "timeline";
        const open = pinned || hovered;
        if (kind === "nowPlaying") return open ? "mediaExpanded" : "mediaCompact";
        // Opening the resting island: the player if there is one, playing or
        // paused, whatever window has focus (a paused song must stay reachable
        // from a terminal); else what you're working on, else date and time
        if (kind === "idle") return !open ? "idle"
            : mediaPresent ? "mediaExpanded"
            : (Context.kind === "dev" || Context.kind === "game") ? "context" : "idlePeek";
        return kind;
    }
    readonly property bool expanded: ["mediaExpanded", "notification", "critical", "screenshot", "context", "device", "timeline", "message", "halo"].includes(variant)

    Timer {
        interval: 2000
        running: true
        onTriggered: root.ready = true
    }

    Timer {
        id: dismissTimer
        interval: root.active?.duration ?? 2000
        running: root.active !== null && !root.pointerInside && !root.pinned
        onTriggered: root.advance()
    }

    // ev: { kind, priority, duration, key?, queueable?, data, force? }
    readonly property real loadedAt: Date.now()
    function push(ev) {
        // The first seconds after the shell (re)loads: every service reports what
        // it finds — Wi-Fi connected, the phone's battery, the headphones, the
        // volume, the workspace — and none of it is news. Those stay quiet;
        // Halo's own cards (a crash restart, "reopen your windows") still show.
        const settling = Date.now() - loadedAt < 6000;
        if (settling && ["system", "device", "osd", "workspace", "notification", "message"].includes(ev.kind)) {
            console.info("Island: quiet at startup:", ev.kind, ev.key ?? "");
            return;
        }
        if (!ready && !ev.force) return;
        ev.key = ev.key ?? ev.kind;
        ev.createdAt = ev.createdAt ?? Date.now();
        remember(ev);
        if (active && active.key === ev.key) {
            active = ev;
            dismissTimer.restart();
            return;
        }
        if (!active || ev.priority <= active.priority) {
            if (active && active.queueable) enqueue(active);
            if (!pinned && !hovered && !timelineOpen) holder = pickScreen(ev.kind);      // (a card that isn't shown moves nothing)
            active = ev;
            dismissTimer.restart();
        } else if (ev.queueable) {
            enqueue(ev);
        }
    }

    function enqueue(ev) {
        const q = queue.filter(e => e.key !== ev.key);
        q.push(ev);
        q.sort((a, b) => a.priority - b.priority);
        queue = q;
    }

    function advance() {
        const now = Date.now();
        const q = queue.filter(e => now - e.createdAt < e.duration + 4000);
        active = q.shift() ?? null;
        queue = q;
        if (active) dismissTimer.restart();
    }

    function dismiss() {
        if (timelineOpen) { closeTimeline(); return; }
        if (active) advance();
        else if (kind === "critical") criticalDismissed = true;
        pinned = false;
    }

    function togglePinned() { if (!held) holder = home; pinned = !pinned; }
    function unpin() { pinned = false; timelineOpen = false; }

    // ── "Now" timeline ─────────────────────────────────────────────────────
    // Scrub the last hour like a film strip (Shift+scroll or sideways scroll on
    // the island): notifications, what the island announced, and what's
    // coming up in the next hour. Kept in memory only.
    property var recent: []             // [{ time, key, kind, icon, title, detail, path? }]
    function remember(ev) {
        if (ev.passing || !["system", "device", "screenshot"].includes(ev.kind)) return;   // notifications come from their history
        const d = ev.data ?? {};
        const item = ev.kind === "screenshot"
            ? { icon: d.video ? "videocam" : "screenshot_monitor", title: d.video ? "Recording" : "Screenshot", detail: (d.path ?? "").replace(/^.*\//, ""), path: d.path ?? "" }
            : { icon: d.icon ?? "info", title: d.title ?? "", detail: d.detail ?? "" };
        if (!item.title) return;
        const now = Date.now();
        let r = recent.filter(e => now - e.time < 3600000);
        // A burst of the same thing (volume, progress updates) is one moment
        if (r.length && r[r.length - 1].key === ev.key && now - r[r.length - 1].time < 10000) r.pop();
        r.push(Object.assign({ time: now, key: ev.key, kind: ev.kind }, item));
        recent = r.slice(-50);
    }
    function timelineEntries() {
        const now = Date.now(), hour = 3600000, out = [];
        for (const e of recent) if (now - e.time < hour) out.push(Object.assign({}, e));
        const h = Notifications.model;
        for (let i = 0; i < h.count; i++) {
            const e = h.get(i);
            if (now - e.time >= hour) continue;
            out.push({ time: e.time, kind: "notification", icon: "notifications", image: e.icon, nid: e.nid,
                       title: e.summary || e.appName, detail: [e.appName, Notifications.plain(e.body)].filter(x => x).join(" · ") });
        }
        for (const e of (Planner.upcoming ?? []))
            if (!e.allDay && e.when > now && e.when - now <= hour)
                out.push({ time: e.when, kind: "event", icon: "event", title: e.title, detail: "Coming up", future: true });
        return out.sort((a, b) => a.time - b.time);
    }
    property bool timelineOpen: false
    property var timeline: []
    property int timelineIndex: 0
    readonly property var timelineItem: timeline[timelineIndex] ?? null
    function openTimeline() {
        timeline = timelineEntries();
        const now = Date.now();
        let i = timeline.length - 1;
        while (i > 0 && timeline[i].future && timeline[i].time > now) i--;       // start at "just now", not the future
        timelineIndex = Math.max(0, i);
        if (!held) holder = home;
        timelineOpen = true;
        pinned = true;                  // keyboard: ←/→ scrub, Esc closes
    }
    // Dev only (LUMEN_DEV): an hour of sample moments
    IpcHandler {
        target: "timelineTest"
        enabled: Quickshell.env("LUMEN_DEV") === "1"
        function scrub(steps: int): void { root.scrub(steps); }
        function fill(): void {
            const now = Date.now(), m = 60000;
            root.recent = [
                { time: now - 52 * m, key: "a", kind: "device", icon: "keyboard", title: "Keychron K2", detail: "Keyboard · connected by USB" },
                { time: now - 41 * m, key: "b", kind: "system", icon: "bluetooth_connected", title: "WH-CH520", detail: "82% battery" },
                { time: now - 33 * m, key: "c", kind: "screenshot", icon: "screenshot_monitor", title: "Screenshot", detail: "Screenshot_2026-09-26_19-02.png" },
                { time: now - 21 * m, key: "d", kind: "system", icon: "task_alt", title: "Build finished", detail: "2m 14s" },
                { time: now - 9 * m, key: "e", kind: "system", icon: "wifi", title: "VITC-HOS2-4", detail: "Connected" },
                { time: now - 2 * m, key: "f", kind: "device", icon: "hard_drive", title: "BACKUP", detail: "USB drive · 63.9 GB · EXFAT" },
            ];
        }
    }
    function closeTimeline() { timelineOpen = false; pinned = false; }
    function toggleTimeline() { if (timelineOpen) closeTimeline(); else openTimeline(); }
    // steps < 0: back in time
    function scrub(steps) {
        if (!timelineOpen) { openTimeline(); return; }
        timelineIndex = Math.max(0, Math.min(timeline.length - 1, timelineIndex + steps));
    }

    // Convenience emitters
    function osd(channel, icon, value, label) {
        push({ kind: "osd", key: "osd", priority: priority.osd, duration: 1200,
               data: { channel, icon, value, label: label ?? "" } });
    }
    // Long-running work: value 0–100, or -1 when there's no estimate.
    // Updates in place (same id); it lingers 6 s after the last update.
    function progress(id, icon, title, value, detail) {
        push({ kind: "progress", key: "progress:" + id, priority: priority.system, duration: 6000, queueable: true, force: true,
               data: { icon, title, value, detail: detail ?? "" } });
    }
    // A plugged-in device worth a card (new, or something you can act on)
    function device(id, data) {
        push({ kind: "device", key: "device:" + id, priority: priority.system, duration: 6000,
               queueable: true, data });
    }
    function system(icon, title, detail, tone) {
        if (tone === "warning" || tone === "error") notice(icon, title, detail, tone);
        else glanceAt(icon, title, detail, tone);
    }
    // A card: for what you need to read, not just notice
    function notice(icon, title, detail, tone) {
        push({ kind: "system", key: "system:" + title, priority: priority.system, duration: 2000,
               queueable: true, data: { icon, title, detail: detail ?? "", tone: tone ?? "normal" } });
    }
    property var glance: null           // { icon, title, detail, tone } — shown by content/Idle.qml
    function glanceAt(icon, title, detail, tone) {
        if (Date.now() - loadedAt < 6000) return;           // settling after a (re)load: none of it is news
        remember({ kind: "system", key: "system:" + title, data: { icon, title, detail: detail ?? "" } });
        glance = { icon, title, detail: detail ?? "", tone: tone ?? "normal", at: Date.now() };
    }
    onGlanceChanged: if (glance && !pointerInside) glanceTimer.restart()
    Timer {
        id: glanceTimer
        interval: 2600
        // restarts whenever it starts running again: reading it on hover keeps it
        running: root.glance !== null && !root.pointerInside
        onTriggered: root.glance = null
    }
}

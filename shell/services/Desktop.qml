pragma Singleton
// The widgets on the wallpaper: which ones, where, how big and in what style.
// A place is a share of the free room (0 = left/top edge, 0.5 = centre, 1 = right/bottom),
// so a layout fits any screen and nothing ends up outside it.
// Arranging: search "arrange desktop", Settings → Appearance, or a right click on a widget.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property var kinds: [
        { id: "clock", label: "Clock", icon: "schedule", styles: ["large", "stacked", "dial"] },
        { id: "weather", label: "Weather", icon: "partly_cloudy_day", styles: ["days", "now"] },
        { id: "music", label: "Music", icon: "music_note", styles: ["card", "cover"] },
        { id: "today", label: "Today", icon: "event_note", styles: ["card"] },
        { id: "calendar", label: "Calendar", icon: "calendar_month", styles: ["month"] },
        { id: "system", label: "System", icon: "speed", styles: ["rings"] }
    ]
    readonly property bool on: Persist.data.desktopWidgets ?? false
    readonly property var layout: Persist.data.desktopLayout ?? []
    property bool editing: false
    readonly property var missing: kinds.filter(k => !layout.some(w => w.kind === k.id))
    function kind(id) { return kinds.find(k => k.id === id) ?? null; }

    function edit() { if (!on) Persist.data.desktopWidgets = true; editing = true; }
    function done() { editing = false; }
    function change(id, what) { Persist.data.desktopLayout = layout.map(w => w.kind === id ? Object.assign({}, w, what) : w); }
    function remove(id) { Persist.data.desktopLayout = layout.filter(w => w.kind !== id); }
    function nextStyle(id) {
        const all = kind(id).styles, now = layout.find(w => w.kind === id)?.style ?? all[0];
        change(id, { style: all[(all.indexOf(now) + 1) % all.length] });
    }
    // a new one lands in the first free corner or edge
    function add(id) {
        const spots = [[0, 1], [1, 0], [1, 1], [0, 0], [0.5, 1], [1, 0.5], [0, 0.5], [0.5, 0]];
        const s = spots.find(p => !layout.some(w => Math.abs(w.x - p[0]) < 0.3 && Math.abs(w.y - p[1]) < 0.3)) ?? [0.5, 0.5];
        Persist.data.desktopLayout = layout.concat([{ kind: id, x: s[0], y: s[1], size: 1, style: kind(id).styles[0] }]);
    }
    IpcHandler {
        target: "desktop"
        function edit(): void { root.edit(); }
        function done(): void { root.done(); }
        function add(id: string): void { if (root.missing.some(k => k.id === id)) root.add(id); }
        function style(id: string): void { if (root.layout.some(w => w.kind === id)) root.nextStyle(id); }
        function state(): string { return JSON.stringify({ on: root.on, editing: root.editing, layout: root.layout }); }
    }

    // How bright the wallpaper is, as a 16×9 grid (0–1): a clock sits straight on the
    // picture, and takes dark or light digits from what's behind it.
    property var shades: []
    readonly property string picture: on || editing ? Wallpapers.current : ""
    onPictureChanged: {
        gauge.running = false;
        if (!picture) return;
        gauge.command = ["magick", picture + "[0]", "-alpha", "off", "-thumbnail", "16x9^", "-gravity", "center", "-extent", "16x9", "-colorspace", "Gray", "-depth", "8", "txt:-"];
        gauge.running = true;
    }
    function shade(x, y) {
        const v = shades[Math.max(0, Math.min(8, Math.floor(y * 9))) * 16 + Math.max(0, Math.min(15, Math.floor(x * 16)))];
        return v ?? 0;
    }
    Process {
        id: gauge
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const m = /^(\d+),(\d+): \((\d+)/.exec(line);
                    if (m) out[Number(m[2]) * 16 + Number(m[1])] = Number(m[3]) / 255;
                }
                root.shades = out;
            }
        }
    }
}

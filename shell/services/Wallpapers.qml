pragma Singleton

// Wallpaper library + picker state. The list comes from
// `scripts/wallpaper.sh list`; thumbnails are made in the background by
// `wallpaper.sh thumbs` (480 px, cached by path hash) the first time the
// picker opens. Applying goes through `wallpaper.sh set` so the shell's
// cross-fade, the overview tiles and the lock screen all follow.
//
// "Match accent": the accent hue is taken from the wallpaper's most vivid
// colour (OKLCH hue, kept clear of success/warning/error by build.py).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root

    property bool open: false
    onOpenChanged: open ? SurfaceState.claim(root) : SurfaceState.release(root)
    Connections {
        target: SurfaceState
        function onActiveChanged() { if (root.open && SurfaceState.active !== root) root.open = false; }
    }
    property var items: []                  // [{ category, path, thumb }]
    property string current: ""             // the picture (a video's: its first frame)
    property string video: ""               // the video behind it, "" for a picture
    readonly property string chosen: video || current       // the file you picked
    // Lumen's own silks, glows and nights can move (modules/background/LiveLayer.qml): which shader, "" for none
    function liveOf(path) {
        const name = /\/lumen\/wallpapers\/([^/]+)\.jpg$/.exec(path)?.[1] ?? "";
        return /( night|^Night sky)$/.test(name) ? "night" : /^[A-Z][a-z]+ (silk|glow)$/.test(name) ? name : "";
    }
    readonly property bool canMove: video === "" && liveOf(current) !== ""
    readonly property string live: canMove && (Persist.data.wallpaperLive ?? false) ? liveOf(current) : ""
    // The first ones that moved were videos ("Ion silk, moving.mp4"): the same picture, drawn live, takes their place
    readonly property var wasFilm: /^(.*\/lumen\/wallpapers\/[^/]+), moving\.mp4$/
    Timer {
        interval: 4000; running: Persist.automates
        onTriggered: {
            const still = p => p.replace(root.wasFilm, "$1.jpg"), now = root.video;
            if (root.favs.some(p => root.wasFilm.test(p))) Persist.data.wallpaperFavs = [...new Set(root.favs.map(still))];
            if (root.wasFilm.test(now) && root.liveOf(still(now))) { Persist.data.wallpaperLive = true; root.apply(still(now)); }
        }
    }
    function isVideo(p) { return /\.(mp4|webm|mkv|mov)$/i.test(p ?? ""); }
    readonly property var favs: Persist.data.wallpaperFavs ?? []
    function isFav(p) { return favs.includes(p); }
    function setFav(p, on) { if (p) Persist.data.wallpaperFavs = on ? favs.filter(x => x !== p).concat(p) : favs.filter(x => x !== p); }
    readonly property bool hasFavs: items.some(i => favs.includes(i.path))
    property string category: "All"
    readonly property var categories: ["All"].concat(hasFavs ? ["Favourites"] : [], [...new Set(items.map(i => i.category))])
    function inCategory(c) { return c === "All" ? items : c === "Favourites" ? items.filter(i => favs.includes(i.path)) : items.filter(i => i.category === c); }
    readonly property var visibleItems: inCategory(categories.includes(category) ? category : "All")
    readonly property bool matchAccent: (Theme.tokens.accent_name ?? "") === "wallpaper"
    // build.py falls back to Ion's hue (212) when no wallpaper hue is stored
    readonly property bool hueKnown: (Theme.tokens.accent_hue ?? 212) !== 212

    readonly property string script: Theme.lumenRoot + "/scripts/wallpaper.sh"
    readonly property string thumbDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/lumen/thumbs"
    property int thumbsVersion: 0           // bumps when thumbnails finish → images reload

    function thumbFor(path) { return "file://" + thumbDir + "/" + Qt.md5(path) + ".jpg?v=" + thumbsVersion; }

    function toggle() { open ? hide() : show(); }
    function show() { refresh(); open = true; }
    function hide() { open = false; }

    function refresh() {
        if (!lister.running) lister.running = true;
    }

    function apply(path) {
        Quickshell.execDetached([script, "set", path]);
        Persist.data.wallpaperChanged = Date.now();
        if (isVideo(path)) return;          // its first frame arrives through the file below
        current = path; video = "";
        if (matchAccent) quantizer.source = "file://" + path;
    }

    property bool shuffleNext: false        // asked before the list was read (it's read when first needed)
    function random() {
        if (items.length === 0) { shuffleNext = true; refresh(); return; }
        // out of what you're looking at in the picker, else what Settings says
        let from = inCategory(open ? category : Persist.data.wallpaperFrom ?? "All");
        if (from.length < 2) from = items;
        const pool = from.filter(i => i.path !== chosen);
        if (pool.length > 0) apply(pool[Math.floor(Math.random() * pool.length)].path);
    }

    function setMatchAccent(on) {
        if (on) {
            Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "accent", "wallpaper"]);
            if (current !== "") quantizer.source = "file://" + current;
        } else {
            Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "accent", "ion"]);
        }
    }

    Process {
        id: lister
        command: [root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab > 0) out.push({ category: line.slice(0, tab), path: line.slice(tab + 1) });
                }
                root.items = out;
                if (root.shuffleNext) { root.shuffleNext = false; if (out.length > 0) root.random(); }
                if (!thumber.running) thumber.running = true;
            }
        }
    }

    Process {
        id: thumber
        command: [root.script, "thumbs"]
        onExited: root.thumbsVersion++
    }

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/lumen/wallpaper"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const p = text().trim(), changed = root.current !== "" && p !== root.current;
            root.current = p;
            if (changed && root.matchAccent && /\/stills\/[0-9a-f]+\.jpg$/.test(p)) quantizer.source = "file://" + p;
            // Accent follows the wallpaper but no hue was ever derived → derive it now
            if (root.matchAccent && !root.hueKnown && root.current !== "") quantizer.source = "file://" + root.current;
        }
    }

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/lumen/wallpaper-video"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.video = text().trim()
    }

    // ── your own pictures ──
    signal added(string path)
    function add() { if (!adder.running) adder.running = true; }
    Process {
        id: adder
        command: [root.script, "add"]
        stdout: StdioCollector { onStreamFinished: { const p = text.trim(); if (!p) return; root.refresh(); root.apply(p); root.added(p); } }
    }

    // ── Lumen's own collection, drawn on this computer (scripts/wallpaper-make.py) ──
    readonly property int ownTotal: 40
    readonly property int own: items.filter(i => i.category === "Lumen").length
    property int drawn: -1              // while it draws: how many are done
    property string drawError: ""
    function drawOwn() {
        if (maker.running) return;
        drawn = 0; drawError = "";
        const s = Quickshell.screens[0];
        maker.command = ["nice", "-n", "15", Theme.lumenRoot + "/scripts/wallpaper-make.py", "all", "--size", Math.round(s.width * s.devicePixelRatio) + "x" + Math.round(s.height * s.devicePixelRatio)];
        maker.running = true;
    }
    Process {
        id: maker
        stdout: SplitParser { onRead: l => { root.drawn++; Island.progress("wallpapers", "brush", "Drawing wallpapers", root.drawn / root.ownTotal, root.drawn + " of " + root.ownTotal); } }
        stderr: StdioCollector { onStreamFinished: root.drawError = text.trim().split("\n").pop() }
        onExited: code => {
            root.drawn = -1;
            root.refresh();
            if (code === 0) Island.system("wallpaper", "Lumen's wallpapers are ready", "Super+Ctrl+T, then Lumen");
            else Island.notice("error", "Couldn't draw the wallpapers", root.drawError, "error");
        }
    }

    // ── a new one every so often (Settings → Wallpaper); not over a game or while locked ──
    Timer {
        interval: 60000; repeat: true; triggeredOnStart: true
        running: (Persist.data.wallpaperEvery ?? 0) > 0 && !root.byTime && Persist.automates && !GameMode.on && !Lock.locked
        onTriggered: {
            if (!Persist.data.wallpaperChanged) Persist.data.wallpaperChanged = Date.now();
            else if (Date.now() - Persist.data.wallpaperChanged >= Persist.data.wallpaperEvery * 60000 && !root.open) root.random();
        }
    }

    // ── Accent from wallpaper ──
    ColorQuantizer {
        id: quantizer
        depth: 3
        rescaleSize: 64
        onColorsChanged: {
            if (!root.matchAccent || colors.length === 0) return;
            let best = null, score = -1;
            for (const c of colors) {
                const sc = c.hsvSaturation * Math.min(1, c.hsvValue * 1.4);
                if (sc > score) { score = sc; best = c; }
            }
            if (!best || score < 0.08) return;     // near-grey wallpaper: keep the current hue
            Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "accent-hue", root.oklchHue(best).toFixed(1)]);
        }
    }

    // sRGB colour → OKLCH hue in degrees (same space the tokens use)
    function oklchHue(c) {
        const lin = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        const r = lin(c.r), g = lin(c.g), b = lin(c.b);
        const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
        const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
        const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
        const A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
        const B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
        return (Math.atan2(B, A) * 180 / Math.PI + 360) % 360;
    }

    // ── By time of day (Settings → Wallpaper) ──
    // Four slots follow the sun (services/Sun): dawn · day · dusk · night.
    // An empty slot borrows its neighbour, so two pictures (day + night) is
    // enough. Changes only at a phase edge; the shell does it, not Settings.
    readonly property var slots: Persist.data.wallpaperSlots ?? ({})
    function slotFor(phase) {
        const order = { dawn: ["dawn", "day", "night", "dusk"], day: ["day", "dawn", "dusk", "night"],
                        dusk: ["dusk", "night", "day", "dawn"], night: ["night", "dusk", "dawn", "day"] }[phase] ?? [];
        for (const k of order) if (slots[k]) return slots[k];
        return "";
    }
    function setSlot(phase, path) {
        const s = Object.assign({ dawn: "", day: "", dusk: "", night: "" }, slots);
        s[phase] = path;
        Persist.data.wallpaperSlots = s;
    }
    property string lastPhase: ""
    readonly property bool byTime: Persist.data.wallpaperByTime ?? false
    onByTimeChanged: { lastPhase = ""; followSun(); }
    onSlotsChanged: { lastPhase = ""; followSun(); }
    Connections {
        target: Sun
        enabled: (Persist.data.wallpaperByTime ?? false) && Persist.automates
        function onPhaseChanged() { root.followSun(); }
    }
    function followSun() {
        if (!(Persist.data.wallpaperByTime ?? false) || !Persist.automates) return;
        if (Sun.phase === lastPhase) return;
        lastPhase = Sun.phase;
        const p = slotFor(Sun.phase);
        if (p && p !== chosen) apply(p);
    }
    Timer { interval: 5000; running: true; onTriggered: root.followSun() }     // once after start
}

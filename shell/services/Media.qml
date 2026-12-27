pragma Singleton

// The one media player the UI talks about.
// Choice: a playing player > the one that played most recently > any with a
// track. Players with no title (idle browser tabs) are ignored, and so are the
// ones in `never`.
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Io

Singleton {
    id: root

    // Phone widgets that call themselves a player, all day: Nothing's News Reporter
    // (KDE Connect passes it on as "Nothing Widgets - <phone>"; scripts/link.sh skips it too)
    readonly property var never: ["Nothing Widgets"]
    readonly property var shown: Mpris.players.values.filter(p => (p.trackTitle ?? "") !== "" && !never.some(n => (p.identity ?? "").startsWith(n)))
    // An app signed in on both (Aeri) has the same song on the phone: this computer's is the one to show,
    // unless it's paused here and playing there
    readonly property var here: shown.filter(p => !onPhone(p))
    readonly property var players: shown.filter(p => !onPhone(p) || !here.some(h => h.trackTitle === p.trackTitle && (h.isPlaying || !p.isPlaying)))
    function onPhone(p) { return (p.dbusName ?? "").includes(".kdeconnect."); }
    property var lastPlaying: null

    // A player you picked in the switcher wins until it goes away
    property var chosen: null
    readonly property var active: (players.includes(chosen) ? chosen : null)
                                 ?? players.find(p => p.isPlaying)
                                 ?? (players.includes(lastPlaying) ? lastPlaying : null)
                                 ?? players[0] ?? null
    function choose(p) { chosen = p; }
    function playerName(p) { return p?.identity || p?.desktopEntry || "Player"; }
    readonly property bool shuffleOk: active?.shuffleSupported ?? false
    readonly property bool loopOk: active?.loopSupported ?? false
    function toggleShuffle() { if (shuffleOk) active.shuffle = !active.shuffle; }
    function cycleLoop() {
        if (!loopOk) return;
        active.loopState = active.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                         : active.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
    }

    readonly property bool present: active !== null
    readonly property bool playing: active?.isPlaying ?? false
    readonly property string title: active?.trackTitle ?? ""
    readonly property string artist: active?.trackArtist ?? ""
    readonly property string album: active?.trackAlbum ?? ""
    readonly property string remoteArtUrl: active?.trackArtUrl ?? ""
    // Local art path: file:// URLs as-is; http(s) art is cached once under
    // $XDG_CACHE_HOME/lumen/art (the colour extractor only reads local files).
    readonly property string artCacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/lumen/art"
    property string artUrl: ""
    onRemoteArtUrlChanged: fetchArt()
    Component.onCompleted: fetchArt()

    function fetchArt() {
        const u = remoteArtUrl;
        if (u === "" || u.startsWith("file://") || u.startsWith("/")) { artUrl = u; return; }
        if (!/^https?:\/\//.test(u)) { artUrl = ""; return; }
        const dest = artCacheDir + "/" + Qt.md5(u);
        artFetch.dest = dest;
        artFetch.command = ["sh", "-c", 'mkdir -p "$1" && { [ -s "$2" ] || curl -sfL --max-time 6 --max-filesize 8000000 -o "$2" "$3"; }',
                            "sh", artCacheDir, dest, u];
        artFetch.running = true;
    }
    Process {
        id: artFetch
        property string dest: ""
        onExited: code => root.artUrl = code === 0 ? "file://" + dest : root.remoteArtUrl
    }

    // Album palette → one vivid, readable tint for glows and the equalizer
    ColorQuantizer {
        id: quantizer
        source: root.artUrl.startsWith("file://") ? root.artUrl : ""
        depth: 2
        rescaleSize: 64
    }
    readonly property var palette: quantizer.colors ?? []
    readonly property color tint: {
        let best = null, score = -1;
        for (const c of palette) {
            const sc = c.hsvSaturation * c.hsvValue;
            if (sc > score) { score = sc; best = c; }
        }
        if (!best) return "transparent";
        // Keep it luminous enough to glow on dark glass
        return Qt.hsla(best.hslHue < 0 ? 0 : best.hslHue, Math.max(0.45, best.hslSaturation), Math.min(0.68, Math.max(0.52, best.hslLightness)), 1);
    }
    readonly property bool hasTint: palette.length > 0
    readonly property real length: active?.length ?? 0
    readonly property bool canSeek: (active?.canSeek ?? false) && (active?.positionSupported ?? false)

    Instantiator {
        model: Mpris.players
        delegate: Connections {
            required property var modelData
            target: modelData
            function onIsPlayingChanged() { if (modelData.isPlaying) root.lastPlaying = modelData; }
        }
    }

    function toggle() { if (active?.canTogglePlaying) active.togglePlaying(); }

    // ── sleep timer: the music stops by itself (15 → 30 → 60 min → off) ──
    property real sleepAt: 0
    property real sleepNow: Date.now()
    readonly property int sleepLeft: sleepAt > 0 ? Math.max(0, Math.ceil((sleepAt - sleepNow) / 60000)) : 0
    function sleepIn(min) { sleepAt = min > 0 ? Date.now() + min * 60000 : 0; sleepNow = Date.now(); }
    function sleepCycle() {
        const steps = [15, 30, 60, 0], cur = sleepLeft;
        const next = cur === 0 ? 15 : steps.find(s => s > cur) ?? 0;
        sleepIn(next);
        Island.system("bedtime", next ? "Music stops in " + next + " min" : "Sleep timer off", "");
    }
    Timer {
        interval: 20000; repeat: true; running: root.sleepAt > 0
        onTriggered: {
            root.sleepNow = Date.now();
            if (root.sleepNow < root.sleepAt) return;
            root.sleepAt = 0;
            for (const p of Mpris.players.values) if (p.isPlaying && p.canPause) p.pause();
            Island.system("bedtime", "Music stopped", "Sleep timer");
        }
    }
    // which way the songs are going: 1 next, -1 previous (SongText, Transport)
    property int heading: 1
    signal skipped(int way)
    onTitleChanged: headingBack.restart()
    Timer { id: headingBack; interval: 1500; onTriggered: root.heading = 1 }
    function next() { heading = 1; skipped(1); if (active?.canGoNext) active.next(); }
    function previous() { heading = -1; skipped(-1); if (active?.canGoPrevious) active.previous(); }
    function seekTo(fraction) { if (canSeek) active.position = fraction * length; }

    function formatTime(sec) {
        if (!isFinite(sec) || sec < 0) return "0:00";
        const m = Math.floor(sec / 60), s = Math.floor(sec % 60);
        return `${m}:${s < 10 ? "0" : ""}${s}`;
    }

    // the media keys (hypr/keybinds.lua): the player Lumen shows, not whichever one
    // playerctl saw last (a paused browser tab could take a key meant for your music)
    IpcHandler {
        target: "media"
        function toggle(): void { root.toggle(); }
        function next(): void { root.next(); }
        function previous(): void { root.previous(); }
        function stop(): void { if (root.active?.canControl) root.active.stop(); }
        function state(): string { return JSON.stringify({ player: root.playerName(root.active), title: root.title, playing: root.playing }); }
    }
}

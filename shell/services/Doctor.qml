pragma Singleton
// "How's my computer?": one look at the system (scripts/monitor.py doctor), when you
// ask Halo. It says what deserves it, each with a one-tap fix: the battery falling much
// faster than usual, a call it may not last, memory nearly full, heat, a full disk, a
// background service that failed, a program that crashed. Nothing runs by itself.
// The battery and memory answers in HaloExtras use the same look.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    property var last: null             // the latest look
    property var findings: []           // what's wrong right now: [{ id, card }]
    property bool replyNext: false      // someone is waiting for the answer
    function look() { if (!probe.running) probe.running = true; }
    function checkNow(reply) { replyNext = !!reply; look(); }
    Process {
        id: probe
        command: [Theme.lumenRoot + "/scripts/monitor.py", "doctor"]
        stdout: StdioCollector { onStreamFinished: { let d; try { d = JSON.parse(text); } catch (e) { return; } root.ingest(d); } }
    }

    // ── helpers ──
    readonly property var exempt: /^(kitty|foot|alacritty|wezterm.*|konsole|gnome-terminal.*|ptyxis|xterm|lumen|qs|quickshell|hyprland|xdg-desktop-portal.*|pipewire.*|wireplumber|ollama)$/i
    function bytes(b) { return b >= 1073741824 ? (b / 1073741824).toFixed(1) + " GB" : Math.round(b / 1048576) + " MB"; }
    function pct(cores, ncpu) { return Math.round(100 * cores / Math.max(1, ncpu)); }
    function about(g) {
        return [g.tabs > 1 ? "about " + g.tabs + " tabs" : "", bytes(g.mem) + " of memory",
                pct(g.cores, last?.ncpu ?? 8) + "% of the processor"].filter(x => x).join(" · ");
    }
    function closeApp(g) {
        return { label: "Close " + g.name, icon: "close", run: () => {
            Quickshell.execDetached([Theme.lumenRoot + "/scripts/monitor.py", "signal", String(g.pid), "TERM", "--tree"]);
            Halo.say({ key: "doctor:closed", icon: "check", title: g.name + " is closing", text: g.tabs > 1 ? "It'll offer to bring your tabs back next time." : "",
                       tone: "happy", level: "asked", duration: 3000, speak: false });
        } };
    }
    // Lumen's own caches — all re-made on demand (lyrics, thumbnails, album art,
    // Halo's web reads) — and the thumbnail cache apps share; says what it freed
    function cleanCaches() {
        cleaner.running = true;
    }
    Process {
        id: cleaner
        command: ["sh", "-c", 'c=${XDG_CACHE_HOME:-$HOME/.cache}; set -- "$c/lumen/lyrics" "$c/lumen/thumbs" "$c/lumen/art" "$c/lumen/web" "$c/thumbnails"; ' +
                  'before=$(du -sb "$@" 2>/dev/null | awk "{s+=\$1} END {print s+0}"); for d; do [ -d "$d" ] && find "$d" -mindepth 1 -delete; done; echo "$before"']
        stdout: StdioCollector { onStreamFinished: Island.system("cleaning_services", "Caches cleaned", root.bytes(parseInt(text) || 0) + " freed · they fill back in as needed") }
    }
    function askHalo(question) { return { label: "Ask " + Halo.name, icon: "auto_awesome", run: () => { Ai.show(); Ai.send(question); } }; }
    function powerSaver() {
        return Power.saver ? null : { label: "Battery saver", icon: "energy_savings_leaf", run: () => Power.saverOn() };
    }
    function found(id, card) {
        card.key = "doctor:" + id;
        card.tone = card.tone ?? "concerned";
        card.level = "asked";
        card.actions = (card.actions ?? []).filter(a => a);
        findings = findings.concat([{ id, card }]);
    }

    // ── a look ──
    function ingest(d) {
        last = d;
        findings = [];
        const onBattery = d.battery && Battery.available && !Battery.pluggedIn;
        const apps = (d.apps ?? []).filter(g => !exempt.test(g.name));
        const busiest = apps[0] ?? null;

        // the drain: much faster than usual
        if (onBattery && Battery.usualRate > 0 && Battery.ratePerHour > 1.6 * Battery.usualRate && Battery.forecastMin > 0 && Battery.forecastMin < 150)
            found("drain", {
                icon: "battery_alert",
                title: "The battery is draining faster than usual",
                text: "About " + Battery.forecastText + " left" + (busiest && busiest.cores > 0.3 ? " — " + busiest.name + " is the busiest (" + about(busiest) + ")." : "."),
                actions: [powerSaver(), { label: "Dim the screen", icon: "brightness_low", run: () => Brightness.set(Math.min(Brightness.value ?? 0.4, 0.35)) },
                          busiest && busiest.window && busiest.cores > 0.3 ? closeApp(busiest) : null]
            });

        // a call that may outlast the battery
        if (Meeting.live && onBattery && Battery.forecastMin > 0 && Battery.forecastMin < 25)
            found("call", { icon: "battery_alert", title: "Plug in soon — about " + Math.round(Battery.forecastMin) + " min left",
                            text: "Your call on " + Meeting.appName + " may outlast the battery.",
                            actions: [powerSaver()] });

        // memory nearly full
        const m = d.mem ?? {};
        const memLow = m.total > 0 && m.available / m.total < 0.10 && m.swapTotal > 0 && (m.swapTotal - m.swapFree) / m.swapTotal > 0.5;
        const memHeavy = [...(d.apps ?? [])].sort((a, b) => b.mem - a.mem)[0];
        if (memLow)
            found("memory", {
                icon: "memory", title: "Memory is nearly full — " + Math.round(100 * m.available / m.total) + "% free",
                text: memHeavy ? memHeavy.name + " holds " + bytes(memHeavy.mem) + (memHeavy.tabs > 1 ? " across about " + memHeavy.tabs + " tabs" : "") + ". Things may slow down." : "Things may slow down.",
                actions: [memHeavy && memHeavy.window && !exempt.test(memHeavy.name) ? closeApp(memHeavy) : null,
                          { label: "See what's using it", icon: "monitor_heart", run: () => Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-monitor", "processes"]) }]
            });

        // heat
        const hot = (d.temp ?? 0) >= 90;
        if (hot)
            found("heat", { icon: "device_thermostat", title: "Running hot — " + Math.round(d.temp) + " °C",
                            text: (busiest && busiest.cores > 0.5 ? busiest.name + " is the busiest. " : "") + "Battery saver cools it down; so does a hard, flat surface.",
                            actions: [powerSaver()] });

        // disk almost full
        const seen = {}, disks = (d.fs ?? []).filter(f => { const k = f.size + ":" + f.free; if (seen[k]) return false; seen[k] = true; return true; });
        // past 90 % used, or under 5 GB free, on / or /home
        const tight = disks.find(f => f.free < Math.max(5 * 1073741824, 0.10 * f.size));
        if (tight)
            found("disk", { icon: "hard_drive", title: "Disk " + Math.round(100 - 100 * tight.free / tight.size) + "% full — " + bytes(tight.free) + " left",
                            text: "On " + (tight.mount === "/" ? "the system drive" : tight.mount.replace(Quickshell.env("HOME"), "~")) + ". Updates and downloads may fail.",
                            actions: [{ label: "Clean caches", icon: "cleaning_services", run: () => root.cleanCaches() },
                                      askHalo("My disk is almost full (" + bytes(tight.free) + " left on " + tight.mount + "). What can I safely clean on Fedora? Give me the commands, safest first.")] });

        // a background service failed
        // (not crash-report helpers or one-off app launches: nothing to restart there)
        for (const u of (d.failed ?? []).filter(u => !/^(drkonqi-coredump-launcher|systemd-coredump|drkonqi-.*)@|^app-.*@[0-9a-f]{16,}\.service$/.test(u)))
            found("failed:" + u, { icon: "error", title: "A background service stopped: " + u.replace(/\.service$/, ""),
                                   text: "It failed and didn't come back by itself.",
                                   actions: [{ label: "Restart it", icon: "restart_alt", run: () => SystemMonitor.service(u, "restart") },
                                             askHalo("The user service " + u + " failed on my Fedora system. How do I find out why (journalctl) and fix it?")] });

        // something crashed since the last look
        for (const c of d.crashes ?? []) {
            const name = crashNames[c.exe] ?? (c.mine ? c.exe : "");
            if (!name) continue;
            const n = (crashCount[c.exe] = (crashCount[c.exe] ?? 0) + 1);
            found("crash:" + c.exe, {
                icon: "healing", title: name + (n > 1 ? " crashed again (" + n + " times today)" : " crashed"),
                text: (restarts.includes(c.exe) ? "It restarted by itself. " : "") + (n > 1 ? "If it keeps happening, an update usually fixes it." : ""),
                tone: "concerned",
                actions: [HaloExtras.units[c.exe] ? { label: "Restart it", icon: "restart_alt", run: () => HaloExtras.restartUnit(HaloExtras.units[c.exe], () => Halo.say({ key: "doctor:fixed", icon: "healing", title: name + " restarted", text: "", tone: "happy", level: "asked", duration: 3000, speak: false })) } : null,
                          askHalo(c.exe + " crashed " + n + " time(s) today with signal " + c.sig + " on Fedora (I can run coredumpctl). What usually causes this and how do I fix it?")]
            });
        }

        // "how's my computer?"
        if (replyNext) {
            replyNext = false;
            if (findings.length) for (const f of findings) Halo.say(f.card);
            else Halo.say({ key: "doctor:ok", icon: "verified", tone: "happy", level: "asked", title: "All good",
                            text: [Math.round(100 * (d.cpu ?? 0) / Math.max(1, d.ncpu)) + "% busy",
                                   m.total ? Math.round(100 * m.available / m.total) + "% memory free" : "",
                                   d.temp ? Math.round(d.temp) + " °C" : "",
                                   Battery.available ? (Battery.pluggedIn ? "charging · " + Math.round(Battery.percentage * 100) + "%" : (Battery.forecastText ? Battery.forecastText + " of battery left" : Math.round(Battery.percentage * 100) + "% battery")) : "",
                                   busiest && busiest.cores > 0.2 ? "busiest: " + busiest.name : ""].filter(x => x).join(" · ") });
        }
    }
    property var crashCount: ({})
    readonly property var crashNames: ({ wireplumber: "The audio service (WirePlumber)", pipewire: "Audio (PipeWire)", "pipewire-pulse": "Audio (PipeWire)",
                                         bluetoothd: "Bluetooth", NetworkManager: "Networking", Hyprland: "Hyprland", qs: "Lumen's shell", quickshell: "Lumen's shell",
                                         "xdg-desktop-portal": "The desktop portal", kwalletd6: "KWallet", hypridle: "The idle handler" })
    readonly property var restarts: ["wireplumber", "pipewire", "pipewire-pulse", "bluetoothd", "NetworkManager", "xdg-desktop-portal", "qs", "quickshell"]
    // A new day starts the crash count over
    Timer { interval: 3600000; repeat: true; running: true; property string day: ""
            onTriggered: { const k = new Date().toDateString(); if (day && day !== k) root.crashCount = ({}); day = k; } }

    IpcHandler {
        target: "doctor"
        function check(): void { root.checkNow(true); }
        function state(): string { return JSON.stringify({ findings: root.findings.map(f => f.card.title), last: root.last }); }
        // Dev only (LUMEN_DEV): feed a made-up look
        function feed(json: string): void { if (Quickshell.env("LUMEN_DEV") === "1") { try { root.ingest(JSON.parse(json)); } catch (e) {} } }
    }
}

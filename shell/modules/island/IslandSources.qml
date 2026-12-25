// Everything that can make the island speak, in one place.
// Watches services for *changes* (never initial values — Island.ready gates
// the first 2 s) and turns them into island events. Also hosts the IPC and
// global-shortcut entry points used by keybinds and scripts.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services
import qs.theme

Scope {
    id: root

    // ── Persistent state ──
    Binding { target: Island; property: "mediaPlaying"; value: Media.playing }
    Binding { target: Island; property: "mediaPresent"; value: Media.present }
    Binding {
        target: Island; property: "criticalBattery"
        value: Battery.available && !Battery.pluggedIn && Battery.percentage <= 0.05
    }

    // ── Memory running low: what's using it, before the system starts to crawl ──
    // Available under 10 % with swap over half full, two minutes running; then
    // at most once an hour. Programs are summed by name (34 browser helpers = one line).
    // With Halo's watchful doctor on (services/Doctor.qml), Halo says this instead.
    property int memLow: 0
    property real memWarned: 0
    Timer { interval: 60000; repeat: true; running: Persist.automates && !Doctor.enabled; onTriggered: if (!memProbe.running) memProbe.running = true }
    Process {
        id: memProbe
        command: ["sh", "-c", 'awk \'/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} /^SwapTotal:/{st=$2} /^SwapFree:/{sf=$2} END{print t, a, st, sf}\' /proc/meminfo; ps -u "$(id -u)" -o rss=,comm= | awk \'{m[$2]+=$1} END{for (k in m) print m[k], k}\' | sort -rn | head -3']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                const [t, a, st, sf] = (lines[0] ?? "").split(" ").map(Number);
                const low = t > 0 && a / t < 0.10 && st > 0 && (st - sf) / st > 0.5;
                root.memLow = low ? root.memLow + 1 : 0;
                if (root.memLow < 2 || Date.now() - root.memWarned < 3600000) return;
                root.memWarned = Date.now();
                const top = lines.slice(1).map(l => { const [kb, ...n] = l.trim().split(" "); return n.join(" ") + " " + (kb / 1048576).toFixed(1) + " GB"; });
                Island.device("memory-low", {
                    icon: "memory", badge: "",
                    title: "Memory is running low — " + Math.round(100 * a / t) + "% free",
                    detail: "Most used: " + top.join(" · "),
                    actions: [{ icon: "monitor_heart", label: "See what's using it", cmd: [Theme.lumenRoot + "/bin/lumen-monitor", "processes"] }]
                });
            }
        }
    }
    // App history for Lumen Monitor: CPU and GPU time per app, every 5 minutes (a /proc read)
    Timer {
        interval: 300000; repeat: true; triggeredOnStart: true; running: Persist.automates
        onTriggered: Quickshell.execDetached([Theme.lumenRoot + "/scripts/monitor.py", "usage-snap"])
    }
    // The NVIDIA GPU stuck awake is watched by Power (it speaks for itself)
    readonly property bool _dgpuWatch: Power.dgpuStuck || true
    // Background services start when first named. A list names every one: an
    // "a || b || c" chain stopped at the first true value, so the ones after
    // it (theme by time of day, session restore, touchpad gestures, the
    // lumen.toml watcher…) never started.
    readonly property var _services: [Brief, Halo, Doctor, Accounts, Pip, Alarms, ThemeSchedule, LowPower,
                                      SnapLayouts, SessionSaver, Captions, TouchGestures, ConfigFile, ClosedWindows, PointerGestures, AiLimits, Study, MusicApp, FindMy]

    // ── Now playing: announce briefly on play/track change, then back to the
    //    clock (which shows an equalizer while music plays) ──
    property string lastAnnounced: ""
    function announceTrack() {
        if (!Media.playing || !Media.title) return;
        const key = Media.title + "\u0000" + Media.artist;
        if (key === root.lastAnnounced) return;
        root.lastAnnounced = key;
        Island.push({ kind: "nowPlaying", priority: Island.priority.nowPlaying, duration: 4000,
                      data: { title: Media.title } });
    }
    Timer { id: trackSettle; interval: 400; onTriggered: root.announceTrack() }   // metadata arrives in pieces
    Connections {
        target: Media
        function onTitleChanged() { trackSettle.restart(); }
        function onPlayingChanged() {
            if (Media.playing) trackSettle.restart();
            else root.lastAnnounced = "";   // resuming later announces again
        }
    }

    // ── Volume / mute (PipeWire events) ──
    function volumeIcon() {
        if (Audio.muted || Audio.volume <= 0.001) return "volume_off";
        return Audio.volume < 0.34 ? "volume_mute" : Audio.volume < 0.67 ? "volume_down" : "volume_up";
    }
    property string lastSink: ""
    Connections {
        target: Audio
        function onVolumeChanged() { Island.osd("volume", root.volumeIcon(), Audio.muted ? 0 : Audio.volume); if (Island.ready) Sounds.play("volume"); }
        function onMutedChanged() { Island.osd("volume", root.volumeIcon(), Audio.muted ? 0 : Audio.volume); }
        function onMicMutedChanged() {
            Island.osd("mic", Audio.micMuted ? "mic_off" : "mic", -1, Audio.micMuted ? "Microphone off" : "Microphone on");
        }
        function onDeviceNameChanged() {
            if (Audio.deviceName && root.lastSink && Audio.deviceName !== root.lastSink)
                Island.osd("volume", root.volumeIcon(), Audio.volume, Audio.deviceName);
            root.lastSink = Audio.deviceName;
        }
    }

    // ── Brightness (only user-initiated changes; hypridle dimming stays silent) ──
    Connections {
        target: Brightness
        function onChangedByUser() {
            Island.push({ kind: "osd", key: "osd", priority: Island.priority.osd, duration: 1200, force: true,
                          data: Brightness.extraDim < 100
                                ? { channel: "brightness", icon: "brightness_4", value: Brightness.extraDim / 100, label: "Extra dim" }
                                : { channel: "brightness", icon: Brightness.value > 0.5 ? "brightness_high" : "brightness_low",
                                    value: Brightness.value, label: "" } });
        }
    }

    // ── Workspace switches (debounced: rapid switching shows nothing) ──
    property int pendingWs: 0
    Timer {
        id: wsDebounce
        interval: 150
        onTriggered: {
            const ws = Hyprland.focusedWorkspace;
            if (!ws || ws.id !== root.pendingWs || ws.id <= 0 || !Persist.data.islandWorkspace) return;
            const label = (ws.name && ws.name !== String(ws.id)) ? ws.name : `Workspace ${ws.id}`;
            Island.push({ kind: "workspace", priority: Island.priority.workspace, duration: 800,
                          data: { id: ws.id, label } });
        }
    }
    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            root.pendingWs = Hyprland.focusedWorkspace?.id ?? 0;
            wsDebounce.restart();
        }
    }

    // ── System events ──
    Connections {
        target: Battery
        function onPluggedInChanged() {
            if (!Battery.available) return;
            if (Battery.pluggedIn) Island.system("battery_charging_full", "Charging", Math.round(Battery.percentage * 100) + "%", "success");
            if (Island.ready) Sounds.play(Battery.pluggedIn ? "power" : "unplug");
            else Island.system("battery_full", "On battery", Battery.formatDuration(Battery.timeToEmpty) || (Math.round(Battery.percentage * 100) + "%"));
            Island.criticalDismissed = false;
        }
        function onLowChanged() {
            if (Battery.low) { Island.system("battery_2_bar", "Battery low", Math.round(Battery.percentage * 100) + "% remaining", "warning"); Sounds.play("warning", Battery.critical); }
        }
        // 5 %: sleep in a minute unless you plug in or say not now — open work
        // survives in memory, instead of the battery dying under it
        function onPercentageChanged() {
            const nearlyOut = Battery.available && !Battery.pluggedIn && Battery.percentage <= 0.05;
            if (nearlyOut && !sleepSoon.running && !root.sleepDeclined && Persist.automates) {
                sleepSoon.left = 60;
                sleepSoon.start();
                Sounds.play("warning", true);
                root.sleepCard();
            }
        }
    }
    property bool sleepDeclined: false
    Connections { target: Battery; function onPluggedInChanged() { if (Battery.pluggedIn) { sleepSoon.stop(); root.sleepDeclined = false; } } }
    function sleepCard() {
        Island.push({ kind: "halo", key: "halo:sleepsoon", priority: Island.priority.notification, duration: 61000, force: true,
                      data: { key: "sleepsoon", icon: "battery_alert", title: "Battery " + Math.round(Battery.percentage * 100) + "% — sleeping in " + sleepSoon.left + " s",
                              text: "To keep your work safe. Plug in to stay awake.", level: "urgent", tone: "concerned", duration: 61000,
                              actions: [{ label: "Not now", icon: "close", run: () => { sleepSoon.stop(); root.sleepDeclined = true; } }] } });
    }
    Timer {
        id: sleepSoon
        property int left: 60
        interval: 1000; repeat: true
        onTriggered: {
            if (Battery.pluggedIn) { stop(); return; }
            left -= 1;
            if (left % 15 === 0 && left > 0) root.sleepCard();
            if (left <= 0) { stop(); Quickshell.execDetached(["systemctl", "suspend"]); }
        }
    }

    property var knownBt: ({})
    Connections {
        target: Bluetooth
        function onConnectedDevicesChanged() {
            const now = {};
            for (const d of Bluetooth.connectedDevices) {
                now[d.address] = d.name;
                if (!root.knownBt[d.address]) {
                    const detail = d.batteryAvailable ? Math.round(d.battery * 100) + "% battery" : "Connected";
                    if (root.firstTime("bt:" + d.address))
                        Island.device("bt:" + d.address, { icon: Bluetooth.glyph(d.icon ?? ""), title: d.name || "Bluetooth device", badge: "New",
                                      detail: "Paired over Bluetooth · " + detail, actions: [] });
                    else Island.system(Bluetooth.glyph(d.icon ?? ""), d.name || "Bluetooth device", detail);
                    if (Island.ready) Sounds.play("plug");
                }
            }
            for (const addr in root.knownBt)
                if (!now[addr]) { Island.system("bluetooth_disabled", root.knownBt[addr] || "Bluetooth device", "Disconnected"); if (Island.ready) Sounds.play("unplug"); }
            root.knownBt = now;
        }
    }

    Connections {
        target: Network
        function onSsidChanged() {
            if (Network.ssid) Island.system("wifi", Network.ssid, "Connected");
            else if (Network.wifiEnabled) Island.system("wifi_off", "Wi-Fi", "Disconnected", "warning");
        }
    }

    // ── Devices ─────────────────────────────────────────────────────────────
    // A device this computer has never seen gets a card with a "New" badge;
    // drives and displays always get one (there's something to do with them).
    // Everything else — your usual mouse, the dock — is a quiet one-line pill.
    function firstTime(id) {
        if (!id) return false;
        const seen = Persist.data.seenDevices ?? [];
        if (seen.includes(id)) return false;
        if (Persist.automates) Persist.data.seenDevices = seen.concat([id]).slice(-300);
        return true;
    }

    // What a USB device is, from its interface classes (cc:ss:pp per interface)
    function usbKind(e) {
        const ifs = e.ID_USB_INTERFACES ?? "";
        const has = re => re.test(ifs);
        if (has(/:09/)) return null;                               // hubs (and docks' hubs)
        if (has(/:e0/)) return null;                               // internal Bluetooth radios
        if (has(/:0e/)) return { icon: "videocam", what: "Camera" };
        if (has(/:08/)) return { icon: "hard_drive", what: "Drive", drive: true };
        if (has(/:06/) || has(/:ff4201/)) return { icon: "smartphone", what: "Phone or camera" };
        if (has(/:030101/)) return { icon: "keyboard", what: "Keyboard" };        // HID boot keyboard
        if (has(/:030102/)) return { icon: "mouse", what: "Mouse" };
        if (has(/:01/)) return { icon: "headphones", what: "Audio device" };
        if (has(/:03/)) return /game|pad|xbox|controller|joy/i.test(e.ID_MODEL ?? "")
                              ? { icon: "sports_esports", what: "Game controller" } : { icon: "keyboard", what: "Input device" };
        if (has(/:07/)) return { icon: "print", what: "Printer" };
        if (has(/:02|:0a/)) return { icon: "lan", what: "Network adapter" };
        return { icon: "usb", what: "USB device" };
    }
    function usbName(e) {
        let vendor = (e.ID_VENDOR_FROM_DATABASE || e.ID_VENDOR || "").replace(/_/g, " ");
        for (let k = 0; k < 3; k++)           // "Sonix Technology Co., Ltd." → "Sonix"
            vendor = vendor.replace(/[,.]?\s+(Inc|Corp|Corporation|Ltd|Co|Company|Technology|Technologies|Electronics|International|Semiconductor|Microelectronics)\.?,?\s*$/i, "").trim();
        const model = (e.ID_MODEL_FROM_DATABASE || e.ID_MODEL || "").replace(/_/g, " ").replace(/\s+/g, " ").trim();
        if (!model) return vendor || "USB device";
        return model.toLowerCase().startsWith(vendor.toLowerCase()) || !vendor ? model : vendor + " " + model;
    }

    property var usbSeen: ({})          // DEVPATH → { name, kind } (removal events carry no names)
    function onUsb(e) {
        if (e.ACTION === "add") {
            const k = usbKind(e);
            if (!k) return;
            const name = usbName(e);
            const m = Object.assign({}, usbSeen); m[e.DEVPATH] = { name, kind: k }; usbSeen = m;
            if (k.drive) return;                          // the drive's partition brings its own card
            const id = "usb:" + (e.ID_VENDOR_ID ?? "") + ":" + (e.ID_MODEL_ID ?? "") + ":" + (e.ID_SERIAL_SHORT ?? "");
            if (firstTime(id)) Island.device(id, { icon: k.icon, title: name, detail: k.what + " · connected by USB", actions: [] });
            else Island.system(k.icon, name, "Connected");
            if (Island.ready) Sounds.play("plug");
        } else if (e.ACTION === "remove") {
            const d = usbSeen[e.DEVPATH];
            if (!d) return;
            const m = Object.assign({}, usbSeen); delete m[e.DEVPATH]; usbSeen = m;
            Island.system(d.kind.drive ? "eject" : d.kind.icon, d.name, d.kind.drive ? "Removed" : "Disconnected");
            if (Island.ready) Sounds.play("unplug");
        }
    }

    function fmtSize(bytes) {
        if (!(bytes > 0)) return "";
        const u = ["B", "KB", "MB", "GB", "TB"]; let i = 0;
        while (bytes >= 1000 && i < u.length - 1) { bytes /= 1000; i++; }
        return (bytes >= 100 || i === 0 ? Math.round(bytes) : bytes.toFixed(1)) + " " + u[i];
    }
    function onBlock(e) {
        if (e.ACTION !== "add" || e.ID_FS_USAGE !== "filesystem") return;
        const removable = e.ID_BUS === "usb" || /usb/.test(e.ID_PATH ?? "") || /^\/dev\/mmcblk/.test(e.DEVNAME ?? "");
        if (!removable) return;
        const sd = /^\/dev\/mmcblk/.test(e.DEVNAME ?? "");
        const label = e.ID_FS_LABEL_ENC ? e.ID_FS_LABEL_ENC.replace(/\\x20/g, " ") : (e.ID_FS_LABEL || "");
        const model = (e.ID_MODEL || "").replace(/_/g, " ");
        const size = fmtSize(Number(e.ID_PART_ENTRY_SIZE ?? 0) * 512);
        const id = "drive:" + (e.ID_FS_UUID || e.ID_SERIAL || e.DEVNAME);
        const scripts = Theme.lumenRoot + "/scripts/drive.sh";
        Island.device(id, {
            icon: sd ? "sd_card" : "hard_drive",
            title: label || model || (sd ? "SD card" : "USB drive"),
            badge: "",
            detail: [sd ? "SD card" : "USB drive", size, (e.ID_FS_TYPE || "").toUpperCase()].filter(x => x).join(" · "),
            actions: [{ icon: "folder_open", label: "Open", cmd: [scripts, "open", e.DEVNAME] },
                      { icon: "eject", label: "Eject", cmd: [scripts, "eject", e.DEVNAME] }]
                .concat(backupFor(e)).sort((a, b) => (b.lead ? 1 : 0) - (a.lead ? 1 : 0))
        });
    }
    // Your backup drive (Settings → Backup & recovery): offer "Back up", and
    // lead with it when the last backup is over a week old
    // Back after a crash (scripts/shell-supervisor.sh left a note): say so once
    FileView {
        id: restartNote
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-shell-restarted"
        printErrors: false
        onLoaded: {
            const f = text().trim().split(/\s+/);
            if (!f[0]) return;
            Island.push({ kind: "halo", key: "halo:restarted", priority: Island.priority.system, duration: 8000, force: true,
                          data: { key: "restarted", icon: "restart_alt", title: "Lumen restarted", level: "asked", duration: 8000, speak: false,
                                  text: "The shell stopped unexpectedly (status " + (f[1] ?? "?") + ") and came back. If it keeps happening: lumen doctor" } });
            Quickshell.execDetached(["rm", "-f", path]);
        }
    }
    FileView { id: backupConf; path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lumen/backup.json"; watchChanges: true; onFileChanged: reload(); printErrors: false }
    function backupFor(e) {
        let c; try { c = JSON.parse(backupConf.text()); } catch (err) { return []; }
        if (!c?.destUuid || c.destUuid !== e.ID_FS_UUID) return [];
        const due = !c.last?.time || Date.now() / 1000 - c.last.time > 7 * 86400;
        return [{ icon: "backup", label: due ? "Back up now" : "Back up", lead: due, cmd: [Theme.lumenRoot + "/scripts/backup.sh", "run-on", e.DEVNAME] }];
    }

    // One long-running udev listener per subsystem (event-driven, no polling);
    // only whole USB devices, and block devices that carry a file system
    component UdevWatch: Process {
        id: w
        property var subsystem
        signal event(var e)
        property var ev: ({})
        running: true
        // Run udevadm directly (no sh/sed pipeline) and tie it to the shell's
        // life with pdeathsig: a pipeline's inner processes used to survive
        // shell restarts and pile up by the hundreds.
        command: ["setpriv", "--pdeathsig", "TERM", "udevadm", "monitor", "--udev", "--subsystem-match=" + subsystem, "--property"]
        // udev ends each event with a blank line: split on that, one event per chunk
        stdout: SplitParser {
            splitMarker: "\n\n"
            onRead: chunk => {
                const e = {};
                for (const line of chunk.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0) e[line.slice(0, i)] = line.slice(i + 1);
                }
                if (e.ACTION) w.event(e);
            }
        }
    }
    UdevWatch { subsystem: "usb/usb_device"; onEvent: e => root.onUsb(e) }
    // A screen plugged into a GPU Hyprland isn't using (the HDMI port on the
    // NVIDIA card, left out at login when nothing was on it — bin/lumen-session):
    // it can't light up until you log in again, so say so.
    UdevWatch { subsystem: "drm"; onEvent: e => { if (e.HOTPLUG === "1" && e.DEVNAME) { unusedScreen.card = e.DEVNAME; unusedScreen.running = true; } } }
    Process {
        id: unusedScreen
        property string card: ""
        command: ["sh", "-c", 'case ":$AQ_DRM_DEVICES:" in *":$1:"*) exit 1 ;; esac; for c in /sys/class/drm/"${1##*/}"-*/status; do [ "$(cat "$c")" = connected ] && exit 0; done; exit 1', "sh", card]
        onExited: code => { if (code === 0) Halo.say({ key: "screen-unused", icon: "connected_tv", title: "Screen connected",
                              text: "That port is on the NVIDIA GPU, which Lumen left asleep because nothing was plugged into it at login. Log out and back in to use this screen.",
                              level: "important", duration: 20000, speak: false }); }
    }

    // Devices already plugged in when the shell starts: remember their names
    // (so unplugging them is announced too) and mark them as seen, silently.
    Process {
        id: usbAtStart
        running: true
        command: ["sh", "-c", 'for d in /sys/bus/usb/devices/*; do [ -f "$d/idVendor" ] && udevadm info -q property -p "$d" && echo --; done 2>/dev/null']
        property var ev: ({})
        stdout: SplitParser {
            onRead: line => {
                const p = usbAtStart;
                if (line !== "--") { const i = line.indexOf("="); if (i > 0) p.ev[line.slice(0, i)] = line.slice(i + 1); return; }
                const e = p.ev; p.ev = {};
                const k = e.DEVPATH ? root.usbKind(e) : null;
                if (!k) return;
                const m = Object.assign({}, root.usbSeen); m[e.DEVPATH] = { name: root.usbName(e), kind: k }; root.usbSeen = m;
                root.firstTime("usb:" + (e.ID_VENDOR_ID ?? "") + ":" + (e.ID_MODEL_ID ?? "") + ":" + (e.ID_SERIAL_SHORT ?? ""));
            }
        }
    }
    UdevWatch { subsystem: "block"; onEvent: e => root.onBlock(e) }

    // Displays: Hyprland reports outputs as they come and go
    Connections {
        target: Hyprland
        function onRawEvent(ev) { root.onMonitor(ev); }
    }
    // "Dell Inc. DELL U2723QE 7X2KHK3 (HDMI-A-1)" → "Dell U2723QE"
    function displayName(desc) {
        let words = desc.replace(/\s*\(.*\)$/, "").split(/\s+/).filter(w => w);
        const last = words[words.length - 1] ?? "";
        if (words.length > 2 && (/^0x/i.test(last) || /\d/.test(last) && /[A-Z]/i.test(last) && last === last.toUpperCase() && last.length >= 6)) words.pop();
        words = words.filter(w => !/^(Inc\.?|Corp\.?|Corporation|Co\.?|Ltd\.?|Electronics|Electric|Company|Technology)$/i.test(w));
        if (words.length > 1 && words[1].toLowerCase() === words[0].toLowerCase()) words.splice(1, 1);
        return words.join(" ");
    }
    function onMonitor(ev) {
        {
            if (ev.name !== "monitoraddedv2" && ev.name !== "monitorremovedv2") return;
            const parts = ev.data.split(",");
            const name = parts[1] ?? "", desc = parts.slice(2).join(",").trim();
            if (/^(HEADLESS|LUMENTEST|WAYLAND|X11)/.test(name)) return;       // virtual outputs, test sessions
            const title = root.displayName(desc) || name;
            if (ev.name === "monitorremovedv2") { Island.system("desktop_access_disabled", title || "Display", "Disconnected"); return; }
            const id = "display:" + (desc || name);
            Island.device(id, {
                icon: /^eDP|^LVDS|^DSI/.test(name) ? "laptop" : "desktop_windows",
                title: title || "Display",
                badge: "",
                detail: "Display connected · " + name,
                actions: [{ icon: "tune", label: "Arrange", page: "display" }]
            });
            if (Island.ready) Sounds.play("plug");
        }
    }

    // Dev only (LUMEN_DEV): `ipc call deviceTest usb|kbd|drive|display` replays a fake udev/Hyprland event
    // Dev only: cards that need a chat app or an empty battery to appear
    IpcHandler {
        target: "islandTest"
        enabled: Quickshell.env("LUMEN_DEV") === "1"
        function message(kind: string): void {
            Island.push({ kind: "message", key: "test", priority: Island.priority.notification, duration: 5000,
                          data: { key: "test", provider: "", title: "Riya", isGroup: false, avatar: "", text: "Table's booked for eight, see you there", unread: 2, kind, video: false, others: 1 } });
        }
        function critical(on: bool): void { Island.criticalDismissed = false; Island.criticalBattery = on; }
        function warn(title: string, detail: string): void { Island.notice("warning", title, detail, "warning"); }
        function glance(title: string, detail: string): void { Island.system("wifi", title, detail); }
        function workspace(): void { Island.push({ kind: "workspace", priority: Island.priority.workspace, duration: 1500, data: { label: "3" } }); }
        function halo(tone: string): void {
            Island.push({ kind: "halo", key: "halo:test", priority: Island.priority.notification, duration: 6000,
                          data: { key: "test", icon: "battery_alert", title: "Chromium is using a lot of battery", text: "It has kept a core busy for ten minutes.", tone,
                                  actions: [{ label: "Close it", icon: "close" }, { label: "Battery saver", icon: "battery_saver" }, { label: "Not now", icon: "" }] } });
        }
    }
    IpcHandler {
        target: "deviceTest"
        enabled: Quickshell.env("LUMEN_DEV") === "1"
        function usb(): void { root.onUsb({ ACTION: "add", DEVPATH: "/t/1", ID_USB_INTERFACES: ":010100:010200:030000:", ID_VENDOR_FROM_DATABASE: "Sony Corp.", ID_MODEL: "WH-1000XM5", ID_VENDOR_ID: "054c", ID_MODEL_ID: "0" + Date.now() % 1000 }); }
        function kbd(): void { root.onUsb({ ACTION: "add", DEVPATH: "/t/2", ID_USB_INTERFACES: ":030101:030000:", ID_VENDOR_FROM_DATABASE: "Keychron", ID_MODEL: "K2", ID_VENDOR_ID: "3434", ID_MODEL_ID: "0210" }); }
        function unplug(): void { root.onUsb({ ACTION: "remove", DEVPATH: "/t/2" }); }
        function known(): string { return JSON.stringify(Object.values(root.usbSeen).map(d => d.name + " (" + d.kind.what + ")")); }
        function drive(): void { root.onBlock({ ACTION: "add", ID_FS_USAGE: "filesystem", ID_BUS: "usb", DEVNAME: "/dev/sdz1", ID_FS_LABEL: "BACKUP", ID_FS_TYPE: "exfat", ID_PART_ENTRY_SIZE: "124735488", ID_FS_UUID: "t" + Date.now() }); }
        function display(): void { root.onMonitor({ name: "monitoraddedv2", data: "3,HDMI-A-1,Dell Inc. DELL U2723QE 7X2KHK3 (HDMI-A-1)" }); }
    }

    // ── Lumen Link ──
    // Referencing the service creates it at startup, so phone events (linked,
    // battery low, file received) reach the island. Announcing is in Link.qml.
    readonly property bool linkReady: Link.available
    // ── end Lumen Link ──

    // ── Laptop keys ──
    // Creates HwKeys at startup (its IPC target "keys", and the island pills
    // for power-mode and airplane changes made by the firmware).
    readonly property bool hwKeysReady: HwKeys.touchpadOn
    // ── end Laptop keys ──

    // ── Entry points ──
    GlobalShortcut {
        appid: "lumen"
        name: "island"
        description: "Expand the island (media controls)"
        onPressed: Island.togglePinned()
    }

    IpcHandler {
        target: "brightness"
        function up(): void { Brightness.up(); }
        function down(): void { Brightness.down(); }
        // the picture dimmed below the backlight's lowest: 100 = off … 25
        function extraDim(percent: int): void { Brightness.setExtraDim(percent); }
        function extraDimLevel(): int { return Brightness.extraDim; }
    }

    IpcHandler {
        target: "island"
        function toggle(): void { Island.togglePinned(); }
        function pin(): void { Island.pinned = true; }
        function unpin(): void { Island.pinned = false; }
        // "Now" timeline: the last hour (Shift+scroll on the island)
        function timeline(): void { Island.toggleTimeline(); }
        // Debug: current decision state as JSON
        function state(): string {
            return JSON.stringify({ variant: Island.variant, kind: Island.kind, pinned: Island.pinned,
                                    hovered: Island.hovered, pointerInside: Island.pointerInside,
                                    queue: Island.queue.map(e => e.key), media: Media.title, playing: Island.mediaPlaying,
                                    present: Island.mediaPresent, context: Context.kind, project: Context.projectDir });
        }
        function dismiss(): void { Island.dismiss(); }
        function screenshot(path: string): void {
            Sounds.play("shutter");
            Island.push({ kind: "screenshot", priority: Island.priority.screenshot, duration: 5000,
                          queueable: true, force: true, data: { path } });
        }
        function recording(active: bool): void {
            if (active && !Island.recording) { Island.recordingSince = new Date(); Island.recordingPaused = false; Island.recordingPausedTotal = 0; }
            Island.recording = active;
        }
        function recordingPaused(paused: bool): void {
            if (paused && !Island.recordingPaused) Island.recordingPausedAt = Date.now();
            if (!paused && Island.recordingPaused) Island.recordingPausedTotal += Date.now() - Island.recordingPausedAt;
            Island.recordingPaused = paused;
        }
        function recordingSaved(path: string): void {
            Island.recording = false;
            Island.push({ kind: "system", key: "rec-saved", priority: Island.priority.system, duration: 2500,
                          queueable: true, force: true,
                          data: { icon: "videocam", title: "Recording saved", detail: path.split("/").pop(), tone: "normal", path } });
        }
        // Progress from scripts (`lumen progress`, `lumen run`): value 0–100, -1 unknown
        function progress(id: string, title: string, value: real, detail: string): void {
            Island.progress(id, "", title, value, detail);
        }
        function progressDone(id: string, title: string, ok: bool, detail: string): void {
            Island.push({ kind: "system", key: "progress:" + id, priority: Island.priority.system, duration: 3500,
                          queueable: true, force: true,
                          data: { icon: ok ? "task_alt" : "error", title, detail, tone: ok ? "success" : "error" } });
            Sounds.play(ok ? "done" : "warning");
        }
        // For scripts and testing: qs -p … ipc call island event <icon> <title> <detail>
        // Same rule as everywhere: a failure is a card, a confirmation a glance
        function event(icon: string, title: string, detail: string): void {
            if (/^(error|warning|.*_alert|sync_problem)$/.test(icon)) Island.notice(icon, title, detail, "error");
            else Island.system(icon, title, detail);
        }
        function notify(app: string, title: string, body: string): void {
            Island.push({ kind: "notification", key: "notif:" + title, priority: Island.priority.notification,
                          duration: 4000, queueable: true, force: true,
                          data: { appName: app, appIcon: "", summary: title, body } });
        }
    }

    // A recorder may already be running when the shell (re)starts
    Process {
        running: true
        command: ["pgrep", "-x", "wf-recorder"]
        onExited: code => { if (code === 0) Island.recording = true; }
    }
}

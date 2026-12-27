pragma Singleton
// Lumen Link — your phone and this computer, through KDE Connect
// (scripts/link.sh; the daemon does all the networking).
//   status    devices, battery, how they're connected (Wi-Fi, USB, Bluetooth)
//   events    the daemon's signals, live: a phone appearing or leaving,
//             battery changes, files received — announced in the island
//   doctor    why a phone isn't found, and the fixes (Settings → Phone)
//   actions   ring, ping, send files / text / links / clipboard / a screenshot
// Only the main shell announces events (Persist.automates); every view reads.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    property bool available: false
    property var devices: []
    property var backends: ({})          // { lan: bool, bluetooth: bool }
    property var custom: []              // addresses KDE Connect contacts directly
    property string tether: ""           // a phone's USB tethering interface, if any
    readonly property var paired: devices.filter(d => d.paired)
    readonly property var phone: paired.find(d => d.reachable) ?? paired[0] ?? null
    readonly property bool connected: !!phone && phone.reachable
    readonly property var pending: devices.filter(d => !d.paired && d.reachable)
    property bool watching: false        // a view that shows devices is open

    readonly property string script: Theme.lumenRoot + "/scripts/link.sh"
    function viaLabel(v) { return ({ wifi: "Wi-Fi", usb: "USB", bluetooth: "Bluetooth" })[v] ?? ""; }
    function viaIcon(v) { return ({ wifi: "wifi", usb: "usb", bluetooth: "bluetooth" })[v] ?? "link_off"; }

    // ── status ──
    function refresh() { if (!probe.running) probe.running = true; }
    Process {
        id: probe
        command: [root.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.mock) return;
                try {
                    const d = JSON.parse(text);
                    root.available = d.available;
                    root.devices = d.devices ?? [];
                    root.backends = d.backends ?? {};
                    root.custom = d.custom ?? [];
                    root.tether = d.tether ?? "";
                } catch (e) {}
            }
        }
    }
    Timer { interval: root.watching ? 6000 : 120000; running: !root.mock; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
    Timer { id: refreshSoon; interval: 1200; onTriggered: root.refresh() }

    // ── away from home ──
    // With the phone on the same Tailscale network, KDE Connect reaches it from
    // anywhere: link.sh gives it the phone's address there, once
    property var tailnet: ({ on: false, phones: [] })
    Process {
        id: tailProc
        command: [root.script, "tailnet"]
        stdout: StdioCollector { onStreamFinished: { try { root.tailnet = JSON.parse(text); } catch (e) {} } }
    }
    Timer { interval: root.watching ? 15000 : 300000; running: root.available && !root.mock && (root.watching || Persist.automates); repeat: true; triggeredOnStart: true; onTriggered: tailProc.running = true }

    // When it was last here (Settings → Find my devices)
    onConnectedChanged: if (Persist.automates && !mock) Persist.data.phoneSeen = Date.now()

    // ── the phone as a mouse and keyboard ("Remote input" in its app) ──
    property string remoteInput: ""         // ready | off | nouinput
    function setRemoteInput(on) { remoteProc.exec([Theme.lumenRoot + "/scripts/remote-input.py", on ? "setup" : "remove"]); }
    function lookRemoteInput() { if (!remoteProc.running) remoteProc.exec([Theme.lumenRoot + "/scripts/remote-input.py", "status"]); }
    Process { id: remoteProc; stdout: StdioCollector { onStreamFinished: root.remoteInput = text.trim() } }

    // ── doctor ──
    property var doctor: null
    property bool diagnosing: false
    function diagnose() { diagnosing = true; if (!doctorProc.running) doctorProc.running = true; }
    Process {
        id: doctorProc
        command: [root.script, "doctor"]
        stdout: StdioCollector { onStreamFinished: { try { root.doctor = JSON.parse(text); } catch (e) {} root.diagnosing = false; } }
    }

    // ── actions ──
    function nameOf(id) { return devices.find(d => d.id === id)?.name ?? "your phone"; }
    // Every action reports how it went: it used to be fire-and-forget, so
    // "Ringing…" and "Clipboard sent" showed even when the phone was out of
    // reach. failTitle: what the island says if it fails ("" = stay quiet, for
    // actions you can cancel, like picking files); ok(): runs on success.
    function run(args, failTitle, ok) {
        if (mock) { if (ok) ok(); return; }
        actionComp.createObject(root, { command: [script].concat(args), failTitle: failTitle ?? "", ok: ok ?? null }).running = true;
    }
    Component {
        id: actionComp
        Process {
            property string failTitle: ""
            property var ok: null
            onExited: code => {
                if (code === 0) { if (ok) ok(); }
                else if (failTitle) Island.system("phonelink_erase", failTitle, "Is the phone nearby, with KDE Connect open?", "error");
                destroy();
            }
        }
    }
    function ring(id) { const n = nameOf(id ?? phone?.id); run(["ring", id ?? phone?.id], "Couldn't ring " + n, () => Island.system("phone_in_talk", "Ringing " + n, "")); }
    function ping(id) { run(["ping", id ?? phone?.id], "Couldn't reach " + nameOf(id ?? phone?.id)); }
    function sendClipboard(id) { const n = nameOf(id ?? phone?.id); run(["send-clipboard", id ?? phone?.id], "Clipboard not sent", () => Island.system("content_paste_go", "Clipboard sent", n)); }
    function sendFiles(paths, id) {
        const to = id ?? phone?.id;
        if (!to || !paths?.length) return;
        run(["share", to].concat(paths), "Couldn't send to " + nameOf(to));
        Island.system("send_to_mobile", paths.length === 1 ? "Sending " + paths[0].replace(/.*\//, "") : "Sending " + paths.length + " files", "to " + nameOf(to));
    }
    function sendText(text, id) {
        const to = id ?? phone?.id;
        if (!to || !text) return;
        const link = /^https?:/.test(text.trim()), n = nameOf(to);
        run([/^https?:\/\//.test(text.trim()) ? "share" : "text", to, text.trim()], (link ? "Link" : "Text") + " not sent to " + n,
            () => Island.system(link ? "link" : "sms", link ? "Link sent" : "Text sent", n));
    }
    // A notification on the phone, quietly (no island echo): reminders and alerts from other services
    function notify(text, id) {
        const to = id ?? (connected ? phone?.id : null);
        if (!to || !text) return false;
        run(["notify", to, text], "");    // background: no island noise when the phone is away
        return true;
    }
    function browse(id) { const n = nameOf(id ?? phone?.id); Island.system("folder_open", "Opening " + n + "'s files", ""); run(["browse", id ?? phone?.id], "Couldn't open its files"); }

    // ── what plays on the phone (asked only while someone looks) ──
    property var media: null            // { player, playing, title, artist }
    property bool lookingAtMedia: false
    Timer { running: root.lookingAtMedia && root.connected && !root.mock; interval: 3000; repeat: true; triggeredOnStart: true; onTriggered: if (!mediaProc.running) mediaProc.running = true }
    Process { id: mediaProc; command: [root.script, "media", root.phone?.id ?? ""]
              stdout: StdioCollector { onStreamFinished: { try { root.media = JSON.parse(text); } catch (e) { root.media = null; } } } }
    function mediaDo(what) {
        run(["media", phone?.id, what], "Couldn't reach " + nameOf(phone?.id));
        if (what === "PlayPause" && media) media = Object.assign({}, media, { playing: !media.playing });
    }

    // ── its switches: pause music while it rings, and what it may press here ──
    property string pauseOnCall: ""     // "on" | "off" | "" (unknown)
    property string mayControl: ""
    function refreshSwitches() {
        if (mock || !phone?.id) return;
        switches.command = ["sh", "-c", '"$1" plugin "$2" pausemusic status; "$1" commands "$2" status', "sh", script, phone.id];
        if (!switches.running) switches.running = true;
    }
    Process { id: switches; stdout: StdioCollector { onStreamFinished: { const l = text.trim().split("\n"); root.pauseOnCall = l[0] ?? ""; root.mayControl = l[1] ?? ""; } } }
    function setPauseOnCall(on) { pauseOnCall = on ? "on" : "off"; run(["plugin", phone?.id, "pausemusic", pauseOnCall], "Couldn't change it"); }
    function setMayControl(on) { mayControl = on ? "on" : "off"; run(["commands", phone?.id, mayControl], "Couldn't change it"); }
    function pickAndSend(id) { run(["pick-and-share", id ?? phone?.id]); }
    function screenshotToPhone(id) { run(["screenshot", id ?? phone?.id]); }
    function pair(id) { run(["pair", id], "Couldn't pair with " + nameOf(id)); refreshSoon.restart(); }
    function unpair(id) { run(["unpair", id], "Couldn't unpair " + nameOf(id)); refreshSoon.restart(); }
    // One click: unpair the phone, with a way back in the island
    function unlink(id) {
        const to = id ?? phone?.id;
        if (!to) return;
        const name = nameOf(to);
        run(["unpair", to]);
        refreshSoon.restart();
        Island.device("unlinked:" + to, {
            icon: "link_off", badge: "",
            title: name + " unlinked",
            detail: "It won't get files, the clipboard or reminders until you link it again",
            actions: [{ icon: "link", label: "Link again", cmd: [script, "pair", to] }]
        });
    }
    function addAddress(ip) { run(["add-address", ip]); refreshSoon.restart(); }
    function removeAddress(ip) { run(["remove-address", ip]); refreshSoon.restart(); }
    function setBackend(name, on) { run(["backend", name, on ? "on" : "off"]); refreshSoon.restart(); Qt.callLater(diagnose); }
    function search() { run(["refresh"]); refreshSoon.restart(); }
    // Kept for older callers (Search): act("ring"|"ping"|"send-clipboard"|"pick-and-share"|"pair"|"unpair", id)
    function act(cmd, id) {
        ({ ring: () => ring(id), ping: () => ping(id), "send-clipboard": () => sendClipboard(id),
           "pick-and-share": () => pickAndSend(id), pair: () => pair(id), unpair: () => unpair(id) })[cmd]?.();
    }
    // Phone as webcam / microphone needs scrcpy (not in Fedora's repositories)
    property bool hasScrcpy: false
    Process { running: true; command: ["sh", "-c", "command -v scrcpy"]; onExited: code => root.hasScrcpy = code === 0 }

    // ── clipboard sync (KDE Connect's clipboard plugin: both ways) ──
    // "on" / "off" / "" (unknown) for the current phone
    property string clipSync: ""
    function refreshClip() {
        if (mock) return;
        if (!phone?.id) { clipSync = ""; return; }
        clipProbe.command = [script, "clip-sync", phone.id, "status"];
        if (!clipProbe.running) clipProbe.running = true;
    }
    function setClipSync(on) {
        if (!phone?.id) return;
        clipSync = on ? "on" : "off";
        run(["clip-sync", phone.id, on ? "on" : "off"]);
        Island.system(on ? "content_paste_go" : "content_paste_off", on ? "Clipboard shared" : "Clipboard not shared", phone.name);
    }
    onPhoneChanged: refreshClip()
    Process {
        id: clipProbe
        stdout: StdioCollector { onStreamFinished: root.clipSync = text.trim() }
    }
    // Copied on the phone → "Copied from <phone>" in the island. There's no
    // "received" signal, so a clipboard change counts as the phone's when
    // kdeconnectd's link received data a moment before (link.sh from-phone).
    Connections {
        target: Clipboard
        // (clipboard sync, or text shared from the phone — KDE Connect puts that on the clipboard too)
        function onChanged() { if (root.announces && root.connected && !root.mock) clipCheck.restart(); }
    }
    // After Lumen's own "Copied" pill (same key), so this one replaces it
    Timer { id: clipCheck; interval: 450; onTriggered: if (!fromPhone.running) fromPhone.running = true }
    Process {
        id: fromPhone
        command: ["sh", "-c", '"$1" from-phone || exit 1; wl-paste -l 2>/dev/null | grep -q "^image/" && { echo "IMAGE"; exit 0; }; wl-paste -n 2>/dev/null | head -c 400', "sh", root.script]
        stdout: StdioCollector { onStreamFinished: if (text !== "") root.copiedFromPhone(text) }
    }
    function copiedFromPhone(text) {
        const image = text === "IMAGE";
        // "Halo, …" from the phone: a question for Halo, answered back on the phone
        if (!image && HaloPhone.wants(text)) { HaloPhone.ask(text); return; }
        const kind = image ? "image" : Clipboard.kindOf({ text });
        const flat = text.replace(/\s+/g, " ").trim();
        const detail = image ? "An image" : kind === "secret" ? "•".repeat(Math.min(12, flat.length)) + " (hidden)"
                     : flat.length > 60 ? flat.slice(0, 58) + "…" : flat;
        // Text from the phone can go straight into a note (Lumen Notes' Scratchpad);
        // a secret never gets the offer
        if (image || kind === "secret") {
            Island.push({ kind: "system", key: "copied", priority: Island.priority.system, duration: 2600, force: true,
                          data: { icon: "phone_android", title: "Copied from " + (phone?.name ?? "your phone"), detail, tone: "normal" } });
            return;
        }
        Island.push({ kind: "device", key: "copied", priority: Island.priority.system, duration: 6000, force: true, queueable: true,
                      data: { icon: "phone_android", title: "Copied from " + (phone?.name ?? "your phone"), badge: "", detail,
                              actions: [{ icon: "note_add", label: "Save to note",
                                          cmd: ["sh", "-c", 'wl-paste -n | "$1" --dir "$2" append Scratchpad.md - >/dev/null && notify-send -a Notes -i edit_note "Saved to Scratchpad" "From your phone"',
                                                "sh", Theme.lumenRoot + "/scripts/notes.py", Notes.dir] }] } });
    }

    // ── live events → the island ──
    readonly property bool announces: Persist.automates || mock
    Process {
        running: root.available && Persist.automates
        // pdeathsig: dies with the shell (link.sh passes it on to dbus-monitor)
        command: ["setpriv", "--pdeathsig", "TERM", root.script, "events"]
        stdout: SplitParser { onRead: line => { try { root.onEvent(JSON.parse(line)); } catch (e) {} } }
    }
    property var lastBattery: ({})
    property var warned: ({})
    function onEvent(ev) {
        if (ev.e === "list") { refreshSoon.restart(); return; }
        const d = devices.find(x => x.id === ev.id);
        if (ev.e === "visible") {
            refreshSoon.restart();
            if (!d?.paired || !announces) return;
            if (ev.on) announceConnected(d);
            else Island.system("mobile_off", d.name, "Disconnected");
        } else if (ev.e === "battery") {
            if (!d) return;
            const w = Object.assign({}, warned);
            if (ev.charge <= 15 && !ev.charging && !w[d.id]) { w[d.id] = true; if (announces) Island.system("battery_alert", d.name + " battery low", ev.charge + "% left", "warning"); }
            else if (ev.charge > 20 || ev.charging) delete w[d.id];
            warned = w;
            devices = devices.map(x => x.id === d.id ? Object.assign({}, x, { battery: ev.charge, charging: ev.charging }) : x);
        } else if (ev.e === "received") {
            const path = decodeURIComponent(ev.url.replace(/^file:\/\//, ""));
            if (!announces) return;
            Island.device("recv:" + path, {
                icon: /\.(png|jpe?g|webp|heic|gif)$/i.test(path) ? "image" : /\.(mp4|mov|mkv|webm)$/i.test(path) ? "movie" : "draft",
                title: path.replace(/.*\//, ""),
                badge: "",
                detail: "Received from " + (d?.name ?? "your phone"),
                actions: [{ icon: "open_in_new", label: "Open", cmd: ["xdg-open", path] },
                          { icon: "folder_open", label: "Show", cmd: ["dbus-send", "--session", "--type=method_call", "--dest=org.freedesktop.FileManager1", "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1.ShowItems", "array:string:file://" + path, "string:"] }]
            });
            Sounds.play("plug");
        }
    }
    function announceConnected(d) {
        Island.device("link:" + d.id, {
            icon: d.type === "tablet" ? "tablet_android" : "smartphone",
            title: d.name + (d.battery >= 0 ? " — " + d.battery + "%" : ""),
            badge: "",
            detail: "Linked" + (d.via ? " over " + viaLabel(d.via) : "") + (d.charging ? " · charging" : ""),
            actions: [{ icon: "phone_in_talk", label: "Ring", cmd: [script, "ring", d.id] },
                      { icon: "content_paste_go", label: "Send clipboard", cmd: [script, "send-clipboard", d.id] }]
        });
    }

    IpcHandler {
        target: "link"
        function send(path: string): void { root.sendFiles([path]); }
        function text(t: string): void { root.sendText(t); }
        function ring(): void { root.ring(); }
        function clipboard(): void { root.sendClipboard(); }
        function screenshot(): void { root.screenshotToPhone(); }
        function bluetooth(): void { root.panFails = 0; root.panUp(true); }
        function unlink(): void { root.unlink(); }
        function state(): string { return JSON.stringify({ available: root.available, connected: root.connected, phone: root.phone, backends: root.backends, custom: root.custom, tether: root.tether }); }
    }

    // ── dev mock (LUMEN_DEV): a phone without a phone ──
    // ── Bluetooth network (automatic) ──
    // On networks that keep devices apart (hostel/campus Wi-Fi), the phone's
    // Bluetooth tethering gives KDE Connect a private link while the internet
    // stays on Wi-Fi. Lumen brings that link up by itself: when the phone isn't
    // reachable, every minute (every 5 when tethering is off on the phone), and
    // as soon as the phone's Bluetooth connects. Only a profile that can never
    // become the default route is used (link.sh pan up refuses otherwise).
    property var pan: null                   // link.sh pan status
    readonly property bool panAuto: Persist.data.linkBluetoothAuto ?? true
    // One Bluetooth radio can't stream to headphones and carry a network link
    // well: the headphones' audio link drops (seen as "Failure in Bluetooth audio
    // transport" a few seconds after the network starts moving data). So while
    // Bluetooth headphones are connected, Lumen doesn't link over Bluetooth by
    // itself, and takes its own link down when headphones connect. "Connect now"
    // still works; Settings → Phone can allow both.
    readonly property bool btAudio: Bluetooth.connectedDevices.some(d => /^audio-|headset|headphone/.test(d.icon ?? ""))
    readonly property bool panYield: btAudio && !(Persist.data.linkBluetoothWithAudio ?? false)
    onPanYieldChanged: {
        if (!panYield || !pan?.active || !Persist.automates || mock) return;
        Quickshell.execDetached(["sh", "-c", '"$0" pan down', script]);
        panSafeCheck.restart();
        Island.notice("headphones", "Phone link paused for your headphones", "Bluetooth can't carry both well. It comes back when they disconnect.");
    }
    property int panFails: 0
    property bool panHinted: false
    property bool panTetherOff: false        // the phone said tethering is off: stop retrying until it comes back or you ask
    property bool panBusy: false
    function refreshPan() { if (!panStat.running) panStat.running = true; }
    function panUp(manual) {
        if (panBusy || !pan?.profile || mock) return;
        panBusy = true;
        panProc.manual = manual === true;
        if (panProc.manual) panTetherOff = false;
        panProc.running = true;
    }
    function makePanSafe() { Quickshell.execDetached(["sh", "-c", '"$0" pan safe', script]); panSafeCheck.restart(); }
    Timer { id: panSafeCheck; interval: 2500; onTriggered: root.refreshPan() }
    Process {
        id: panStat
        running: true
        command: [root.script, "pan", "status"]
        stdout: StdioCollector { onStreamFinished: { try { root.pan = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: panProc
        property bool manual: false
        command: [root.script, "pan", "up"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.panBusy = false;
                let r; try { r = JSON.parse(text); } catch (e) { return; }
                root.refreshPan();
                if (r.ok) {
                    root.panFails = 0;
                    root.panTetherOff = false;
                    refreshSoon.restart();
                    if (r.reason === "up") Island.system("bluetooth_connected", "Linked over Bluetooth", (root.pan?.name ?? "Your phone") + " · internet stays on Wi-Fi");
                    return;
                }
                root.panFails++;
                if (r.reason === "tethering") root.panTetherOff = true;
                if (r.reason === "tethering" && (panProc.manual || !root.panHinted)) {
                    root.panHinted = true;
                    Island.notice("bluetooth", "Turn on Bluetooth tethering", "On your phone: Hotspot & tethering → Bluetooth tethering");
                } else if (panProc.manual && r.reason === "away") Island.system("bluetooth_disabled", "Phone not in range", "Bluetooth couldn't reach it");
                else if (panProc.manual && r.reason === "unsafe") Island.notice("warning", "Bluetooth network could take over the internet", "Settings → Phone → Keep internet on Wi-Fi");
            }
        }
    }
    Timer {
        interval: root.panFails >= 3 ? 300000 : 60000
        repeat: true
        triggeredOnStart: true
        running: Persist.automates && root.panAuto && root.available && !root.connected && !!root.pan?.profile && root.pan.safe && !root.panTetherOff && !root.panYield && !root.mock
        onTriggered: root.panUp(false)
    }
    // The phone's Bluetooth just connected (it came into range): link now.
    // Only on the phone's own disconnected → connected edge. This signal fires
    // for every device, and a failed NAP connect can crash bluetoothd (which
    // takes wireplumber down with it); everything then reconnects, and
    // retrying on each change turned that into a crash loop. A blip under
    // 2 minutes (a bluetoothd restart) keeps the failure count and backoff.
    property bool panPhoneOn: false
    property real panPhoneLeft: 0
    Connections {
        target: Bluetooth
        function onConnectedDevicesChanged() {
            if (!root.pan?.bdaddr) return;
            const on = Bluetooth.connectedDevices.some(d => (d.address ?? "").toUpperCase() === root.pan.bdaddr.toUpperCase());
            const was = root.panPhoneOn;
            root.panPhoneOn = on;
            if (!on) { if (was) root.panPhoneLeft = Date.now(); return; }
            if (was || !Persist.automates || !root.panAuto || root.connected || root.panYield) return;
            if (Date.now() - root.panPhoneLeft > 120000) { root.panFails = 0; root.panTetherOff = false; }
            else if (root.panFails >= 3 || root.panTetherOff) return;
            root.panUp(false);
        }
    }

    property bool mock: false
    IpcHandler {
        target: "linkTest"
        enabled: Quickshell.env("LUMEN_DEV") === "1"
        function mock(): void {
            root.mock = true; root.available = true; root.backends = { lan: true, bluetooth: false };
            root.clipSync = "on"; root.pauseOnCall = "on"; root.mayControl = "off";
            root.media = { player: "Music", playing: true, title: "Night Drive", artist: "The Paper Kites" };
            root.devices = [{ id: "mock1", name: "Pixel", type: "smartphone", paired: true, reachable: true, battery: 82, charging: false, via: "wifi", signal: 3 }];
        }
        function connect(): void { root.announceConnected(root.devices[0]); }
        function receive(): void { root.onEvent({ e: "received", id: "mock1", url: "file:///tmp/IMG_2041.jpg" }); }
        function low(): void { root.warned = {}; root.onEvent({ e: "battery", id: "mock1", charge: 12, charging: false }); }
        function away(): void { root.devices = root.devices.map(d => Object.assign({}, d, { reachable: false, via: "" })); }
        function none(): void { root.mock = true; root.available = true; root.devices = []; }
        function real(): void { root.mock = false; root.refresh(); }
        function clip(t: string): void { root.clipSync = "on"; root.copiedFromPhone(t); }
        function clipSecret(): void { root.copiedFromPhone("aB3$xY9!kLm2Qw7Zp0Rt"); }
    }
}

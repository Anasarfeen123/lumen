// Lumen Link: your phone and this computer, through KDE Connect (free on
// Android — F-Droid / Play — and iOS). Pair once; then files, clipboard,
// battery, notifications and media flow between them, never through the
// internet.
//
// "Can't find your phone?" runs scripts/link.sh doctor and offers the fixes
// that work on networks that keep devices apart (hostels, campuses, cafés):
// connect by address · USB tethering · Bluetooth · your phone's hotspot.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page
    Component.onCompleted: { Link.watching = true; Link.refreshSwitches(); Link.search(); Link.refresh(); Link.diagnose(); Link.lookRemoteInput(); }
    Component.onDestruction: Link.watching = false

    Connections { target: Link; function onPhoneChanged() { Link.refreshSwitches(); } }
    readonly property var doc: Link.doctor ?? ({})
    readonly property bool trouble: Link.available && Link.devices.length === 0

    // ── Your devices ──
    Group {
        title: "Your devices"
        visible: Link.available && Link.devices.length > 0
        Repeater {
            model: Link.devices
            delegate: SetRow {
                required property var modelData
                icon: modelData.type === "tablet" ? "tablet_android" : modelData.type === "desktop" || modelData.type === "laptop" ? "computer" : "smartphone"
                title: modelData.name
                description: !modelData.paired ? "Nearby — press Pair, then accept on the phone"
                    : (modelData.reachable ? "Linked over " + Link.viaLabel(modelData.via || "wifi") : "Paired · not nearby")
                      + (modelData.battery >= 0 ? " · " + modelData.battery + "%" + (modelData.charging ? " charging" : "") : "")
                Row {
                    spacing: Theme.space.s2
                    Button { visible: modelData.paired && modelData.reachable; icon: "phone_in_talk"; text: "Ring"; onActivated: Link.ring(modelData.id) }
                    Button { visible: modelData.paired && modelData.reachable; icon: "upload_file"; text: "Send files"; onActivated: Link.pickAndSend(modelData.id) }
                    Button { visible: modelData.paired && modelData.reachable; icon: "content_paste_go"; text: ""; onActivated: Link.sendClipboard(modelData.id) }
                    Button { primary: !modelData.paired; text: modelData.paired ? "Unpair" : "Pair"; onActivated: modelData.paired ? Link.unpair(modelData.id) : Link.pair(modelData.id) }
                }
            }
        }
        SetRow {
            visible: Link.phone?.paired ?? false
            icon: "content_paste_go"
            title: "Share clipboard with " + (Link.phone?.name ?? "your phone")
            description: Link.clipSync === "on" ? "Copy on one, paste on the other. Passwords stay hidden." : "Off: nothing you copy leaves this computer"
            LSwitch { checked: Link.clipSync === "on"; onToggled: Link.setClipSync(!checked) }
        }
        SetRow {
            visible: Link.pauseOnCall !== ""
            icon: "phone_paused"
            title: "Pause music while the phone rings"
            description: "And during the call"
            LSwitch { checked: Link.pauseOnCall === "on"; onToggled: Link.setPauseOnCall(!checked) }
        }
        SetRow {
            visible: Link.phone?.paired ?? false
            icon: "settings_remote"
            title: "Let the phone control this computer"
            description: "Lock, sleep, play or pause, next track, send it the screen. On the phone: KDE Connect, Run command."
            LSwitch { checked: Link.mayControl === "on"; onToggled: Link.setMayControl(!checked) }
        }
        SetRow {
            visible: Link.phone?.paired ?? false
            icon: "mouse"
            title: "Phone as mouse and keyboard"
            description: Link.remoteInput === "nouinput" ? "This account may not use /dev/uinput: add it to the “input” group, then log in again."
                       : "On the phone: KDE Connect, Remote input. This computer asks you the first time."
            LSwitch { enabled: Link.remoteInput !== "nouinput"; checked: Link.remoteInput === "ready"; onToggled: Link.setRemoteInput(!checked) }
        }
        SetRow {
            icon: "notifications"
            title: "Phone notifications"
            description: (Persist.data.phoneNotifications ?? "calls") === "calls" ? "Calls and pairing requests only" : Persist.data.phoneNotifications === "all" ? "Everything your phone shares, except WhatsApp if it's set up here" : "None, except pairing requests"
            Segmented {
                width: 300
                options: [{ id: "calls", label: "Calls only" }, { id: "all", label: "Everything" }, { id: "none", label: "None" }]
                current: Persist.data.phoneNotifications ?? "calls"
                onPicked: id => Persist.data.phoneNotifications = id
            }
        }
    }

    // ── Doctor ──
    Group {
        title: page.trouble ? "Can't find your phone?" : "Connection"
        visible: Link.available
        SetRow {
            icon: page.trouble ? "wifi_find" : "check_circle"
            title: Link.diagnosing ? "Checking…"
                 : page.trouble ? (page.doc.isolated ? "This network probably keeps devices apart" : "Looking for your phone…")
                 : "Your phone can be found"
            description: page.trouble ? (page.doc.isolated ? "This Wi-Fi may keep devices apart. Any fix below works around it." : "Open KDE Connect on your phone") : ""
            Button { icon: "refresh"; text: "Check again"; onActivated: { Link.search(); Link.diagnose(); } }
        }
        SetRow {
            visible: !!page.doc.ssid || !!page.doc.address
            icon: "lan"
            title: "This computer: " + (page.doc.address ?? "").replace(/\/\d+$/, "")
            description: (page.doc.ssid ? "on " + page.doc.ssid : "on " + (page.doc.iface ?? "the network")) + ". Your phone must be on the same one."
        }
        SetRow {
            visible: page.doc.running === false
            icon: "error"; title: "KDE Connect isn't running"
            description: "Lumen starts it at login. Start it now:"
            Button { text: "Start"; onActivated: { Quickshell.execDetached(["kdeconnectd"]); Link.diagnose(); } }
        }
        SetRow {
            visible: page.doc.firewall === "closed"
            icon: "shield"; title: "The firewall blocks KDE Connect"
            description: "Allow it once: sudo firewall-cmd --permanent --add-service=kdeconnect && sudo firewall-cmd --reload"
        }
        SetRow {
            visible: page.doc.warp === true && page.trouble
            icon: "cloud"; title: "Cloudflare WARP is on"
            description: "It can hide your phone. Turn WARP off while you pair."
        }
    }

    // ── Point the phone's camera: the app, then this computer's address ──
    // KDE Connect itself has no QR pairing; these save typing (scripts/qr-make.py; scripts/qr.py reads them)
    property string myAddress: ""
    property int qrStamp: 0
    readonly property string qrDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp")
    Process {
        running: true
        command: ["sh", "-c",
            'ip=$(ip -4 -o addr show scope global 2>/dev/null | awk \'$2 !~ /^(lo|docker|br-|veth|virbr|tun|wg|CloudflareWARP)/ {sub(/\\/.*/, "", $4); print $4; exit}\'); '
            + '"$1" "https://kdeconnect.kde.org/download.html" "$2/lumen-link-app.png" >/dev/null; '
            + '[ -n "$ip" ] && "$1" "$ip" "$2/lumen-link-address.png" >/dev/null; printf "%s" "$ip"',
            "sh", Theme.lumenRoot + "/scripts/qr-make.py", page.qrDir]
        stdout: StdioCollector { onStreamFinished: { page.myAddress = text.trim(); page.qrStamp++; } }
    }
    component QrTile: Column {
        property string file
        property string caption
        spacing: Theme.space.s2
        Rectangle {
            width: 164; height: 164; radius: Theme.radius.sm; color: "white"
            Image { anchors { fill: parent; margins: 6 } smooth: false; cache: false; fillMode: Image.PreserveAspectFit
                    source: page.qrStamp ? "file://" + page.qrDir + "/" + parent.parent.file : "" }
        }
        LText { width: 164; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; role: "caption"; color: Theme.textSecondary; text: parent.caption }
    }
    Group {
        title: "Set up from your phone"
        visible: Link.available
        SetRow {
            icon: "qr_code_2"
            title: "Point your phone's camera"
            description: "In KDE Connect on the phone: ⋮ → Add devices by IP, and use this address. Then press Pair."
            minHeight: 220
            Row {
                spacing: Theme.space.s4
                QrTile { file: "lumen-link-app.png"; caption: "Get KDE Connect" }
                QrTile { visible: page.myAddress !== ""; file: "lumen-link-address.png"; caption: "This computer · " + page.myAddress }
            }
        }
    }

    // ── Fixes, friendliest first ──
    Group {
        title: "Ways to link"
        visible: Link.available

        // 0 · Tailscale: anywhere, not just at home
        SetRow {
            visible: Link.tailnet.on
            icon: "public"
            title: Link.tailnet.phones.length ? "From anywhere" : "From anywhere, with Tailscale"
            description: Link.tailnet.phones.length ? Link.tailnet.phones.map(p => p.name + (p.online ? " is on your Tailscale network" : " is on your Tailscale network, but not connected now")).join("\n")
                       : "Install Tailscale on the phone and sign in with the account this computer uses. The rest happens by itself."
        }

        // 1 · By address
        SetRow {
            icon: "pin"
            title: "Connect by address"
            description: "Your phone's IP address is in Settings → About → Status, e.g. 172.20.165.40"
            LField {
                width: 190
                icon: "smartphone"
                placeholder: "Phone's IP address"
                onAccepted: t => { if (/^(\d{1,3}\.){3}\d{1,3}$/.test(t.trim())) Link.addAddress(t.trim()); }
            }
        }
        Repeater {
            model: Link.custom
            delegate: SetRow {
                required property string modelData
                icon: "subdirectory_arrow_right"
                title: modelData
                description: "KDE Connect contacts this address directly"
                Button { text: "Remove"; onActivated: Link.removeAddress(modelData) }
            }
        }

        // 2 · USB
        SetRow {
            icon: "usb"
            title: Link.tether ? "USB tethering is on (" + Link.tether + ")" : "USB cable"
            description: Link.tether ? "A private network over the cable; KDE Connect works across it" : "Always works: plug your phone in and turn on USB tethering"
        }

        // 3 · Bluetooth
        // The phone's Bluetooth network (tethering) — works on any Wi-Fi, internet stays on Wi-Fi
        SetRow {
            icon: "settings_ethernet"
            title: "Bluetooth network" + (Link.pan?.active ? " · connected" : "")
            description: !Link.pan?.profile ? "Pair the phone over Bluetooth, turn on Bluetooth tethering, and connect to its network once" : !Link.pan.safe ? "“" + Link.pan.name + "” could become your internet connection. Keep the internet on Wi-Fi first." : Link.pan.active ? "“" + Link.pan.name + "” is up; the internet stays on Wi-Fi" : "“" + Link.pan.name + "” · " + (Link.panAuto ? "connects when the phone is near" : "automatic linking is off")
            Row {
                spacing: Theme.space.s2
                Button { visible: !!Link.pan?.profile && !Link.pan.safe; primary: true; text: "Keep internet on Wi-Fi"; onActivated: Link.makePanSafe() }
                Button { visible: !!Link.pan?.profile && Link.pan.safe && !Link.pan.active; text: Link.panBusy ? "Connecting…" : "Connect now"; onActivated: { Link.panFails = 0; Link.panUp(true); } }
                LSwitch { visible: !!Link.pan?.profile && Link.pan.safe; checked: Link.panAuto; onToggled: Persist.data.linkBluetoothAuto = !checked }
            }
        }
        SetRow {
            visible: !!Link.pan?.profile && Link.pan.safe && Link.panAuto
            icon: "headphones"
            title: "Also while Bluetooth headphones are on"
            description: (Persist.data.linkBluetoothWithAudio ?? false) ? "If your headphones cut out, turn this off" : "Off: Lumen waits while Bluetooth headphones are connected" + (Link.panYield ? " (waiting now)" : "")
            LSwitch { checked: Persist.data.linkBluetoothWithAudio ?? false; onToggled: Persist.data.linkBluetoothWithAudio = !checked }
        }
        SetRow {
            icon: "bluetooth"
            title: "Over Bluetooth (beta)"
            description: (Link.backends.bluetooth ? "On. " : "") + "No Wi-Fi needed, but slower. Turn on Bluetooth in the phone app too."
            LSwitch { checked: !!Link.backends.bluetooth; onToggled: Link.setBackend("bluetooth", !checked) }
        }

        // 4 · Phone hotspot
        SetRow {
            icon: "wifi_tethering"
            title: "Join your phone's hotspot"
            description: "Turn it on, then join it here. Uses your phone's mobile data."
            Button { text: "Choose network"; onActivated: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-shell-ipc", "sidebar", "detail", "wifi"]) }
        }
    }

    // ── What you get ──

    Group {
        visible: !Link.available
        title: "KDE Connect isn't installed"
        SetRow { icon: "info"; title: "Install it from your distribution"; description: "Fedora: sudo dnf install kdeconnectd · Arch: sudo pacman -S kdeconnect · Debian/Ubuntu: sudo apt install kdeconnect" }
    }
}

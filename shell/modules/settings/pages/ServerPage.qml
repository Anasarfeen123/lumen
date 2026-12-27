// Server: your own computer that's always on (services/Server.qml). How it's
// doing, a terminal and its files, backups to it, and one folder shared by
// this computer, the server and your phone.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page
    Component.onCompleted: { Server.watching = true; Server.refresh(); peers.running = true; }
    Component.onDestruction: Server.watching = false

    readonly property var s: Server.now
    readonly property var b: Server.backup
    readonly property var shared: s.sync ?? ({})
    readonly property bool copying: s.backup?.running ?? false
    property bool sure: false
    Timer { id: unsure; interval: 4000; onTriggered: page.sure = false }

    function gb(n) { return n >= 1e9 ? Math.round(n / 1e9) + " GB" : Math.max(1, Math.round(n / 1e6)) + " MB"; }
    function ago(t) {
        const d = Date.now() / 1000 - t;
        return d < 90 ? "just now" : d < 3600 ? Math.round(d / 60) + " min ago" : d < 86400 ? Math.round(d / 3600) + " h ago" : Math.round(d / 86400) + " days ago";
    }
    function span(t) { return t < 5400 ? Math.round(t / 60) + " min" : t < 172800 ? Math.round(t / 3600) + " h" : Math.round(t / 86400) + " days"; }

    property var found: []
    Process {
        id: peers
        command: [Server.script, "peers"]
        stdout: StdioCollector { onStreamFinished: { try { page.found = JSON.parse(text); } catch (e) {} } }
    }

    // ── choosing one ──
    Group {
        title: "Your server"
        visible: !Server.chosen
        Repeater {
            model: page.found
            delegate: SetRow {
                required property var modelData
                icon: "dns"
                title: modelData.name
                description: "On your Tailscale network" + (modelData.online ? "" : " · not on now")
                LField { width: 220; icon: "person"; placeholder: "Your name on it"; onAccepted: t => Server.choose(t.trim() + "@" + modelData.address) }
            }
        }
        SetRow {
            icon: "add"
            title: "Any computer you reach with ssh"
            description: Server.busy ? "Trying…" : Server.error !== "" ? Server.error : "With a key, not a password"
            LField { width: 220; icon: "dns"; placeholder: "name@address"; onAccepted: t => Server.choose(t) }
        }
    }

    // ── how it's doing ──
    Group {
        title: "Your server"
        visible: Server.chosen
        SetRow {
            icon: "dns"
            title: Server.name
            description: page.s.state === "ok" ? "On for " + page.span(page.s.up) + " · " + page.s.os
                       : page.s.state === "away" ? "Not answering" + (Server.seen ? " · last seen " + page.ago(Server.seen / 1000) : "")
                       : page.s.state === "offline" ? "This computer is offline"
                       : page.s.state === "locked" ? (Server.error || "Your key needs its passphrase, once after each login")
                       : page.s.state === "login" ? "It doesn't accept this computer's key. In a terminal: ssh-copy-id " + Server.host
                       : "Looking…"
            Row {
                spacing: Theme.space.s2
                Button { visible: page.s.state === "locked"; primary: true; icon: "lock_open"; text: Server.busy ? "Waiting…" : "Unlock"; enabled: !Server.busy; onActivated: Server.unlock() }
                Button { visible: page.s.state !== "locked"; icon: "folder_open"; text: "Files"; enabled: Server.up; opacity: enabled ? 1 : 0.45; onActivated: Server.files("") }
                Button { icon: "terminal"; text: "Terminal"; onActivated: Server.terminal() }
            }
        }
        SetRow {
            visible: (page.s.trouble ?? []).length > 0
            icon: "warning"
            title: "Needs a look"
            description: (page.s.trouble ?? []).join("\n")
        }
        SetRow {
            visible: Server.up
            icon: "hard_drive"
            title: "Disk"
            description: page.gb(page.s.diskFree ?? 0) + " free of " + page.gb(page.s.disk ?? 0)
            Meter { value: 1 - (page.s.diskFree ?? 0) / (page.s.disk || 1) }
        }
        SetRow {
            visible: Server.up
            icon: "memory"
            title: "Memory"
            description: page.gb((page.s.mem ?? 0) - (page.s.memFree ?? 0)) + " used of " + page.gb(page.s.mem ?? 0)
            Meter { value: 1 - (page.s.memFree ?? 0) / (page.s.mem || 1) }
        }
        SetRow {
            visible: Server.up && (page.s.boxes ?? []).length > 0
            icon: "deployed_code"
            title: "Running on it"
            description: (page.s.boxes ?? []).map(x => x.name + " · " + x.state).join("\n")
        }
        SetRow {
            visible: Server.up && (page.s.restart ?? false)
            icon: "restart_alt"
            title: "It wants a restart"
            description: "To finish installing updates"
        }
    }
    component Meter: Rectangle {
        property real value: 0
        width: 160; height: 6; radius: 3
        color: Theme.border
        Rectangle {
            width: parent.width * Math.max(0.02, Math.min(1, parent.value)); height: parent.height; radius: 3
            color: parent.value > 0.92 ? Theme.error : Theme.textSecondary
        }
    }

    Group {
        title: "Backups"
        visible: Server.chosen
        SetRow {
            icon: !page.copying && (page.b.failed ?? 0) > (page.b.time ?? 0) ? "error" : "backup"
            title: page.copying ? "Backing up…" + ((page.b.p ?? -1) > 0 ? " " + page.b.p + "%" : "")
                 : page.b.time ? "Last backup: " + page.ago(page.b.time) : "No backup yet"
            description: page.copying ? "You can keep working"
                       : (page.b.failed ?? 0) > (page.b.time ?? 0) ? page.b.why ?? ""
                       : page.s.backup?.interrupted ? "The last one was cut off. The next one carries on from there."
                       : page.b.copies ? page.b.copies + (page.b.copies === 1 ? " copy" : " copies") + " kept, up to 14"
                       : "The folders from Backup & recovery, and Lumen's settings"
            Row {
                spacing: Theme.space.s2
                Button { visible: !!page.b.folder; icon: "folder_open"; text: "Open"; enabled: Server.up; opacity: enabled ? 1 : 0.45; onActivated: Server.files(page.b.folder) }
                Button { text: "Back up now"; enabled: Server.up && !page.copying && !Server.busy; opacity: enabled ? 1 : 0.45; onActivated: Server.backUp() }
            }
        }
        SetRow {
            icon: "event_repeat"
            title: "Every day"
            description: "While charging, and not on a phone's hotspot"
            LSwitch { checked: Server.kept.auto ?? false; onToggled: Server.setAuto(!checked) }
        }
    }

    Group {
        title: "Shared folder"
        visible: Server.chosen
        SetRow {
            icon: "folder_shared"
            title: page.shared.on ? "Shared" : "One folder on all your devices"
            description: Server.busy ? "Working…" : Server.error !== "" ? Server.error
                       : !page.shared.on ? "Shared, in your home folder. Notes go to the server too."
                       : !page.shared.running ? "Syncthing isn't running here"
                       : !page.shared.connected ? "Waiting for the server"
                       : page.shared.done < 100 ? "Copying to the server · " + page.shared.done + "%"
                       : "Up to date" + (page.shared.files ? " · " + page.shared.files + (page.shared.files === 1 ? " file" : " files") : "")
            Button {
                primary: !page.shared.on
                enabled: !Server.busy
                text: page.shared.on ? "Open" : "Set up"
                onActivated: page.shared.on ? Server.openShared() : Server.share()
            }
        }
        SetRow {
            visible: page.s.sync?.on ?? false
            icon: "smartphone"
            title: "On your phone"
            description: Notes.phones.length ? "Accept “Shared” when Syncthing on the phone offers it" : "Add the phone once, for notes and this folder"
            Button { text: Notes.phones.length ? "Notes & sync" : "Add phone"; onActivated: SettingsState.show("notes") }
        }
    }

    Group {
        visible: Server.chosen
        SetRow {
            icon: "link_off"
            title: "Stop using this server"
            description: "Everything on it stays"
            Button {
                text: page.sure ? "Click again" : "Remove"
                onActivated: { if (page.sure) { page.sure = false; Server.forget(); } else { page.sure = true; unsure.restart(); } }
            }
        }
    }
}

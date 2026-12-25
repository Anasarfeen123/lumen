// Security: a read-only check-up of this computer, in plain words, with the
// fix for anything that needs attention. Nothing here changes your system;
// scripts/security-check.sh gathers it (no root).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page

    property var items: []
    property var updates: ({ count: 0, security: 0 })
    Process {
        id: check
        command: [Theme.lumenRoot + "/scripts/security-check.sh"]
        stdout: StdioCollector { onStreamFinished: { try { page.items = JSON.parse(text); } catch (e) {} } }
    }
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-updates.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { page.updates = JSON.parse(text()); } catch (e) {} }
    }
    Component.onCompleted: check.running = true

    readonly property var names: ({ firewall: "Firewall", ssh: "Remote login (SSH)", secureboot: "Secure Boot",
                                    encryption: "Disk encryption", selinux: "App confinement", logins: "Failed logins", firmware: "Firmware updates" })
    readonly property var icons: ({ firewall: "local_fire_department", ssh: "lan", secureboot: "verified_user",
                                    encryption: "lock", selinux: "policy", logins: "person_alert", firmware: "memory" })
    readonly property int warnings: items.filter(i => i.state === "warn").length + (updates.security > 0 ? 1 : 0)

    Group {
        SetRow {
            readonly property bool waiting: page.items.length === 0
            icon: waiting ? "hourglass_top" : page.warnings === 0 ? "verified_user" : "shield"
            title: waiting ? "Checking…" : page.warnings === 0 ? "Looking good" : page.warnings + (page.warnings === 1 ? " suggestion" : " suggestions")
            Button { text: check.running ? "Checking…" : "Check again"; enabled: !check.running; onActivated: check.running = true }
        }
    }

    Group {
        title: "This computer"
        Repeater {
            model: page.items
            delegate: SetRow {
                required property var modelData
                icon: page.icons[modelData.id] ?? "shield"
                title: page.names[modelData.id] ?? modelData.id
                description: modelData.hint
                Rectangle {
                    height: 24; radius: height / 2
                    width: stLbl.implicitWidth + 20
                    color: modelData.state === "good" ? Theme.withAlpha(Theme.success, 0.16)
                         : modelData.state === "warn" ? Theme.withAlpha(Theme.warning, 0.18) : Theme.withAlpha(Theme.text, 0.07)
                    LText { id: stLbl; anchors.centerIn: parent; role: "caption"
                            color: modelData.state === "good" ? Theme.success : modelData.state === "warn" ? Theme.warning : Theme.textSecondary
                            text: modelData.value }
                }
            }
        }
        SetRow {
            icon: "system_update"
            title: "Updates"
            description: (page.updates.count ?? 0) === 0 ? "Up to date" : page.updates.count + " waiting" + (page.updates.security > 0 ? ", " + page.updates.security + " for security" : "")
            Button { text: "Open"; onActivated: SettingsState.page = "updates" }
        }
    }

    Group {
        title: "Lumen"
        SetRow { icon: "lock"; title: "Screen lock"; description: "After " + ((Theme.tokens.idle ?? {}).lock === "never" ? "— (never on its own)" : ((Theme.tokens.idle ?? {}).lock ?? "5") + " minutes idle, and always before sleep")
                 Button { text: "Change"; onActivated: SettingsState.page = "power" } }
    }
}

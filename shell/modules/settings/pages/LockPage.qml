// Lock screen: widgets, Face ID shortcut, what locks it.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    readonly property string lockAfter: (Theme.tokens.idle ?? {}).lock ?? "5"

    // Profile picture (~/.face): a version counter busts the image cache
    property int faceVersion: 0
    readonly property string facePath: Quickshell.env("HOME") + "/.face"
    Process { id: avatar; onExited: faceVersion++ }

    Group {
        title: "You"
        SetRow {
            title: Quickshell.env("USER")
            description: "Your picture on the lock screen"
            leading: Item {
                width: 44; height: 44
                Rectangle {
                    anchors.fill: parent; radius: height / 2
                    color: Theme.withAlpha(Theme.accent, 0.85)
                    visible: pic.status !== Image.Ready
                    LText { anchors.centerIn: parent; role: "heading"; color: Theme.accentInk
                            text: (Quickshell.env("USER") ?? "?").charAt(0).toUpperCase() }
                }
                ClippingRectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: "transparent"
                    visible: pic.status === Image.Ready
                    Image {
                        id: pic
                        anchors.fill: parent
                        source: "file://" + facePath + "?v=" + faceVersion
                        cache: false
                        sourceSize: Qt.size(88, 88)
                        fillMode: Image.PreserveAspectCrop
                    }
                }
            }
            Row {
                spacing: Theme.space.s2
                Button { text: "Choose picture…"; onActivated: { avatar.command = [Theme.lumenRoot + "/scripts/avatar.sh", "pick"]; avatar.running = true; } }
                Button { text: "Remove"; visible: pic.status === Image.Ready
                         onActivated: { avatar.command = [Theme.lumenRoot + "/scripts/avatar.sh", "remove"]; avatar.running = true; } }
            }
        }
    }

    Group {
        title: "Login screen"
        // SDDM with Lumen's own screen, or Plasma's with your wallpaper (scripts/login-theme.sh)
        SetRow {
            id: loginRow
            property bool applied: false
            property bool can: false            // SDDM is here
            property string kind: ""
            property string state: ""
            icon: "login"
            title: loginRow.can ? "Lumen's login screen" : "Wallpaper on the login screen"
            description: loginRow.state || (loginRow.kind === "lumen" ? "Update it after changing the wallpaper or colours" : loginRow.can ? "The same as the lock screen, from the next restart. Asks for your admin password" : "Asks for your admin password")
            Process { id: loginStatus; running: true; command: [Theme.lumenRoot + "/scripts/login-theme.sh", "status"]
                      stdout: StdioCollector { onStreamFinished: { try { const s = JSON.parse(text); loginRow.can = s.can; loginRow.kind = s.kind; loginRow.applied = s.can ? s.kind === "lumen" : s.applied; } catch (e) {} } } }
            Process { id: loginDo; onExited: code => { loginRow.state = code === 0 ? "" : "Didn't change"; loginStatus.running = true; } }
            Row {
                spacing: Theme.space.s2
                Button { text: loginRow.applied ? "Update" : loginRow.can ? "Use it" : "Use my wallpaper"; onActivated: { loginRow.state = "Waiting for your password…"; loginDo.command = [Theme.lumenRoot + "/scripts/login-theme.sh", "apply"]; loginDo.running = true; } }
                Button { visible: loginRow.applied; text: loginRow.can ? "Remove" : "KDE's default"; onActivated: { loginDo.command = [Theme.lumenRoot + "/scripts/login-theme.sh", "remove"]; loginDo.running = true; } }
            }
        }
    }

    Group {
        title: "Shown while locked"
        SetRow { icon: "music_note"; title: "Now playing"
                 LSwitch { checked: Persist.data.lockMedia ?? true; onToggled: Persist.data.lockMedia = !checked } }
        SetRow { icon: "timer"; title: "Running timer"
                 LSwitch { checked: Persist.data.lockTimer ?? true; onToggled: Persist.data.lockTimer = !checked } }
        SetRow { icon: "notifications"; title: "Notifications"; description: "How many and from which apps, never what they say"
                 LSwitch { checked: Persist.data.lockNotifications ?? true; onToggled: Persist.data.lockNotifications = !checked } }
        SetRow { icon: "forum"; title: "Unread messages"; description: "A count only"
                 LSwitch { checked: Persist.data.lockMessages ?? true; onToggled: Persist.data.lockMessages = !checked } }
        SetRow { icon: "smartphone"; title: "Phone battery"
                 LSwitch { checked: Persist.data.lockPhone ?? true; onToggled: Persist.data.lockPhone = !checked } }
    }

    Group {
        title: "Unlocking"
        SetRow {
            icon: "face"
            title: "Face ID"
            description: ""
            Button { text: "Open Face ID"; onActivated: SettingsState.page = "faceid" }
        }
    }
}

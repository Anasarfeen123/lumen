// Default apps: which browser, file manager, editor, terminal and system
// monitor Lumen's keys and actions open. Only apps that are installed are
// offered; "Automatic" keeps Lumen's own order (the first one installed).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page

    readonly property var prefs: Theme.tokens.prefs ?? ({})
    readonly property var kinds: [
        { key: "browser",  icon: "public",          title: "Web browser",     keys: "Super+W", apps: ["brave-origin", "brave-browser", "firefox", "chromium-browser", "chromium", "google-chrome-stable", "zen-browser", "librewolf"] },
        { key: "files",    icon: "folder",          title: "Files",           keys: "Super+E", apps: ["dolphin", "nautilus", "thunar", "nemo", "pcmanfm-qt"] },
        { key: "editor",   icon: "code",            title: "Code editor",     keys: "Super+C", apps: ["code", "codium", "zed", "nvim", "kate", "gnome-text-editor", "kwrite"] },
        { key: "terminal", icon: "terminal",        title: "Terminal",        keys: "Super+Enter", apps: ["kitty", "foot", "alacritty", "konsole", "wezterm", "ghostty", "ptyxis"] },
        { key: "monitor",  icon: "monitor_heart",   title: "System monitor",  keys: "Ctrl+Shift+Esc", apps: ["lumen-monitor", "plasma-systemmonitor", "gnome-system-monitor", "missioncenter", "resources"] },
    ]
    // Which of the candidates are installed
    property var installed: ({})
    Process {
        running: true
        command: ["sh", "-c", 'for a in "$@"; do command -v "$a" >/dev/null 2>&1 && printf "%s\\n" "$a"; done', "sh"].concat(page.kinds.reduce((all, k) => all.concat(k.apps), []))
        stdout: StdioCollector { onStreamFinished: { const m = { "lumen-monitor": true }; text.split("\n").filter(x => x).forEach(a => m[a] = true); page.installed = m; } }
    }
    function nice(a) {
        return ({ "brave-origin": "Brave Origin", "brave-browser": "Brave", "chromium-browser": "Chromium", "google-chrome-stable": "Chrome",
                  "zen-browser": "Zen", "librewolf": "LibreWolf", "plasma-systemmonitor": "KDE Monitor", "lumen-monitor": "Lumen Monitor", "gnome-system-monitor": "GNOME Monitor",
                  "missioncenter": "Mission Center", "gnome-text-editor": "Text Editor", "code": "VS Code", "codium": "VSCodium", "nvim": "Neovim" })[a]
               ?? a.charAt(0).toUpperCase() + a.slice(1);
    }

    Group {
        title: "Apps"
        Repeater {
            model: page.kinds
            delegate: SetRow {
                id: row
                required property var modelData
                readonly property var options: [{ id: "", label: "Automatic", detail: "The first one installed" }].concat(modelData.apps.filter(a => page.installed[a]).map(a => ({ id: a, label: page.nice(a) })))
                icon: modelData.icon
                title: modelData.title
                description: modelData.keys + ""
                LDropdown {
                    options: row.options
                    current: page.prefs["app_" + modelData.key] ?? ""
                    onPicked: id => SettingsState.lumen(["set", "app_" + modelData.key, id])
                }
            }
        }
    }
    Group {
        title: "Email"
        SetRow {
            icon: "mail"
            title: "Email app"
            description: "For Halo's drafts and “open inbox”" + (Accounts.aerionInstalled ? "" : ". Aerion isn't installed: flatpak install flathub io.github.hkdb.Aerion")
            LDropdown {
                options: [{ id: "auto", label: "Automatic" }].concat(Accounts.aerionInstalled ? [{ id: "aerion", label: "Aerion" }] : []).concat([{ id: "web", label: "Gmail (web)" }])
                current: Persist.data.mailApp ?? "auto"
                onPicked: id => Persist.data.mailApp = id
            }
        }
        SetRow {
            visible: Accounts.aerionInstalled
            icon: "mark_email_unread"
            title: "New mail in the bar"
            description: "How many came since you last looked at Aerion"
            LSwitch { checked: Persist.data.mailCount; onToggled: Persist.data.mailCount = !Persist.data.mailCount }
        }
        SetRow {
            visible: Accounts.aerionInstalled
            icon: "alternate_email"
            title: "Email links"
            description: page.mailto === "io.github.hkdb.Aerion.desktop" ? "Aerion, everywhere (KDE too)" : page.mailto ? "Open in " + (DesktopEntries.byId(page.mailto.replace(/\.desktop$/, ""))?.name ?? page.nice(page.mailto.replace(/\.desktop$/, "").split(".").pop())) : "No app yet"
            Button { visible: page.mailto !== "io.github.hkdb.Aerion.desktop"; text: "Use Aerion"
                     onActivated: { setMailto.running = true; } }
        }
    }
    property string mailto: ""
    Process { id: getMailto; running: true; command: ["xdg-mime", "query", "default", "x-scheme-handler/mailto"]
              stdout: StdioCollector { onStreamFinished: page.mailto = text.trim() } }
    Process { id: setMailto; command: ["xdg-mime", "default", "io.github.hkdb.Aerion.desktop", "x-scheme-handler/mailto"]; onExited: getMailto.running = true }
    Group {
        title: "Files and links"
        SetRow {
            icon: "link"
            title: "Which app opens a file type"
            description: "PDFs, pictures and links follow your system's defaults, shared with KDE"
            Button { text: "Open in KDE settings"; onActivated: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-launch", "systemsettings kcm_filetypes", "kcmshell6 kcm_filetypes"]) }
        }
    }
}

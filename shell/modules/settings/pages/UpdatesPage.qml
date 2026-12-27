// Updates: Lumen itself (from its git remote), then system packages (dnf)
// and Flatpak apps, then what updates neither way (scripts/updates-more.py). The shell does the work
// (services/Updates) so closing this window never interrupts an upgrade;
// this page shows its state and sends it "check" / "install".
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page

    property var st: ({ dnf: [], flatpak: [], more: [], count: 0, security: 0, lines: [] })
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-updates.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { page.st = JSON.parse(text()); } catch (e) {} }
    }
    // While it installs: how far, and the last lines
    property var now: ({ lines: [] })
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-updates-now.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { page.now = JSON.parse(text()); } catch (e) {} }
    }
    readonly property bool counted: !!st.installing && st.phase === "system" && (now.steps ?? 0) > 0
    // Security first; a long list waits until you ask for it
    property bool everyPackage: false
    readonly property int few: 12
    readonly property var packages: {
        const all = (st.dnf ?? []).filter(p => p.security).concat((st.dnf ?? []).filter(p => !p.security));
        return everyPackage ? all : all.slice(0, few);
    }
    readonly property var tools: (st.more ?? []).filter(m => !m.how)
    readonly property var byHand: (st.more ?? []).filter(m => m.how)
    function call(fn) { Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-shell-ipc", "updates", fn]); }
    // Also when it says "checking" or "installing": if the shell was reloaded in
    // the middle, nobody is, and the shell ignores this when it really is busy
    Component.onCompleted: if (!(st.checkedAt > 0) || st.checking || st.installing) call("check")

    // ── Lumen itself (scripts/lumen-self-update.sh, run detached: closing
    // Settings never interrupts it; its state file is the source of truth) ──
    property var ls: ({})
    property bool lsLoaded: false
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lumen-self-update.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { page.ls = JSON.parse(text()); } catch (e) {} page.lsLoaded = true; }
        onLoadFailed: page.lsLoaded = true
    }
    function lumen(mode) { Quickshell.execDetached({ command: [Updates.selfUpdate, mode], environment: { LUMEN_ROOT: Updates.lumenRepo } }); }
    property bool daily: true
    Process {
        running: true
        command: [Updates.selfUpdate, "settings"]
        stdout: StdioCollector { onStreamFinished: { try { page.daily = JSON.parse(text).daily !== false; } catch (e) {} } }
    }
    // Check on open if the last check is older than an hour
    Timer { interval: 400; running: page.lsLoaded; onTriggered: if (!(Date.now() - (page.ls.checkedAt ?? 0) < 3600000) && !page.lsBusy) page.lumen("check") }

    readonly property string lsState: ls.state ?? ""
    readonly property bool lsBusy: lsState === "checking" || lsState === "validating" || lsState === "updating"
    readonly property int behind: ls.behind ?? 0
    function ago(ms) {
        const m = Math.round((Date.now() - ms) / 60000);
        return m < 1 ? "just now" : m < 60 ? m + " min ago" : m < 1440 ? Math.round(m / 60) + " h ago" : Qt.formatDate(new Date(ms), "d MMM");
    }
    function day(iso) {
        const d = new Date(iso), t = new Date();
        const y = new Date(); y.setDate(t.getDate() - 1);
        return d.toDateString() === t.toDateString() ? "Today" : d.toDateString() === y.toDateString() ? "Yesterday" : Qt.formatDate(d, "dddd, d MMMM");
    }

    // ── Lumen ──
    Group {
        title: "Lumen"
        SetRow {
            leading: LumenLogo { size: 28 }
            title: page.lsState === "checking" ? "Checking for Lumen updates…"
                                : page.lsState === "validating" ? "Validating Lumen update…"
                                : page.lsState === "updating" ? "Updating Lumen…"
                                : page.lsState === "updated" ? "Lumen is updated"
                                : page.lsState === "rolledback" ? "Previous Lumen version restored"
                                : page.lsState === "offline" ? "Couldn't check"
                                : page.lsState === "error" || page.lsState === "failed" ? "Lumen couldn't update"
                                : page.behind > 0 ? page.behind + (page.behind === 1 ? " change" : " changes") + " to Lumen"
                                : page.lsLoaded && page.ls.current ? "Lumen is up to date" : "Lumen"
            description: [page.ls.current ?? "", page.ls.date ? Qt.formatDate(new Date(page.ls.date), "d MMM yyyy") : "",
                          page.ls.checkedAt ? "checked " + page.ago(page.ls.checkedAt) : ""].filter(x => x).join(" · ")
            Row {
                spacing: Theme.space.s2
                Button { text: "Check now"; visible: page.lsState !== "updated"; enabled: !page.lsBusy; onActivated: page.lumen("check") }
                Button {
                    primary: true; icon: "download"; text: "Update"
                    visible: page.behind > 0 && !page.ls.dirty && !page.ls.diverged && page.lsState !== "updated"
                    enabled: !page.lsBusy
                    onActivated: page.lumen("apply")
                }
                Button {
                    icon: "inventory_2"; text: "Set aside & update"
                    visible: page.behind > 0 && !!page.ls.dirty && !page.ls.diverged && page.lsState !== "updated"
                    enabled: !page.lsBusy
                    onActivated: page.lumen("stash-apply")
                }
                Button { primary: true; icon: "restart_alt"; text: "Reload Lumen now"; visible: page.lsState === "updated"
                         onActivated: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "reload"]) }
                Button { icon: "restore"; text: "Recover previous version"; visible: !!page.ls.recoveryNeeded; enabled: !page.lsBusy
                         onActivated: page.lumen("rollback") }
            }
        }
        SetRow {
            visible: title !== ""
            icon: "info"
            title: page.ls.error ? page.ls.error
                    : page.behind > 0 && page.ls.dirty ? "You have changes that aren't committed (" + (page.ls.dirtyFiles ?? []).slice(0, 4).join(", ") + ((page.ls.dirtyFiles ?? []).length > 4 ? "…" : "")
                      + "). Commit them, or use Set aside & update: they're set aside with git stash, and you get them back with “git stash pop” in " + Updates.lumenRepo.replace(Quickshell.env("HOME"), "~") + "."
                    : page.ls.diverged ? "Your copy has commits GitHub doesn't, and GitHub has new ones. Lumen won't merge or overwrite anything — update by hand with git."
                    : page.lsState === "updated" ? "Updated from " + (page.ls.from ?? "?") + " to " + page.ls.current + ". The theme was rebuilt; reload to use the new version."
                    : ""
        }
        Item {
            visible: page.behind > 0 && page.lsState !== "updated"
            width: parent.width
            height: changes.implicitHeight + Theme.space.s4 * 2
            // What changed, newest first, grouped by day
            Column {
                id: changes
                x: 52; y: Theme.space.s4
                width: parent.width - 52 - Theme.space.s4
                spacing: 2
                Repeater {
                    model: page.ls.changes ?? []
                    delegate: Column {
                        id: ch
                        required property var modelData
                        required property int index
                        readonly property string d: page.day(modelData.date)
                        width: parent.width
                        LText {
                            visible: ch.index === 0 || page.day(page.ls.changes[ch.index - 1].date) !== ch.d
                            topPadding: ch.index === 0 ? 0 : Theme.space.s2
                            bottomPadding: 2
                            role: "caption"; font.weight: Font.DemiBold; color: Theme.textMuted
                            text: ch.d
                        }
                        Row {
                            width: parent.width
                            spacing: Theme.space.s2
                            Rectangle { width: 5; height: 5; radius: 2.5; color: Theme.accent; y: 7 }
                            Column {
                                width: parent.width - 13
                                LText { width: parent.width; wrapMode: Text.Wrap; text: ch.modelData.subject }
                                LText { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted; text: ch.modelData.body ?? "" }
                            }
                        }
                    }
                }
                LText {
                    visible: page.behind > (page.ls.changes ?? []).length
                    role: "caption"; color: Theme.textMuted
                    text: "…and " + (page.behind - (page.ls.changes ?? []).length) + " more"
                }
            }
        }
        SetRow {
            icon: "schedule"
            title: "Check every day"
            LSwitch { checked: page.daily; onToggled: { page.daily = !checked; Quickshell.execDetached([Updates.selfUpdate, "set", "daily", page.daily ? "on" : "off"]); } }
        }
    }

    // ── System packages and apps ──
    Group {
        title: "Everything else"
        SetRow {
            icon: page.st.installing ? "downloading" : page.st.count > 0 ? "system_update" : "task_alt"
            title: page.st.checking && !page.st.installing ? "Checking…"
                : page.st.installing ? (page.st.phase === "more" ? "Updating tools…" : page.st.phase === "apps" ? "Updating apps…"
                    : !page.counted ? "Updating the system…" : page.now.stage === "download" ? "Downloading updates" : "Installing updates")
                : page.st.count > 0 ? page.st.count + (page.st.count === 1 ? " update" : " updates")
                : page.st.checkedAt > 0 ? "Up to date" : "Not checked yet"
            description: page.counted ? page.now.step.toLocaleString(Qt.locale(), "f", 0) + " of " + page.now.steps.toLocaleString(Qt.locale(), "f", 0) + (page.now.what ? "  ·  " + page.now.what : "")
                : page.st.installing ? "Leave the laptop on until it's done"
                : [page.st.security > 0 ? page.st.security + " for security" : "", page.st.reboot ? "needs a restart" : "",
                          page.st.checkedAt > 0 ? "checked " + page.ago(page.st.checkedAt) : ""].filter(x => x).join(" · ")
            Row {
                spacing: Theme.space.s2
                LText { visible: page.counted; role: "title"; text: Math.floor(100 * page.now.step / Math.max(1, page.now.steps)) + "%" }
                Button { text: "Check now"; visible: !page.st.installing; enabled: !page.st.checking; onActivated: page.call("check") }
                Button { primary: true; icon: "download"; text: "Update everything"; visible: page.st.count > 0 && !page.st.installing; onActivated: page.call("install") }
            }
        }
        Item {
            visible: page.counted
            width: parent.width; height: 20
            Rectangle {
                x: 52; width: parent.width - 52 - Theme.space.s4; height: 4; radius: 2
                color: Theme.withAlpha(Theme.text, 0.12)
                Rectangle {
                    height: parent.height; radius: 2; color: Theme.accent
                    width: parent.width * (page.now.step ?? 0) / Math.max(1, page.now.steps ?? 1)
                    Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal } }
                }
            }
        }
        SetRow {
            visible: (page.st.unread ?? []).length > 0
            icon: "cloud_off"
            title: "Couldn't read " + (page.st.unread ?? []).join(", ")
            description: "Its signing key is new to you, or it's gone. Run “dnf check-upgrade” in a terminal to see which"
        }
        SetRow {
            icon: "pause_circle"
            title: "Keep Hyprland as it is"
            description: (page.st.held ?? []).length > 0 ? page.st.held.length + " packages wait. A new Hyprland can break the desktop; take it when you have time to look"
                                                         : "It waits when everything else updates, since a new one can break the desktop"
            LSwitch { checked: Persist.data.updatesHold; onToggled: Persist.data.updatesHold = !checked }
        }
        SetRow {
            icon: "autorenew"
            title: "Update apps by themselves"
            description: "Once a day while plugged in, never during a game or call. System packages still ask you"
            LSwitch { checked: Persist.data.updatesAuto; onToggled: Persist.data.updatesAuto = !checked }
        }
    }

    LText { visible: (page.st.error ?? "") !== ""; color: Theme.error; text: page.st.error ?? "" }

    // ── Progress log while installing ──
    Rectangle {
        id: logBox
        readonly property var lines: (page.st.installing ? page.now.lines : page.st.lines) ?? []
        visible: (page.st.installing && lines.length > 0) || ((page.st.lines ?? []).length > 0 && page.st.phase === "failed")
        width: parent.width
        height: logText.implicitHeight + Theme.space.s3 * 2
        radius: Theme.radius.md
        color: Theme.withAlpha("black", 0.25)
        border.width: 1; border.color: Theme.border
        Text {
            id: logText
            x: Theme.space.s3; y: Theme.space.s3
            width: parent.width - Theme.space.s3 * 2
            text: logBox.lines.join("\n")
            color: Theme.textSecondary
            font.family: Theme.fontMono
            font.pixelSize: Theme.size.caption
            wrapMode: Text.WrapAnywhere
        }
    }

    Group {
        title: page.tools.length + (page.tools.length === 1 ? " tool" : " tools")
        visible: page.tools.length > 0 && !page.st.installing
        Repeater {
            model: page.tools
            delegate: SetRow {
                required property var modelData
                minHeight: 44
                icon: modelData.id === "aeri" ? "music_note" : "terminal"
                title: modelData.name
                description: modelData.from ? modelData.from + " → " + modelData.to : modelData.to
            }
        }
    }
    Group {
        title: "Needs you"
        visible: page.byHand.length > 0
        Repeater {
            model: page.byHand
            delegate: SetRow {
                id: hand
                required property var modelData
                property bool copied: false
                icon: modelData.id === "firmware" ? "memory" : "terminal"
                title: modelData.name + " " + modelData.to
                description: modelData.how
                Button { text: hand.copied ? "Copied" : "Copy command"; onActivated: { Quickshell.execDetached(["wl-copy", "--", hand.modelData.how]); hand.copied = true; } }
            }
        }
    }
    Group {
        title: page.st.dnf.length + " system packages"
        visible: page.st.dnf.length > 0 && !page.st.installing
        Repeater {
            model: page.packages
            delegate: SetRow {
                required property var modelData
                minHeight: 44
                icon: modelData.security ? "security" : "deployed_code"
                title: modelData.name
                description: modelData.version + "  ·  " + modelData.repo
                Rectangle {
                    visible: modelData.security
                    height: 22; width: secLbl.implicitWidth + 16; radius: height / 2
                    color: Theme.withAlpha(Theme.warning, 0.18)
                    LText { id: secLbl; anchors.centerIn: parent; role: "caption"; color: Theme.warning; text: "Security" }
                }
            }
        }
        SetRow {
            visible: !page.everyPackage && page.st.dnf.length > page.few
            minHeight: 44
            icon: "more_horiz"
            title: (page.st.dnf.length - page.few) + " more"
            Button { text: "Show all"; onActivated: page.everyPackage = true }
        }
    }
    Group {
        title: page.st.flatpak.length + (page.st.flatpak.length === 1 ? " app" : " apps")
        visible: page.st.flatpak.length > 0 && !page.st.installing
        Repeater {
            model: page.st.flatpak
            delegate: SetRow {
                required property var modelData
                minHeight: 44
                icon: "apps"
                title: modelData.name
                description: modelData.id + (modelData.version ? "  ·  " + modelData.version : "")
            }
        }
    }
}

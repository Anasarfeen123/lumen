import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

Flickable {
    id: root
    // Per assistant, the limits it has reported (a measured one beats an estimate)
    readonly property var limits: ["Claude Code", "Codex"].map(provider => ({
        provider,
        windows: [300, 10080].map(minutes => {
            const all = AiUsage.windows.filter(w => w.provider === provider && w.windowMinutes === minutes && !w.manual);
            return all.find(w => !w.estimated) ?? all[0] ?? null;
        }).filter(w => w)
    }))
    readonly property var reports: [["Today", AiUsage.data.report], ["This week", AiUsage.data.weeklyReport]]
        .filter(r => r[1]?.totals).map(r => ({ label: r[0], tokens: r[1].totals.totalTokens || 0 }))
    function count(n) { return n >= 1e9 ? (n / 1e9).toFixed(1) + " billion" : n >= 1e6 ? (n / 1e6).toFixed(1) + " million" : Number(n).toLocaleString(Qt.locale(), "f", 0); }
    contentHeight: content.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Component.onCompleted: AiUsage.refresh(true)
    Column {
        id: content; width: parent.width; spacing: Theme.space.s5
        LText { visible: AiUsage.error !== ""; width: parent.width; wrapMode: Text.Wrap; color: Theme.warning; text: AiUsage.error }
        Repeater {
            model: root.limits
            Column {
                id: group
                required property var modelData
                width: content.width; spacing: Theme.space.s3
                LText { role: "heading"; text: group.modelData.provider }
                LText { visible: group.modelData.windows.length === 0; color: Theme.textMuted; text: AiUsage.busy ? "Looking…" : "No limits seen yet" }
                Repeater {
                    model: group.modelData.windows
                    Column {
                        id: limit
                        required property var modelData
                        // once it has reset, the old percentage means nothing
                        readonly property bool over: { clock.date; return modelData.resetAt <= Date.now(); }
                        readonly property bool known: !over && modelData.usedPercent !== null && modelData.usedPercent !== undefined
                        readonly property bool old: clock.date.getTime() - modelData.observedAt > 15 * 60000
                        width: content.width; spacing: 6
                        Item {
                            width: parent.width; height: name.height
                            LText { id: name; text: limit.modelData.label }
                            LText { anchors.right: parent.right; color: Theme.textSecondary
                                    text: { clock.date; const m = limit.modelData;
                                            return (limit.known ? Math.round(m.usedPercent) + "% used · " : "") + (limit.over ? "has reset since" : "resets in " + AiUsage.remaining(m.resetAt)) + (m.estimated ? " (estimate)" : ""); } }
                        }
                        Rectangle {
                            visible: limit.known
                            width: parent.width; height: 6; radius: height / 2; color: Theme.withAlpha(Theme.text, .08)
                            Rectangle { height: parent.height; radius: height / 2; width: parent.width * Math.min(1, Math.max(0, (limit.modelData.usedPercent || 0) / 100)); color: limit.modelData.usedPercent >= 90 ? Theme.warning : Theme.accent }
                        }
                        LText { visible: limit.known && limit.old && limit.modelData.observedAt > 0; role: "caption"; color: Theme.textMuted
                                text: "As of " + Qt.formatDateTime(new Date(limit.modelData.observedAt), "d MMM, h:mm AP") }
                    }
                }
            }
        }
        Column {
            visible: root.reports.length > 0
            width: parent.width; spacing: Theme.space.s2
            LText { role: "heading"; text: "Tokens" }
            Repeater {
                model: root.reports
                Item {
                    required property var modelData
                    width: content.width; height: 24
                    LText { text: modelData.label }
                    LText { anchors.right: parent.right; color: Theme.textSecondary; text: root.count(modelData.tokens) }
                }
            }
        }
        Column {
            width: parent.width; spacing: Theme.space.s3
            Item {
                width: parent.width; height: 32
                LText { anchors.verticalCenter: parent.verticalCenter; role: "heading"; text: "Remind me about resets" }
                LSwitch { anchors { right: parent.right; verticalCenter: parent.verticalCenter } checked: AiUsage.prefs.reminders; onToggled: AiUsage.prefs.reminders = !AiUsage.prefs.reminders }
            }
            Segmented { visible: AiUsage.prefs.reminders; width: 320; current: String(AiUsage.prefs.leadMinutes)
                        options: [{ id: "5", label: "5 min before" }, { id: "15", label: "15 min" }, { id: "30", label: "30 min" }]; onPicked: id => AiUsage.prefs.leadMinutes = parseInt(id) }
            Repeater {
                model: AiUsage.windows.filter(w => w.manual)
                Item {
                    required property var modelData
                    width: content.width; height: 32
                    LText { anchors.verticalCenter: parent.verticalCenter; text: modelData.provider + " · " + Qt.formatDateTime(new Date(modelData.resetAt), "ddd d MMM, h:mm AP") }
                    IconButton { anchors.right: parent.right; icon: "close"; Accessible.name: "Remove this reminder"; enabled: !AiUsage.editing; onActivated: AiUsage.removeManual(modelData.provider) }
                }
            }
            Row {
                visible: AiUsage.prefs.reminders; spacing: Theme.space.s2
                LField { id: provider; width: 160; placeholder: "Another tool"; clearOnAccept: false }
                LField { id: at; width: 180; placeholder: Qt.formatDateTime(clock.date, "yyyy-MM-dd HH:mm"); clearOnAccept: false; onAccepted: AiUsage.setManual(provider.text, at.text) }
                ToolButton { label: "Add"; enabled: !AiUsage.editing && provider.text !== "" && at.text !== ""; onClicked: AiUsage.setManual(provider.text, at.text) }
            }
            LText { visible: AiUsage.manualError !== ""; width: parent.width; wrapMode: Text.Wrap; color: Theme.warning; text: AiUsage.manualError }
        }
    }
}

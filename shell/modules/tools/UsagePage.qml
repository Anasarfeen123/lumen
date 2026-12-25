import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

Flickable {
    id: root
    readonly property var quotaCards: {
        const out = [];
        for (const provider of ["Claude Code","Codex"]) {
            for (const minutes of [300,10080]) {
                const known = AiUsage.windows.find(w=>w.provider === provider && w.windowMinutes === minutes && !w.manual && !w.estimated)
                           || AiUsage.windows.find(w=>w.provider === provider && w.windowMinutes === minutes && !w.manual);
                out.push(known || {id:provider+":"+minutes,provider:provider,label:minutes===300?"5-hour":"Weekly",windowMinutes:minutes,usedPercent:null,resetAt:null,observedAt:null,source:provider==="Claude Code"?"Waiting for Claude's status-line data":"Waiting for a recorded Codex limit",estimated:false,missing:true});
            }
        }
        return out;
    }
    contentHeight: content.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Component.onCompleted: AiUsage.refresh(true)
    Column {
        id: content; width: parent.width; spacing: Theme.space.s4
        Flow {
            width: parent.width; spacing: Theme.space.s2
            ToolButton { label: AiUsage.busy ? "Refreshing…" : "Refresh"; glyph: "sync"; enabled: !AiUsage.busy; onClicked: AiUsage.refresh(true) }
            ToolButton { label: AiUsage.prefs.reminders ? "Reset reminders on" : "Reset reminders off"; glyph: "notifications"; primary: AiUsage.prefs.reminders; onClicked: AiUsage.prefs.reminders = !AiUsage.prefs.reminders }
            ToolButton { label: AiUsage.prefs.leadMinutes + " min before"; glyph: "timer"; onClicked: AiUsage.prefs.leadMinutes = AiUsage.prefs.leadMinutes === 5 ? 15 : AiUsage.prefs.leadMinutes === 15 ? 30 : 5 }
        }
        LText { visible: AiUsage.error !== ""; width: parent.width; wrapMode: Text.Wrap; color: Theme.warning; text: AiUsage.error }
        LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textSecondary; text: "Codex windows come from recorded account-limit metadata. Claude reports its 5-hour and weekly limits through its local status line. A ccusage fallback is labelled as an estimate. All usage reads stay local." }
        LText { visible: !AiUsage.data.ccusageInstalled; width: parent.width; wrapMode: Text.Wrap; color: Theme.warning; text: "ccusage is not installed. Codex's recorded limits and your own reminders still work." }
        LText { visible: !AiUsage.windows.length; width: parent.width; wrapMode: Text.Wrap; color: Theme.textMuted; text: AiUsage.busy ? "Reading local usage…" : "No reset window found yet. Use your CLI to record limits, or set a reset reminder below." }
        Grid {
            width: parent.width; columns: width >= 700 ? 2 : 1; spacing: Theme.space.s3
        Repeater {
            model: root.quotaCards
            Rectangle {
                id: windowCard
                required property var modelData
                width: (parent.width-parent.spacing*(parent.columns-1))/parent.columns; implicitHeight: body.implicitHeight+Theme.space.s4*2
                radius: Theme.radius.lg; color: Theme.surfaceElevated; border.width: 1; border.color: Theme.border
                Column {
                    id: body; x: Theme.space.s4; y: Theme.space.s4; width: parent.width-Theme.space.s4*2; spacing: Theme.space.s2
                    Row {
                        width: parent.width; spacing: Theme.space.s2
                        LIcon { icon: "hourglass_top"; color: Theme.accent; size: 22; anchors.verticalCenter: parent.verticalCenter }
                        LText { width: parent.width-34; role: "heading"; elide: Text.ElideRight; text: windowCard.modelData.provider + " · " + windowCard.modelData.label }
                    }
                    LText { role: "title"; color: Theme.accent; text: { clock.date; return windowCard.modelData.missing ? "Not reported yet" : AiUsage.remaining(windowCard.modelData.resetAt); } }
                    LText { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; visible: !windowCard.modelData.missing; text: (windowCard.modelData.estimated ? "Estimated block end · " : "Reset · ") + Qt.formatDateTime(new Date(windowCard.modelData.resetAt),"ddd d MMM, h:mm AP") }
                    Rectangle {
                        visible: windowCard.modelData.usedPercent !== null
                        width: parent.width; height: 5; radius: 3; color: Theme.border
                        Rectangle { height: parent.height; radius: 3; width: parent.width*Math.min(1,Math.max(0,(windowCard.modelData.usedPercent || 0)/100)); color: windowCard.modelData.usedPercent >= 90 ? Theme.warning : Theme.accent }
                    }
                    LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted; text: (windowCard.modelData.usedPercent !== null ? windowCard.modelData.usedPercent.toFixed(1)+"% used · " : "") + windowCard.modelData.source + (windowCard.modelData.observedAt ? " · observed " + Qt.formatDateTime(new Date(windowCard.modelData.observedAt),"d MMM, h:mm AP") : "") }
                    LText { visible: !windowCard.modelData.missing && !windowCard.modelData.manual && clock.date.getTime()-windowCard.modelData.observedAt>15*60000; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.warning; text: "This snapshot is old. Open the provider to obtain an updated limit." }
                    ToolButton { visible: !!windowCard.modelData.manual; label: "Remove reminder"; glyph: "close"; enabled: !AiUsage.editing; onClicked: AiUsage.removeManual(windowCard.modelData.provider) }
                }
            }
        }
        }
        Repeater {
            model: AiUsage.windows.filter(w=>w.manual)
            Row {
                required property var modelData
                spacing: Theme.space.s3
                LText { anchors.verticalCenter: parent.verticalCenter; text: modelData.provider + " · " + Qt.formatDateTime(new Date(modelData.resetAt),"ddd d MMM, h:mm AP") }
                ToolButton { label: "Remove reminder"; glyph: "close"; enabled: !AiUsage.editing; onClicked: AiUsage.removeManual(modelData.provider) }
            }
        }
        LText { role: "heading"; text: "Set a reset time yourself" }
        LText { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; text: "For Claude weekly limits, other tools, or a time shown in the provider's app. Enter the date and time in your local timezone." }
        Flow {
            width: parent.width; spacing: Theme.space.s2
            LField { id: provider; width: 160; placeholder: "Claude / Codex / other"; clearOnAccept: false }
            LField { id: at; width: 220; placeholder: Qt.formatDateTime(clock.date,"yyyy-MM-dd HH:mm"); clearOnAccept: false; onAccepted: AiUsage.setManual(provider.text,at.text) }
            ToolButton { label: "Save reminder"; glyph: "alarm_add"; primary: true; enabled: !AiUsage.editing; onClicked: AiUsage.setManual(provider.text,at.text) }
        }
        LText { visible: AiUsage.manualError !== ""; width: parent.width; wrapMode: Text.Wrap; color: Theme.warning; text: AiUsage.manualError }
        LText { role: "heading"; text: "This week's local usage" }
        LText { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; text: AiUsage.data.weeklyReport?.totals ? Number(AiUsage.data.weeklyReport.totals.totalTokens || 0).toLocaleString(Qt.locale(),"f",0) + " tokens, including cached tokens · ccusage" : "The weekly ccusage report appears after Refresh." }
        Repeater {
            model: AiUsage.data.weeklyReport?.weekly?.[0]?.agents ?? AiUsage.data.weeklyReport?.weekly ?? []
            LText { required property var modelData; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted; text: (modelData.agent || "All tools") + " · " + Number(modelData.totalTokens || 0).toLocaleString(Qt.locale(),"f",0) + " tokens this week" }
        }
        LText { role: "heading"; text: "Today's local usage" }
        LText { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; text: AiUsage.data.report?.totals ? Number(AiUsage.data.report.totals.totalTokens || 0).toLocaleString(Qt.locale(),"f",0) + " tokens, including cached tokens · ccusage" : "Use Claude, Codex or another supported CLI to populate the local report." }
        Repeater {
            model: AiUsage.data.report?.daily?.[0]?.agents ?? AiUsage.data.report?.daily ?? []
            LText { required property var modelData; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted; text: (modelData.agent || "All tools") + " · " + Number(modelData.totalTokens || 0).toLocaleString(Qt.locale(),"f",0) + " tokens" }
        }
        LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted; text: "Local totals may differ from account-wide usage. Reminders fire once before the recorded time and once when it is reached; they do not reset or redeem anything." }
    }
}

// Attendance: every course as a ring, with what you can miss (or must
// attend) this semester, when you're back at the minimum, its trend this week,
// and "what if I skip …" for the next days.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

AppPage {
    id: page
    title: "Attendance"
    subtitle: "You need " + Amazecc.cfg.threshold + "% in each"
    SystemClock { id: clock; precision: SystemClock.Minutes }
    property var skipDay: null
    readonly property var impact: skipDay ? Amazecc.skipImpact(skipDay) : []
    function impactOf(c) { return impact.find(x => x.course.id === c.id) ?? null; }

    function day(iso) { return iso ? Qt.formatDate(new Date(iso + "T12:00"), "ddd d MMM") : ""; }
    // the semester in a sentence: only while something is under the minimum
    readonly property var under: Study.attendance.filter(p => p.below)
    readonly property var lost: under.filter(p => p.needAll)
    LText {
        visible: page.under.length > 0
        width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary
        text: {
            const last = page.under.map(p => p.back ?? "").sort().pop();
            return (page.lost.length ? page.lost.map(p => Amazecc.courseName(p)).join(", ") + " can't reach " + Amazecc.cfg.threshold + "% any more. " : "")
                 + (page.lost.length < page.under.length ? (page.lost.length ? "The other " + (page.under.length - page.lost.length) : page.under.length === 1 ? "The one" : "All " + page.under.length)
                    + " under " + Amazecc.cfg.threshold + "% can still get back. Attend every class and it's done by " + page.day(last) + "." : "");
        }
    }

    // What if I skip …
    Row {
        visible: Amazecc.courses.some(c => c.total)
        spacing: Theme.space.s2
        LText { anchors.verticalCenter: parent.verticalCenter; role: "bodyStrong"; text: "What if I skip"; rightPadding: Theme.space.s1 }
        Repeater {
            model: {
                clock.date;
                const out = [], base = new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate());
                for (let i = 0; out.length < 5 && i < 10; i++) {
                    const d = new Date(base.getTime() + i * 86400000);
                    if (Amazecc.classesOn(d).length) out.push({ d, label: i === 0 ? "today" : i === 1 ? "tomorrow" : Qt.formatDate(d, "dddd") });
                }
                return out;
            }
            HoverTarget {
                required property var modelData
                readonly property bool on: page.skipDay && page.skipDay.getTime() === modelData.d.getTime()
                width: lbl.implicitWidth + 24; height: 30; radius: height / 2
                onClicked: page.skipDay = on ? null : modelData.d
                Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: parent.on ? Theme.withAlpha(Theme.warning, 0.16) : "transparent"
                            border.width: 1; border.color: parent.on ? Theme.withAlpha(Theme.warning, 0.5) : Theme.border }
                LText { id: lbl; anchors.centerIn: parent; color: parent.on ? Theme.warning : Theme.textSecondary; text: modelData.label }
            }
        }
    }

    LText { visible: !Amazecc.courses.some(c => c.total); color: Theme.textMuted; text: "No classes counted yet this semester." }

    Grid {
        visible: Amazecc.courses.some(c => c.total)
        width: parent.width
        columns: width > 900 ? 3 : 2
        columnSpacing: Theme.space.s6
        rowSpacing: Theme.space.s6
        Repeater {
            model: Amazecc.courses.slice().sort((a, b) => (a.pct ?? 101) - (b.pct ?? 101))
            Card {
                id: cc
                required property var modelData
                readonly property var plan: Study.plan(modelData.id)
                readonly property var hit: page.impactOf(modelData)
                readonly property real shownPct: hit ? hit.after : (modelData.pct ?? 0)
                readonly property string tone: !modelData.total ? "none" : shownPct < Amazecc.cfg.threshold ? "error" : shownPct < Amazecc.cfg.threshold + 5 ? "warning" : "normal"
                width: (parent.width - parent.columnSpacing * (parent.columns - 1)) / parent.columns
                Row {
                    width: parent.width
                    spacing: Theme.space.s4
                    Ring {
                        width: 64; height: 64; thickness: 5
                        value: cc.shownPct / 100
                        label: cc.modelData.total ? (cc.hit ? cc.hit.after.toFixed(1) : Math.round(cc.modelData.pct)) + "%" : "–"
                        labelSize: 15
                        color: cc.tone === "error" ? Theme.error : cc.tone === "warning" ? Theme.warning : Theme.accent
                    }
                    Column {
                        width: parent.width - 64 - parent.spacing
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        LText { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; role: "bodyStrong"; text: Amazecc.courseName(cc.modelData) }
                        LText { role: "caption"; color: Theme.textMuted; visible: !!cc.modelData.total; text: (cc.modelData.total ?  cc.modelData.attended + " of " + cc.modelData.total + " classes" : "") }
                        LText {
                            visible: text !== ""
                            width: parent.width; wrapMode: Text.Wrap; role: "caption"
                            color: cc.tone === "error" ? Theme.error : cc.tone === "warning" ? Theme.warning : Theme.textSecondary
                            text: !cc.modelData.total ? "No classes yet"
                                  : cc.hit ? "Skipping " + cc.hit.n + (cc.hit.n === 1 ? " class" : " classes") + ": " + cc.hit.before + "% → " + cc.hit.after.toFixed(1) + "%"
                                  : cc.modelData.pct < Amazecc.cfg.threshold ? (cc.plan?.needAll ? "Can't reach " + Amazecc.cfg.threshold + "% any more" + (cc.plan.endPct ? " · " + cc.plan.endPct + "% at best" : "")
                                        : cc.plan?.back ? "Back at " + Amazecc.cfg.threshold + "% on " + page.day(cc.plan.back) + " if you attend all" : "Attend the next " + Amazecc.needed(cc.modelData))
                                  : Amazecc.skippable(cc.modelData) === 0 ? "Don't miss the next one" : cc.plan?.left ? "" : "Can miss " + Amazecc.skippable(cc.modelData)
                        }
                        LText { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted
                                text: { const p = cc.plan; return !p?.left || p.needAll ? "" : p.canMiss === 0 ? "None to spare in the " + p.left + " left" : "Can miss " + p.canMiss + " of the " + p.left + " left"; } }
                        LText { visible: text !== ""; role: "caption"; color: Theme.textMuted; text: Amazecc.trendText(cc.modelData).replace(/^ · /, "") }
                    }
                }
            }
        }
    }
}

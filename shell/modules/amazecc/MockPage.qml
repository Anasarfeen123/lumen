// Mock test: real past questions against the clock, answered on paper. Then the
// answers appear and you mark yourself; weak topics come back at the start.
// Questions come from the course's mock.json (scripts/study.py mock); a course
// without one sits one of its past papers. A running test survives closing the app.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

AppPage {
    id: page
    property string course: Study.courses[0]?.code ?? ""
    property var info: null              // study.py mock: exams, history, weak
    property var test: null              // the one running
    property bool marking: false
    property var got: ({})               // question id → marks
    property bool warned: false
    property string error: ""
    readonly property var c: Study.courses.find(x => x.code === course) ?? null
    readonly property bool paper: !!test?.paper
    readonly property var questions: test?.questions ?? []
    readonly property real remaining: test ? test.started + test.minutes * 60000 - clock.now : 0
    readonly property real sum: Object.values(got).reduce((a, b) => a + b, 0)
    title: "Mock test"
    subtitle: test ? c?.title + " · " + test.exam : ""

    onCourseChanged: load()
    Component.onCompleted: load()
    function load() {
        test = null; info = null; marking = false; got = {}; error = "";
        const code = course;
        if (code) Study.run(["mock", code, "FAT", "--resume"], r => { if (code !== page.course) return; page.info = r; page.test = r.test ?? null; page.warned = page.remaining <= 0; });
    }
    function start(exam) {
        error = "";
        Study.run(["mock", course, exam], r => {
            if (!r.ok) { page.error = r.error ?? "That didn't work."; return; }
            page.got = {}; page.marking = false; page.warned = false; page.test = r.test; page.contentY = 0;
            if (r.test.paper) Quickshell.execDetached(["xdg-open", r.test.paper]);
        });
    }
    function finish() { marking = true; contentY = 0; }
    function mark(id, n) { const g = Object.assign({}, got); g[id] = n; got = g; }
    function save() {
        const rows = paper ? [{ id: test.paperId, topic: "", marks: test.marks, got: got.paper ?? 0 }]
                           : questions.map(q => ({ id: q.id, topic: q.topic, marks: q.marks, got: got[q.id] ?? 0 }));
        if (paper) { const p = Study.papers.find(x => x.id === test.paperId); if (p) Study.setDone(p, true); }
        Study.run(["mockdone", JSON.stringify(rows)], () => { page.load(); page.contentY = 0; });
    }
    function leave() { Study.run(["mockdone"], () => page.load()); }
    function clockText(ms) {
        const s = Math.max(0, Math.ceil(ms / 1000)), h = Math.floor(s / 3600);
        const two = n => String(n).padStart(2, "0");
        return (h ? h + ":" + two(Math.floor(s / 60) % 60) : Math.floor(s / 60)) + ":" + two(s % 60);
    }
    Timer {
        id: clock
        property real now: Date.now()
        interval: 1000; repeat: true; triggeredOnStart: true
        running: !!page.test && !page.marking && page.visible
        onTriggered: {
            now = Date.now();
            if (page.remaining <= 0 && !page.warned) { page.warned = true; Quickshell.execDetached(["notify-send", "-a", "Lumen", "Time's up", page.test.exam + " · " + (page.c?.title ?? "")]); }
        }
    }

    // ── before ──
    CoursePicker { visible: !page.test; current: page.course; onPicked: id => page.course = id }
    Repeater {
        model: page.test || !page.info ? [] : [{ id: "CAT 1", t: "Modules 1 and 2" }, { id: "CAT 2", t: "Modules 3 and 4" }, { id: "FAT", t: "Every module" }]
        Item {
            id: ex
            required property var modelData
            readonly property bool bank: page.info?.exams?.[modelData.id] ?? false
            readonly property int papers: Study.papersFor(page.course, modelData.id).filter(p => p.exists).length
            width: parent.width; height: 48
            Column {
                anchors { left: parent.left; right: go.left; verticalCenter: parent.verticalCenter }
                LText { role: "bodyStrong"; text: ex.modelData.id + (ex.modelData.id === "FAT" ? " · 100 marks, 3 hours" : " · 50 marks, 90 minutes") }
                LText { width: parent.width; elide: Text.ElideRight; role: "caption"; color: Theme.textMuted
                        text: ex.bank ? ex.modelData.t + ", past questions with answers" : ex.papers ? "A whole past paper, without answers" : "No papers for this one yet" }
            }
            CollegeButton { id: go; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: "Start"; icon: "play_arrow"; enabled: ex.bank || ex.papers > 0; onActivated: page.start(ex.modelData.id) }
        }
    }
    LText { visible: page.error !== ""; color: Theme.error; text: page.error }
    Card {
        visible: !page.test && (page.info?.weak ?? []).length > 0
        width: parent.width; title: "Practise these again"
        LText { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; text: (page.info?.weak ?? []).join(", ") }
    }
    Card {
        visible: !page.test && (page.info?.history ?? []).length > 0
        width: parent.width; title: "Your tests"
        Column {
            width: parent.width; spacing: Theme.space.s2
            Repeater {
                model: (page.info?.history ?? []).slice(-8).reverse()
                Item {
                    id: h
                    required property var modelData
                    width: parent.width; height: 24
                    LText { width: 90; role: "bodyStrong"; text: h.modelData.exam }
                    LText { x: 90; text: +h.modelData.got.toFixed(1) + " of " + h.modelData.marks }
                    LText { anchors.right: parent.right; role: "caption"; color: Theme.textMuted; text: h.modelData.minutes + " min · " + Qt.formatDate(new Date(h.modelData.at), "d MMM") }
                }
            }
        }
    }

    // ── the clock, or your marks ──
    Item {
        visible: !!page.test
        width: parent.width; height: 56
        Column {
            anchors.verticalCenter: parent.verticalCenter
            LText { role: "panelTitle"; font.features: ({ "tnum": 1 })
                    color: !page.marking && page.remaining <= 0 ? Theme.error : Theme.text
                    text: page.marking ? +page.sum.toFixed(1) + " of " + (page.test?.marks ?? 0) : page.remaining <= 0 ? "Time's up" : page.clockText(page.remaining) }
            LText { role: "caption"; color: Theme.textMuted
                    text: page.marking ? "Give yourself marks, then save" : page.paper ? "The paper is open in your PDF reader. Write on paper." : "Write your answers on paper" }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: Theme.space.s2
            CollegeButton { visible: page.paper; text: "Open the paper"; icon: "picture_as_pdf"; onActivated: Quickshell.execDetached(["xdg-open", page.test.paper]) }
            CollegeButton { visible: !page.marking; text: "Give up"; onActivated: page.leave() }
            CollegeButton { visible: !page.marking; text: page.paper ? "I'm done" : "Show answers"; icon: "done_all"; selected: true; onActivated: page.finish() }
            CollegeButton { visible: page.marking; text: "Save"; icon: "check"; selected: true
                            enabled: page.paper ? page.got.paper !== undefined : page.questions.every(q => page.got[q.id] !== undefined); onActivated: page.save() }
        }
    }
    component Marks: Flow {
        id: ms
        property string qid
        property real of: 10
        width: parent.width; spacing: Theme.space.s1
        Repeater {
            model: 6
            CollegeButton { required property int index; readonly property real n: ms.of * index / 5
                            text: String(+n.toFixed(1)); selected: page.got[ms.qid] === n; onActivated: page.mark(ms.qid, n) }
        }
    }
    Marks { visible: page.marking && page.paper; qid: "paper"; of: page.test?.marks ?? 100 }

    // ── the questions ──
    Repeater {
        model: page.questions
        Column {
            id: q
            required property var modelData
            required property int index
            width: parent.width; spacing: Theme.space.s3
            Item {
                width: parent.width; height: 24
                LText { role: "heading"; text: "Question " + (q.index + 1) }
                LText { anchors { right: parent.right; verticalCenter: parent.verticalCenter } role: "caption"; color: Theme.textMuted
                        text: q.modelData.marks + " marks" + (page.marking ? " · " + q.modelData.topic + " · " + q.modelData.source : " · about " + Math.round(q.modelData.marks * page.test.minutes / page.test.marks) + " min") }
            }
            LText { width: parent.width; wrapMode: Text.Wrap; textFormat: Text.MarkdownText; text: q.modelData.q }
            Rectangle { visible: page.marking; width: parent.width; height: 1; color: Theme.border }
            LText { visible: page.marking; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.MarkdownText; color: Theme.textSecondary; text: page.marking ? q.modelData.a : "" }
            Marks { visible: page.marking; qid: q.modelData.id; of: q.modelData.marks }
        }
    }
}

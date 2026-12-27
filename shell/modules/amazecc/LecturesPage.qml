// Lectures: your teacher's lecture plan from VTOP (each class's date and
// topic), what's been covered, the classes you missed and their topics; the
// syllabus PDFs; a module checklist for revision.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services

AppPage {
    id: page
    property string course: Study.courses[0]?.code ?? ""
    property var plan: ({})                 // lectures.json
    property var syllabi: []
    readonly property var c: Study.courses.find(x => x.code === course) ?? null
    readonly property var allRows: plan[course]?.rows ?? []
    property string show: ""                 // "" | covered | coming | missed | theory | lab
    property string query: ""
    readonly property var rows: allRows.filter(r => {
        const q = query.trim().toLowerCase();
        return (!q || q.split(/\s+/).every(w => (r.topic + " " + r.slot + " " + r.date).toLowerCase().includes(w)))
            && (show === "" || (show === "covered" && r.date <= today) || (show === "coming" && r.date > today)
                || (show === "missed" && missedTopics.includes(r.topic)) || (show === r.kind));
    })
    readonly property var missedTopics: [].concat(...Study.missed.filter(m => m.code === course).map(m => m.topics))
    readonly property var modules: c?.modules ?? ({})
    title: "Lectures"
    subtitle: allRows.length ? allRows.filter(r => r.date <= today).length + " of " + allRows.length + " classes covered" : ""
    readonly property string today: Qt.formatDate(new Date(), "yyyy-MM-dd")
    onCourseChanged: { findSyllabi(); loadFiles(); }
    onCChanged: findSyllabi()                // (the course list loads a moment after the page)
    Component.onCompleted: { load(); findSyllabi(); loadFiles(); }
    function load() { reader.running = true; }
    function findSyllabi() {
        if (!c?.folder) { syllabi = []; return; }
        finder.command = ["sh", "-c", 'ls -1 "$1"/Syllabus/*.pdf 2>/dev/null', "sh", c.folder];
        finder.running = true;
    }
    Process {
        id: reader
        command: ["cat", (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lumen/study/lectures.json"]
        stdout: StdioCollector { onStreamFinished: { try { page.plan = JSON.parse(text); } catch (e) {} } }
    }
    // the files your teacher put on VTOP (asked for with the lecture plan)
    property var files: []
    property bool filesBusy: false
    property string filesNote: ""
    property bool allFiles: false
    // folded: the latest few up to today (before the first class, the first few)
    readonly property var shownFiles: {
        const past = files.filter(f => f.date <= today);
        return allFiles || files.length <= 6 ? files : past.length ? past.slice(-5) : files.slice(0, 5);
    }
    readonly property var newFiles: files.filter(f => !f.exists)
    function loadFiles() { const code = course; filesNote = ""; files = []; allFiles = false; if (code) Study.run(["materials", code], r => { if (code === course) files = r.files ?? []; }); }
    function getFiles(id) {
        const code = course;
        filesBusy = true; filesNote = "";
        Study.run(["materials", code, "--get", id], r => {
            filesBusy = false;
            if (code !== course) return;
            if (r.files) files = r.files;
            filesNote = r.ok ? "" : "Couldn't save " + ((r.saved ?? []).length ? "some of them" : "it") + ". " + (r.error ?? "");
            if (id !== "all" && r.saved?.length) Quickshell.execDetached(["xdg-open", r.saved[0]]);
        });
    }
    Process {
        id: finder
        stdout: StdioCollector { onStreamFinished: page.syllabi = text.split("\n").filter(x => x) }
    }

    headerRight: [
        CollegeButton { text: Study.lecturesBusy ? "Asking VTOP…" : "Update from VTOP"; icon: "sync"; enabled: !Study.lecturesBusy; onActivated: Study.syncLectures(true) }
    ]

    Connections { target: Study; function onLecturesBusyChanged() { if (!Study.lecturesBusy) { page.load(); page.findSyllabi(); page.loadFiles(); } } }

    CoursePicker { current: page.course; onPicked: id => page.course = id }

    // syllabus + modules
    Card {
        width: parent.width; title: "Syllabus"; icon: "list_alt"
        Column {
            width: parent.width; spacing: Theme.space.s2
            Flow {
                width: parent.width; spacing: Theme.space.s2
                LText { visible: page.syllabi.length === 0; color: Theme.textMuted; text: "No syllabus PDF in this course's Syllabus folder yet — Update from VTOP fetches it." }
                Repeater {
                    model: page.syllabi
                    CollegeButton { required property string modelData; icon: "picture_as_pdf"; text: modelData.replace(/^.*\//, "").replace(/\.pdf$/, ""); onActivated: Quickshell.execDetached(["xdg-open", modelData]) }
                }
            }
            LText { role: "caption"; color: Theme.textMuted; text: "Modules revised — tick them as you go:" }
            Flow {
                width: parent.width; spacing: Theme.space.s2
                Repeater {
                    model: 7
                    CollegeButton {
                        required property int index
                        readonly property bool on: !!page.modules[String(index + 1)]
                        text: "Module " + (index + 1); icon: on ? "check_circle" : "radio_button_unchecked"; selected: on
                        onActivated: Study.run(on ? ["module", page.course, String(index + 1), "--undo"] : ["module", page.course, String(index + 1)], () => Study.refresh())
                    }
                }
            }
        }
    }

    // the teacher's files
    Card {
        visible: page.files.length > 0
        width: parent.width; title: "From your teacher"; icon: "folder_shared"
        headerRight: CollegeButton { visible: page.newFiles.length > 0; icon: "download"; enabled: !page.filesBusy
                                     text: page.filesBusy ? "Saving…" : page.newFiles.length === 1 ? "Save it" : "Save all " + page.newFiles.length; onActivated: page.getFiles("all") }
        Column {
            width: parent.width; spacing: 2
            LText { visible: page.filesNote !== ""; width: parent.width; wrapMode: Text.Wrap; color: Theme.error; text: page.filesNote }
            Repeater {
                model: page.shownFiles
                Item {
                    id: mf
                    required property var modelData
                    width: parent.width; height: 42
                    LText { width: 88; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.textMuted
                            text: mf.modelData.date ? Qt.formatDate(new Date(mf.modelData.date + "T12:00"), "ddd d MMM") : "" }
                    LText { x: 100; width: parent.width - x - fb.width - Theme.space.s3; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                            text: (mf.modelData.topic || mf.modelData.label) + (/\bI[IVX]+$|\bV$/.test(mf.modelData.label) ? " · " + mf.modelData.label : "") }
                    CollegeButton { id: fb; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    enabled: mf.modelData.exists || !page.filesBusy; text: mf.modelData.exists ? "Open" : "Save and open"
                                    onActivated: mf.modelData.exists ? Quickshell.execDetached(["xdg-open", mf.modelData.path]) : page.getFiles(String(mf.modelData.id)) }
                }
            }
            CollegeButton { visible: page.files.length > 6; text: page.allFiles ? "Show fewer" : "Show all " + page.files.length; onActivated: page.allFiles = !page.allFiles }
        }
    }

    // search and filter the plan
    Row {
        visible: page.allRows.length > 0
        width: parent.width; spacing: Theme.space.s2
        LField { width: 300; icon: "search"; placeholder: "Search topics: normalization, B+ tree…"; clearOnAccept: false; input.onTextEdited: page.query = text }
        Repeater {
            model: [{ id: "", t: "All" }, { id: "covered", t: "Covered" }, { id: "coming", t: "Coming" }, { id: "missed", t: "You missed" }, { id: "theory", t: "Theory" }, { id: "lab", t: "Lab" }]
            CollegeButton { required property var modelData; anchors.verticalCenter: parent.verticalCenter; text: modelData.t; selected: page.show === modelData.id; onActivated: page.show = modelData.id }
        }
    }
    // the plan
    Card {
        width: parent.width; title: page.rows.length === page.allRows.length ? "Lecture plan" : page.rows.length + " of " + page.allRows.length + " classes"; icon: "event_note"
        headerRight: LText { role: "caption"; color: Theme.textMuted; visible: page.missedTopics.length > 0; text: page.missedTopics.length + " missed — marked" }
        Column {
            width: parent.width; spacing: 1
            LText { visible: page.allRows.length > 0 && page.rows.length === 0; color: Theme.textMuted; text: "Nothing matches." }
            LText { visible: page.allRows.length === 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.textMuted
                    text: page.plan[page.course]?.missing ? page.plan[page.course].missing + " — your syllabus and past papers are still here." : "Not fetched yet — Update from VTOP." }
            Repeater {
                model: page.rows
                Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool past: modelData.date <= page.today
                    readonly property bool missed: page.missedTopics.includes(modelData.topic)
                    width: parent.width; height: Math.max(30, tl.implicitHeight + 10); radius: Theme.radius.sm
                    color: missed ? Theme.withAlpha(Theme.warning, 0.1) : index % 2 ? Theme.withAlpha(Theme.text, 0.025) : "transparent"
                    Row {
                        anchors { left: parent.left; leftMargin: Theme.space.s2; right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: Theme.space.s3
                        LText { width: 88; role: "caption"; color: Theme.textMuted; text: Qt.formatDate(new Date(modelData.date + "T12:00"), "ddd d MMM") }
                        LText { width: 46; role: "caption"; color: Theme.textMuted; text: modelData.slot }
                        LText { id: tl; width: parent.width - 88 - 46 - 90 - 3 * Theme.space.s3; wrapMode: Text.Wrap; role: "body"
                                color: past ? Theme.text : Theme.textMuted; text: modelData.topic }
                        LText { width: 90; role: "caption"; horizontalAlignment: Text.AlignRight
                                color: missed ? Theme.warning : Theme.textMuted; text: missed ? "you missed it" : modelData.kind === "lab" ? "lab" : "" }
                    }
                }
            }
        }
    }
}

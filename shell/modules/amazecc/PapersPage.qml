// Past papers: every paper Lumen found for your courses (five collections) and
// the ones in your own folders. Search, filter by subject, exam, year, source
// and what you've done; sort; tick practised papers; add your own (button or
// drop files on the page); count which topics come up; ask Halo.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

AppPage {
    id: page
    property string course: ""             // a course code, or "" for all
    property string exam: ""                // "", "CAT 1", "CAT 2", "FAT", "Other"
    property string year: ""
    property string source: ""              // "", "mine", "MIC", "ExamCooker", "AmazeCC", "GitHub"
    property string status: ""              // "", "todo", "done"
    property bool keysOnly: false
    property string sort: "newest"          // newest | oldest | exam
    property string query: ""
    property var topics: null
    property bool topicsBusy: false
    property string note: ""
    title: "Past papers"
    subtitle: all.length ? all.length + (all.length === 1 ? " paper · " : " papers · ") + all.filter(p => p.done).length + " practised" : ""
    readonly property string fetched: {
        const t = Study.overview.pyqFetchedAt ?? 0, m = Math.round((Date.now() - t) / 60000);
        return !t ? "never" : m < 60 ? m + " min ago" : m < 1440 ? Math.round(m / 60) + " h ago" : Math.round(m / 1440) + " d ago";
    }
    function srcKind(p) { return p.source === "your folder" ? "mine" : /exam ?cooker/i.test(p.source) ? "ExamCooker" : /github/i.test(p.source) ? "GitHub" : p.source === "AmazeCC" ? "AmazeCC" : "MIC"; }
    function examKind(p) { return ["CAT 1", "CAT 2", "FAT"].includes(p.exam) ? p.exam : "Other"; }
    readonly property var all: Study.papers.filter(p => p.exists)
    // each filter's options count what the OTHER filters leave, so a chip never leads to nothing
    function pass(p, skip) {
        const q = page.query.trim().toLowerCase();
        return (skip === "course" || !course || p.code === course)
            && (skip === "exam" || !exam || examKind(p) === exam)
            && (skip === "year" || !year || String(p.year) === year)
            && (skip === "source" || !source || srcKind(p) === source)
            && (skip === "status" || !status || (status === "done") === !!p.done)
            && (!keysOnly || !!p.key)
            && (!q || q.split(/\s+/).every(w => [p.exam, p.year, p.slot, p.course, p.code, p.source, p.sourceTitle ?? "", p.path.replace(/^.*\//, "")].join(" ").toLowerCase().includes(w)));
    }
    readonly property var list: all.filter(p => pass(p, "")).sort((a, b) =>
        sort === "exam" ? (a.code.localeCompare(b.code) || examKind(a).localeCompare(examKind(b)) || String(b.year).localeCompare(String(a.year)))
        : sort === "oldest" ? (String(a.year || "9").localeCompare(String(b.year || "9")) || a.exam.localeCompare(b.exam))
        : (String(b.year).localeCompare(String(a.year)) || a.exam.localeCompare(b.exam)))
    readonly property var years: [...new Set(all.filter(p => pass(p, "year")).map(p => String(p.year)).filter(y => y))].sort().reverse()
    function count(f, v) { return all.filter(p => pass(p, f) && (f === "course" ? (!v || p.code === v) : f === "exam" ? (!v || examKind(p) === v) : f === "source" ? (!v || srcKind(p) === v) : f === "status" ? (!v || (v === "done") === !!p.done) : true)).length; }
    function clear() { course = ""; exam = ""; year = ""; source = ""; status = ""; keysOnly = false; query = ""; search.text = ""; }
    readonly property bool filtered: !!(course || exam || year || source || status || keysOnly || query)
    onCourseChanged: { topics = null; showPack(); }
    Connections { target: Study; function onOverviewChanged() { page.showPack(); } }
    // a course with a checked topic table shows it at once; counting waits for the button (it may OCR scans)
    function showPack() { if (course && !topics && !topicsBusy && Study.courses.find(c => c.code === course)?.pack) countTopics(); }
    function countTopics() {
        const code = course;
        topicsBusy = true;
        Study.run(["topics", code], r => { topicsBusy = false; if (code === course) topics = r; else showPack(); });
    }
    Component.onCompleted: if (!Study.papers.length) Study.refresh()

    // adding your own papers: to the chosen course, or ask which
    property var pending: []
    function add(paths) {
        const files = paths.map(p => p.replace(/^file:\/\//, "")).map(p => decodeURIComponent(p)).filter(p => /\.(pdf|png|jpe?g)$/i.test(p));
        if (!files.length) { note = "Only PDFs and photos can be added."; return; }
        if (!course) { pending = files; note = "Which subject are these for? Pick one above, then they're added."; return; }
        Study.run(["addpaper", course].concat(files), r => { page.note = r.ok ? r.added.length + " added to " + (Study.courses.find(c => c.code === page.course)?.title ?? "") + " · Exams & Question Papers/Added" : (r.error ?? "Couldn't add them"); Study.refresh(); });
        pending = [];
    }
    Connections { target: page; function onCourseChanged() { if (page.pending.length && page.course) page.add(page.pending); } }

    headerRight: [
        CollegeButton { text: "Add papers"; icon: "upload_file"; onActivated: Study.run(["pick", "Add past papers"], r => { if (r.paths?.length) page.add(r.paths); }) },
        CollegeButton { text: Study.syncing ? "Checking…" : "Check collections"; icon: "download"; enabled: !Study.syncing; onActivated: Study.syncPapers(true) }
    ]

    // drop files anywhere on the page
    DropArea {
        z: 10
        parent: page
        anchors.fill: parent
        keys: ["text/uri-list"]
        onEntered: page.note = "Drop to add " + (page.course ? "to " + (Study.courses.find(c => c.code === page.course)?.title ?? "") : "— then pick the subject")
        onExited: page.note = ""
        onDropped: d => page.add(d.urls.map(u => u.toString()))
    }

    // search and filters (a handful of papers needs none of it)
    Flow {
        visible: page.all.length > 5 || page.filtered
        width: parent.width; spacing: Theme.space.s2
        LField { id: search; width: 280; icon: "search"; placeholder: "Search papers"; clearOnAccept: false
                 input.onTextEdited: page.query = text; onAccepted: t => page.query = t }
        CoursePicker { width: 240; any: "Every course"; current: page.course; onPicked: id => page.course = id
                       detail: c => page.count("course", c.code) + " papers" }
        Pick { any: "Any exam"; field: "exam"; values: ["CAT 1", "CAT 2", "FAT", "Other"].map(e => ({ id: e, label: e })); current: page.exam; onPicked: id => page.exam = id }
        Pick { any: "Any year"; field: "year"; values: page.years.map(y => ({ id: y, label: y })); current: page.year; onPicked: id => page.year = id }
        Pick { any: "Any source"; field: "source"; width: 150; current: page.source; onPicked: id => page.source = id
               values: [{ id: "mine", label: "Your folders" }, { id: "MIC", label: "MIC / vhelp" }, { id: "ExamCooker", label: "ExamCooker" }, { id: "AmazeCC", label: "AmazeCC" }, { id: "GitHub", label: "GitHub" }] }
        Pick { any: "All papers"; field: "status"; width: 150; values: [{ id: "todo", label: "To practise" }, { id: "done", label: "Practised" }]; current: page.status; onPicked: id => page.status = id }
        LDropdown { width: 150; options: [{ id: "newest", label: "Newest first" }, { id: "oldest", label: "Oldest first" }, { id: "exam", label: "By exam" }]; current: page.sort; onPicked: id => page.sort = id }
        CollegeButton { height: 34; text: "With answer key"; selected: page.keysOnly; onActivated: page.keysOnly = !page.keysOnly }
        CollegeButton { height: 34; visible: page.filtered; text: "Clear"; icon: "close"; onActivated: page.clear() }
    }
    component Pick: LDropdown {
        property string any: ""
        property string field: ""
        property var values: []
        width: 130
        options: [{ id: "", label: any }].concat(values.map(v => Object.assign({}, v, field === "year" ? {} : { detail: page.count(field, v.id) + " papers" })))
    }
    LText { visible: page.note !== ""; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.accent; text: page.note }

    // which topics come up (one subject): a checked table when the course has one
    // (topics.json next to its revision notes), else counted from the papers
    Card {
        id: tc
        visible: !!page.course
        width: parent.width; title: "What comes up"; icon: "insights"
        readonly property bool pack: page.topics?.source === "pack"
        readonly property bool counted: (page.topics?.papersRead ?? 0) > 0
        property bool all: false
        // the exam picked in the filter above, else the FAT and both CATs together
        readonly property string ex: ["FAT", "CAT 1", "CAT 2"].includes(page.exam) ? page.exam : ""
        readonly property int of: ex && page.topics?.of ? page.topics.of[ex] : page.topics?.papersRead ?? 0
        function total(t) { return ex && t.of ? t.of[ex] : of; }
        function hits(t) { return ex ? (t.by?.[ex] ?? 0) : t.papers; }
        // both exams together: a FAT weighs as much as three CATs, the order the table is in
        function weight(t) { return 3 * (t.by?.["FAT"] ?? 0) + (t.by?.["CAT 1"] ?? 0) + (t.by?.["CAT 2"] ?? 0); }
        function share(t) { return tc.pack && !tc.ex ? tc.weight(t) / Math.max(1, tc.weight(page.topics.topics[0])) : tc.hits(t) / Math.max(1, tc.total(t)); }
        function count(t) {
            if (!tc.pack || tc.ex) return tc.hits(t) + " of " + tc.total(t);
            const cat = t.papers - t.by["FAT"];
            return [t.by["FAT"] ? t.by["FAT"] + " FAT" : "", cat ? cat + " CAT" : ""].filter(x => x).join(" · ");
        }
        readonly property var rows: {
            const list = (page.topics?.topics ?? []).filter(t => !tc.counted || tc.hits(t) > 0);
            return tc.ex ? list.sort((a, b) => tc.hits(b) - tc.hits(a)) : list;      // (unfiltered: already in study order)
        }
        headerRight: Row {
            spacing: Theme.space.s2
            CollegeButton { visible: !tc.pack; text: page.topicsBusy ? "Reading the papers…" : page.topics ? "Count again" : "Count topics"; icon: "bar_chart"; enabled: !page.topicsBusy
                            onActivated: page.countTopics() }
            CollegeButton { text: "Ask Halo"; icon: "auto_awesome"; visible: page.list.length > 0
                            onActivated: { Ai.askAboutFiles(page.list.slice(0, 5).map(p => p.path));
                                           Qt.callLater(() => Ai.send("These are past exam papers for " + (Study.courses.find(c => c.code === page.course)?.title ?? "my course") + ". Which topics and question types come up most often? Then give me a short revision checklist, most likely first.")); } }
        }
        Column {
            width: parent.width; spacing: Theme.space.s2
            Flow {
                visible: tc.pack && (page.topics.guides ?? []).length > 0
                width: parent.width; spacing: Theme.space.s2
                Repeater {
                    model: tc.pack ? page.topics.guides : []
                    CollegeButton { required property string modelData; icon: "picture_as_pdf"
                                    text: modelData.replace(/^.*\//, "").replace(/\.pdf$/, "").replace(/_/g, " "); onActivated: Quickshell.execDetached(["xdg-open", modelData]) }
                }
            }
            LText {
                width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted
                visible: text !== ""
                text: !page.topics ? (page.topicsBusy ? "" : "Counts how many of this subject's papers ask each topic.")
                    : !page.topics.topics?.length ? "No lecture plan or syllabus to count with yet."
                    : tc.pack ? (tc.ex ? "Counted in " + tc.of + " " + tc.ex + " papers." : "Counted in " + page.topics.of["FAT"] + " FAT, " + page.topics.of["CAT 1"] + " CAT 1 and " + page.topics.of["CAT 2"] + " CAT 2 papers. Study from the top.")
                    : !tc.counted ? "No papers to count in yet. These are the topics in the syllabus."
                    : "Topics from " + (page.topics.source === "syllabus" ? "the syllabus" : "your teacher's plan") + ", found in " + page.topics.papersRead + (page.topics.papersRead === 1 ? " paper." : " papers.")
            }
            LText { visible: tc.counted && tc.rows.length === 0 && (page.topics?.topics.length ?? 0) > 0; color: Theme.textMuted; text: "None of the topics is in these papers." }
            Repeater {
                model: tc.all ? tc.rows : tc.rows.slice(0, 10)
                Item {
                    id: tr
                    required property var modelData
                    width: parent.width; height: Math.max(24, tcol.implicitHeight + (tc.pack ? 6 : 0))
                    Rectangle {
                        id: bar
                        visible: tc.counted
                        y: 8; width: 96; height: 6; radius: height / 2; color: Theme.withAlpha(Theme.text, 0.08)
                        Rectangle { width: parent.width * Math.min(1, tc.share(tr.modelData)); height: parent.height; radius: height / 2; color: Theme.withAlpha(Theme.text, 0.55) }
                    }
                    LText { id: cnt; visible: tc.counted; x: 108; y: 2; width: 92; role: "caption"; color: Theme.textMuted; text: tc.count(tr.modelData) }
                    Column {
                        id: tcol
                        x: tc.counted ? 208 : 0; width: parent.width - x - 84
                        LText { width: parent.width; elide: Text.ElideRight; role: tc.pack ? "bodyStrong" : "body"; text: tr.modelData.topic }
                        LText { visible: text !== ""; width: parent.width; elide: Text.ElideRight; role: "caption"; color: Theme.textMuted
                                text: [tr.modelData.asks ?? "", typeof tr.modelData.book === "string" && !tr.modelData.book.startsWith("not") ? tr.modelData.book : ""].filter(x => x).join(" · ") }
                    }
                    LText { anchors.right: parent.right; y: 2; role: "caption"; color: Theme.textMuted
                            text: tr.modelData.marks ? tr.modelData.marks + " marks" : tr.modelData.module ? "Module " + tr.modelData.module : "" }
                }
            }
            CollegeButton { visible: tc.rows.length > 10; text: tc.all ? "Show fewer" : "Show all " + tc.rows.length; onActivated: tc.all = !tc.all }
            LText { visible: tc.pack && (page.topics.new ?? []).length > 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary
                    text: tc.pack ? "New in the syllabus, not asked yet: " + (page.topics.new ?? []).map(t => t.topic).join(", ") + "." : "" }
        }
    }

    // the papers, grouped by subject
    LText { visible: page.list.length === 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.textMuted
            text: page.filtered ? "Nothing matches these filters." : page.course ? "No papers for this subject in any collection yet — Lumen checks every day. Add your own with Add papers, or drop files here."
                                : "No past papers yet. Check the collections, or drop your own files here." }
    Repeater {
        model: [...new Set(page.list.map(p => p.code))]
        Card {
            id: grp
            required property string modelData
            readonly property var rows: page.list.filter(p => p.code === modelData)
            width: parent.width
            title: Study.courses.find(c => c.code === modelData)?.title ?? modelData
            icon: "description"
            headerRight: LText { role: "caption"; color: Theme.textMuted; text: grp.rows.filter(p => p.done).length + " of " + grp.rows.length + " practised" }
            Column {
                width: parent.width; spacing: 2
                Repeater {
                    model: grp.rows
                    Item {
                        id: row
                        required property var modelData
                        width: parent.width; height: 40
                        HoverTarget {
                            id: tick
                            width: 28; height: 28; radius: height / 2; anchors.verticalCenter: parent.verticalCenter
                            onClicked: Study.setDone(row.modelData, !row.modelData.done)
                            LIcon { anchors.centerIn: parent; icon: row.modelData.done ? "check_circle" : "radio_button_unchecked"; fill: row.modelData.done ? 1 : 0; size: 20
                                    color: row.modelData.done ? Theme.success : Theme.textMuted }
                        }
                        HoverTarget {
                            anchors { left: tick.right; leftMargin: Theme.space.s2; right: acts.left; rightMargin: Theme.space.s2; top: parent.top; bottom: parent.bottom }
                            radius: Theme.radius.sm
                            onClicked: Quickshell.execDetached(["xdg-open", row.modelData.path])
                            Column {
                                anchors { left: parent.left; leftMargin: Theme.space.s2; verticalCenter: parent.verticalCenter; right: parent.right }
                                LText { width: parent.width; elide: Text.ElideRight; role: "bodyStrong"; color: row.modelData.done ? Theme.textMuted : Theme.text
                                        text: row.modelData.exam + (row.modelData.year ? " " + row.modelData.year : "") + (row.modelData.slot ? " · slot " + row.modelData.slot : "") }
                                LText { width: parent.width; elide: Text.ElideMiddle; role: "caption"; color: Theme.textMuted
                                        text: row.modelData.source === "your folder" ? "Your folder · " + row.modelData.path.replace(/^.*\/Exams & Question Papers\//, "")
                                                                                    : (row.modelData.sourceTitle ? row.modelData.sourceTitle.replace(/^.*\//, "") + " · " : "") + row.modelData.source }
                            }
                        }
                        Row {
                            id: acts
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: Theme.space.s1
                            CollegeButton { visible: !!row.modelData.key; text: "Answer key"; icon: "key"; onActivated: Quickshell.execDetached(["xdg-open", row.modelData.key]) }
                            HoverTarget { width: 30; height: 30; radius: height / 2; onClicked: Quickshell.execDetached(["xdg-open", row.modelData.path.replace(/\/[^/]*$/, "")])
                                          LIcon { anchors.centerIn: parent; icon: "folder_open"; size: 17; color: Theme.textSecondary } }
                            HoverTarget { width: 30; height: 30; radius: height / 2
                                          onClicked: { Ai.askAboutFiles([row.modelData.path]); Qt.callLater(() => Ai.send("Help me practise this past paper: for each question give the key idea and a short solution sketch.")); }
                                          LIcon { anchors.centerIn: parent; icon: "auto_awesome"; size: 17; color: Theme.textSecondary } }
                        }
                    }
                }
            }
        }
    }
}

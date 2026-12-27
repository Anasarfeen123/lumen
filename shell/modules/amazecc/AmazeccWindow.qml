// The AmazeCC app window (shell/amazecc.qml): your college at a glance and in
// depth, from the same data Halo, the planner and the lock screen use
// (services/Amazecc.qml — VTOP through your own amazecc-api).
//   sidebar   six sections, like Settings; a section's pages are its tabs.
//             At the foot: your account, when it last synced, and Sync
//   Ctrl+Tab changes page · Ctrl+R sync · Esc or Ctrl+W closes
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

FloatingWindow {
    id: win
    title: "AmazeCC"
    property string page: "overview"
    implicitWidth: 1120
    implicitHeight: 780
    minimumSize: Qt.size(900, 600)
    color: Theme.withAlpha(Theme.bg, 0.9)
    visible: true
    onVisibleChanged: if (!visible) Qt.quit()

    readonly property var sections: [
        { id: "overview",   icon: "space_dashboard",    label: "Overview",   pages: [{ id: "overview", label: "Overview" }] },
        { id: "timetable",  icon: "calendar_view_week", label: "Timetable",  pages: [{ id: "timetable", label: "Timetable" }] },
        { id: "attendance", icon: "how_to_reg",         label: "Attendance", pages: [{ id: "attendance", label: "Attendance" }] },
        { id: "results",    icon: "grading",            label: "Exams & marks",
          pages: [{ id: "exams", label: "Exams" }, { id: "marks", label: "Marks" }, { id: "grades", label: "Grades" }] },
        // your studies (services/Study.qml · scripts/study.py)
        { id: "study",      icon: "auto_stories",       label: "Study",
          pages: [{ id: "study", label: "Courses" }, { id: "papers", label: "Past papers" }, { id: "lectures", label: "Lectures" }, { id: "mock", label: "Mock test" }, { id: "cards", label: "Flashcards" }, { id: "find", label: "Find notes" }] },
        { id: "campus",     icon: "account_balance",    label: "Campus",
          pages: [{ id: "campus", label: "Notices & fees" }, { id: "mess", label: "Mess menu" }, { id: "laundry", label: "Laundry" }, { id: "events", label: "Events & buses" }] }
    ]
    readonly property var pages: [].concat(...sections.map(s => s.pages))
    readonly property var section: sections.find(s => s.pages.some(p => p.id === pageId)) ?? sections[0]
    readonly property bool syncing: Amazecc.syncing || Amazecc.extrasSyncing || syncAsked
    // "papers:BACSE202" opens a page on one course
    readonly property string pageId: page.split(":")[0]
    readonly property string pageArg: page.split(":")[1] ?? ""
    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property string ago: {
        clock.date;
        const m = Math.round((Date.now() - Amazecc.updated) / 60000);
        return !Amazecc.updated ? "never" : m < 1 ? "just now" : m < 60 ? m + " min ago" : m < 1440 ? Math.round(m / 60) + " h ago" : Math.round(m / 1440) + " d ago";
    }
    property bool syncAsked: false
    function syncNow() { syncAsked = true; syncDone.restart(); Amazecc.requestSync(); }
    Timer { id: syncDone; interval: 45000; onTriggered: win.syncAsked = false }
    Connections { target: Amazecc; function onUpdatedChanged() { win.syncAsked = false; } }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            const i = win.pages.findIndex(p => p.id === win.pageId);
            const ctrl = e.modifiers & Qt.ControlModifier;
            if (e.key === Qt.Key_Escape || (e.key === Qt.Key_W && ctrl)) Qt.quit();
            else if ((e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) && ctrl) { const delta = (e.modifiers & Qt.ShiftModifier) || e.key === Qt.Key_Backtab ? -1 : 1; win.page = win.pages[(i + delta + win.pages.length) % win.pages.length].id; }
            else if (e.key === Qt.Key_R && ctrl) win.syncNow();
            else return;
            e.accepted = true;
        }

        // ── Sidebar ──
        Rectangle {
            id: sidebar
            width: 236
            anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
            color: Theme.withAlpha(Theme.surface, 0.55)
            Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: Theme.border }

            Glide { id: pill }
            Column {
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.space.s4; topMargin: Theme.space.s6 }
                spacing: 2
                Row {
                    spacing: Theme.space.s2
                    leftPadding: Theme.space.s2
                    bottomPadding: Theme.space.s5
                    LIcon { icon: "school"; size: 26; fill: 1; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        LText { role: "heading"; text: "AmazeCC" }
                        LText { role: "caption"; color: Theme.textMuted; text: Amazecc.semesterName(Amazecc.data.semester ?? Amazecc.defaultSemester) || "VIT Chennai" }
                    }
                }
                Repeater {
                    model: win.sections
                    delegate: NavRow {
                        required property var modelData
                        width: parent.width
                        icon: modelData.icon; label: modelData.label; on: win.section.id === modelData.id; glide: pill
                        onActivated: if (!on) win.page = modelData.pages[0].id
                    }
                }
            }

            // you, and the sync
            Item {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.space.s4 }
                height: 40
                Column {
                    anchors { left: parent.left; leftMargin: Theme.space.s3; right: syncBtn.left; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                    LText { width: parent.width; elide: Text.ElideRight; role: "bodyStrong"; text: Amazecc.username || "Not signed in" }
                    LText { width: parent.width; elide: Text.ElideRight; role: "caption"; color: Amazecc.error && !win.syncing ? Theme.error : Amazecc.stale && !win.syncing ? Theme.warning : Theme.textMuted
                            text: win.syncing ? "Syncing…" : Amazecc.error ? "Couldn't sync" : (Amazecc.stale ? "Out of date · " : "Updated ") + win.ago }
                }
                IconButton {
                    id: syncBtn
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    icon: "sync"
                    enabled: Amazecc.hasLogin && !win.syncing
                    opacity: Amazecc.hasLogin ? 1 : 0.4
                    Accessible.name: "Sync now"
                    onActivated: win.syncNow()
                    RotationAnimation on rotation { running: win.syncing && !Theme.reducedMotion; loops: Animation.Infinite; from: 360; to: 0; duration: 1100; onStopped: syncBtn.rotation = 0 }
                }
            }
        }

        // ── Content ──
        Item {
            id: content
            anchors { top: parent.top; bottom: parent.bottom; left: sidebar.right; right: parent.right }
            clip: true

            readonly property bool publicPage: ["laundry", "mess", "find", "events"].includes(win.pageId)
            readonly property bool available: publicPage || Amazecc.ready || (["grades", "campus"].includes(win.pageId) && !!Amazecc.extra.updated)
            // Not connected: one clear way in
            Column {
                visible: !content.available
                anchors.centerIn: parent
                spacing: Theme.space.s3
                width: 420
                LIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: "link"; size: 40; color: Theme.textMuted }
                LText { anchors.horizontalCenter: parent.horizontalCenter; role: "title"; text: Amazecc.hasLogin ? "Waiting for the first sync" : "Connect VTOP" }
                LText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.textSecondary
                        text: Amazecc.hasLogin ? "Your timetable, attendance and marks appear here once AmazeCC has synced (about half a minute)."
                                               : "Sign in once in Settings → AmazeCC. Your password stays in this computer's keyring." }
                HoverTarget {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: goRow.implicitWidth + 28; height: 38; radius: height / 2
                    onClicked: Amazecc.hasLogin ? win.syncNow() : SettingsState.launch("amazecc")
                    Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.accent }
                    Row { id: goRow; anchors.centerIn: parent; spacing: 6
                          LIcon { icon: Amazecc.hasLogin ? "sync" : "settings"; size: 17; color: Theme.accentInk; anchors.verticalCenter: parent.verticalCenter }
                          LText { role: "bodyStrong"; color: Theme.accentInk; text: Amazecc.hasLogin ? "Sync now" : "Open Settings → AmazeCC"; anchors.verticalCenter: parent.verticalCenter } }
                }
            }

            // A section of several pages: its name and tabs, the page scrolls under them
            Column {
                id: head
                visible: win.section.pages.length > 1 && content.available
                anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: Theme.space.s6; leftMargin: Theme.space.s8; rightMargin: Theme.space.s8 }
                spacing: Theme.space.s3
                LText { role: "panelTitle"; text: win.section.label }
                Item {
                    width: Math.min(1120, parent.width); height: 36
                    SectionTabs { x: -Theme.space.s3; tabs: win.section.pages; current: win.pageId; onPicked: id => win.page = id }
                    Item { id: slot; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: childrenRect.width; height: childrenRect.height }
                }
            }

            PageTransition { id: pageMotion; key: win.page; active: win.visible }
            Loader {
                id: pageLoader
                anchors { fill: parent; topMargin: head.visible ? head.y + head.height : 0 }
                readonly property bool tabbed: head.visible        // AppPage: the title is already up there…
                readonly property Item slot: slot                  // …and its buttons go beside the tabs
                visible: content.available
                opacity: pageMotion.reveal
                enabled: win.page === pageMotion.presentedKey
                sourceComponent: ({ overview: overviewC, timetable: timetableC, attendance: attendanceC, marks: marksC,
                                    exams: examsC, grades: gradesC, campus: campusC, laundry: laundryC, mess: messC,
                                    study: studyC, papers: papersC, lectures: lecturesC, cards: cardsC, mock: mockC, find: findC, events: eventsC })[pageMotion.presentedKey.split(":")[0]] ?? overviewC
                transform: Translate { y: pageMotion.offset }
            }
        }
    }

    Component { id: overviewC; OverviewPage { onGo: p => win.page = p } }
    Component { id: timetableC; TimetablePage {} }
    Component { id: attendanceC; AttendancePage {} }
    Component { id: marksC; MarksPage {} }
    Component { id: examsC; ExamsPage {} }
    Component { id: gradesC; GradesPage {} }
    Component { id: laundryC; LaundryPage {} }
    Component { id: messC; MessPage {} }
    Component { id: campusC; CampusPage {} }
    Component { id: studyC; StudyPage { onGo: p => win.page = p } }
    Component { id: papersC; PapersPage { course: win.pageArg } }
    Component { id: lecturesC; LecturesPage { course: win.pageArg || (Study.courses[0]?.code ?? "") } }
    Component { id: mockC; MockPage { course: win.pageArg || (Study.courses[0]?.code ?? "") } }
    Component { id: cardsC; CardsPage { course: win.pageArg || (Study.courses[0]?.code ?? "") } }
    Component { id: findC; FindPage { query: win.pageArg } }
    Component { id: eventsC; EventsPage {} }
}

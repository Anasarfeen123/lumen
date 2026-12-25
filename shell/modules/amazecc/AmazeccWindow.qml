// The AmazeCC app window (shell/amazecc.qml): your college at a glance and in
// depth, from the same data Halo, the planner and the lock screen use
// (services/Amazecc.qml — VTOP through your own amazecc-api).
//   sidebar   Overview · Timetable · Attendance · Marks · Exams · Grades · Campus
//             your account and semester, when it last synced, Sync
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

    readonly property var pages: [
        { id: "overview",   icon: "space_dashboard", label: "Overview" },
        { id: "timetable",  icon: "calendar_view_week", label: "Timetable" },
        { id: "attendance", icon: "how_to_reg",      label: "Attendance" },
        { id: "marks",      icon: "grading",         label: "Marks" },
        { id: "exams",      icon: "edit_note",       label: "Exams" },
        { id: "grades",     icon: "school",          label: "Grades" },
        { id: "laundry", icon: "local_laundry_service", label: "Laundry" },
        { id: "mess", icon: "restaurant", label: "Mess menu" },
        { id: "campus",     icon: "account_balance", label: "Campus" },
        // your studies (services/Study.qml · scripts/study.py)
        { id: "study",      icon: "auto_stories",    label: "Study",         group: "Study" },
        { id: "papers",     icon: "quiz",            label: "Past papers" },
        { id: "lectures",   icon: "event_note",      label: "Lectures" },
        { id: "cards",      icon: "style",           label: "Flashcards" },
        { id: "find",       icon: "manage_search",   label: "Find notes" },
        { id: "events",     icon: "event",           label: "Events & buses" }
    ]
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

            Column {
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.space.s4; topMargin: Theme.space.s6 }
                spacing: 2
                Row {
                    spacing: Theme.space.s2
                    leftPadding: Theme.space.s2
                    bottomPadding: Theme.space.s5
                    Rectangle {
                        width: 32; height: 32; radius: Theme.radius.sm
                        color: Theme.withAlpha(Theme.accent, 0.18)
                        LIcon { anchors.centerIn: parent; icon: "school"; size: 19; fill: 1; color: Theme.accent }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        LText { role: "heading"; text: "AmazeCC" }
                        LText { role: "caption"; color: Theme.textMuted; text: Amazecc.semesterName(Amazecc.data.semester ?? Amazecc.defaultSemester) || "VIT Chennai" }
                    }
                }
                Repeater {
                    model: win.pages
                    delegate: Column {
                    required property var modelData
                    width: parent.width
                    // a group's name above its first page
                    LText { visible: !!modelData.group; leftPadding: Theme.space.s3; topPadding: Theme.space.s3; bottomPadding: Theme.space.s1
                            role: "caption"; color: Theme.textMuted; text: (modelData.group ?? "").toUpperCase() }
                    HoverTarget {
                        readonly property var modelData: parent.modelData
                        readonly property bool on: win.pageId === modelData.id
                        width: parent.width; height: 34
                        radius: Theme.radius.sm
                        highlighted: on
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.label
                        Keys.onReturnPressed: win.page = modelData.id
                        Keys.onSpacePressed: win.page = modelData.id
                        onClicked: win.page = modelData.id
                        Rectangle { visible: parent.on; anchors { left: parent.left; verticalCenter: parent.verticalCenter } width: 3; height: 18; radius: 2; color: Theme.accent }
                        Row {
                            anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                            spacing: Theme.space.s3
                            LIcon { icon: modelData.icon; size: Theme.size.iconSmall; fill: parent.parent.on ? 1 : 0; color: parent.parent.on ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                            LText { role: parent.parent.on ? "bodyStrong" : "body"; text: modelData.label; color: parent.parent.on ? Theme.text : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    }
                }
            }

            // you, and the sync
            Column {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.space.s4 }
                spacing: Theme.space.s2
                Rectangle { width: parent.width; height: 1; color: Theme.border }
                Row {
                    spacing: Theme.space.s2
                    topPadding: Theme.space.s1
                    LIcon { icon: "account_circle"; size: 20; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        LText { role: "bodyStrong"; text: Amazecc.username || "Not signed in" }
                        LText { role: "caption"; color: Amazecc.error ? Theme.error : Amazecc.stale ? Theme.warning : Theme.textMuted
                                text: Amazecc.syncing || Amazecc.extrasSyncing || win.syncAsked ? "Syncing…" : Amazecc.error ? "Couldn't sync" : (Amazecc.stale ? "Out of date · " : "Updated ") + win.ago }
                    }
                }
                HoverTarget {
                    width: parent.width; height: 34; radius: height / 2
                    enabled: Amazecc.hasLogin && !win.syncAsked
                    onClicked: win.syncNow()
                    Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.withAlpha(Theme.accent, 0.14); border.width: 1; border.color: Theme.withAlpha(Theme.accent, 0.4) }
                    Row {
                        anchors.centerIn: parent; spacing: 6
                        LIcon { icon: "sync"; size: 16; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter
                                RotationAnimation on rotation { running: Amazecc.syncing || win.syncAsked; loops: Animation.Infinite; from: 360; to: 0; duration: 1100 } }
                        LText { role: "bodyStrong"; color: Theme.accent; text: "Sync now"; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
        }

        // ── Content ──
        Item {
            id: content
            anchors { top: parent.top; bottom: parent.bottom; left: sidebar.right; right: parent.right }
            clip: true

            readonly property bool publicPage: ["laundry", "mess", "find", "events"].includes(win.pageId)
            readonly property bool available: publicPage || Amazecc.ready || (["grades", "campus"].includes(win.page) && !!Amazecc.extra.updated)
            // Not connected: one clear way in
            Column {
                visible: !content.available
                anchors.centerIn: parent
                spacing: Theme.space.s3
                width: 420
                LIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: "link"; size: 40; color: Theme.accent }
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
                          LIcon { icon: Amazecc.hasLogin ? "sync" : "settings"; size: 17; color: Theme.onAccent; anchors.verticalCenter: parent.verticalCenter }
                          LText { role: "bodyStrong"; color: Theme.onAccent; text: Amazecc.hasLogin ? "Sync now" : "Open Settings → AmazeCC"; anchors.verticalCenter: parent.verticalCenter } }
                }
            }

            PageTransition { id: pageMotion; key: win.page; active: win.visible }
            Loader {
                id: pageLoader
                anchors.fill: parent
                visible: content.available
                opacity: pageMotion.reveal
                enabled: win.page === pageMotion.presentedKey
                sourceComponent: ({ overview: overviewC, timetable: timetableC, attendance: attendanceC, marks: marksC,
                                    exams: examsC, grades: gradesC, campus: campusC, laundry: laundryC, mess: messC,
                                    study: studyC, papers: papersC, lectures: lecturesC, cards: cardsC, find: findC, events: eventsC })[pageMotion.presentedKey.split(":")[0]] ?? overviewC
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
    Component { id: lecturesC; LecturesPage { course: win.pageArg } }
    Component { id: cardsC; CardsPage { course: win.pageArg } }
    Component { id: findC; FindPage { query: win.pageArg } }
    Component { id: eventsC; EventsPage {} }
}

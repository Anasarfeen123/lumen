// Lumen Monitor — the window (Ctrl+Shift+Esc). A rail of views on the left
// (Processes · Performance · Startup · Services), the view on the right, and
// one header: search (Processes), how often to sample, pause.
//   Ctrl+1…5 views · Ctrl+F search · Space pause · Ctrl+W close
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

FloatingWindow {
    id: win
    title: "Lumen Monitor"
    implicitWidth: 1180
    implicitHeight: 760
    minimumSize: Qt.size(860, 560)
    color: Theme.withAlpha(Theme.bg, 0.9)

    property string tab: "processes"
    readonly property bool live: tab === "processes" || tab === "performance"   // the views that sample
    property string resource: ""            // Performance: which one to show first
    function go(where) {
        const [t, r] = String(where || "processes").split("/");
        if (tabs.some(x => x.id === t)) tab = t;
        resource = r ?? "";
    }
    readonly property var tabs: [
        { id: "processes",   icon: "list_alt",       label: "Processes" },
        { id: "performance", icon: "monitoring",     label: "Performance" },
        { id: "history",     icon: "history",        label: "App history" },
        { id: "startup",     icon: "rocket_launch",  label: "Startup" },
        { id: "services",    icon: "settings_applications", label: "Services" },
    ]
    Component.onCompleted: { SystemMonitor.active = true; go(Quickshell.env("LUMEN_MONITOR_TAB") || "processes"); }
    property bool shownOnce: false
    onVisibleChanged: { if (visible) shownOnce = true; else if (shownOnce) { SystemMonitor.active = false; Qt.quit(); } }

    // A short line at the bottom after an action
    property string toast: ""
    property bool toastBad: false
    Connections {
        target: SystemMonitor
        function onActed(ok, message) { if (!message) return; win.toast = message; win.toastBad = !ok; toastTimer.restart(); }
    }
    Timer { id: toastTimer; interval: 3200; onTriggered: win.toast = "" }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier;
            if (ctrl && e.key >= Qt.Key_1 && e.key <= Qt.Key_5) win.tab = win.tabs[e.key - Qt.Key_1].id;
            else if (ctrl && e.key === Qt.Key_W) win.visible = false;
            else if (ctrl && e.key === Qt.Key_F) { win.tab = "processes"; search.input.forceActiveFocus(); }
            else if (e.key === Qt.Key_Space && !search.input.activeFocus) SystemMonitor.paused = !SystemMonitor.paused;
            else return;
            e.accepted = true;
        }

        // ── rail ──
        Rectangle {
            id: rail
            width: 210
            anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
            color: Theme.withAlpha(Theme.surface, 0.55)
            Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: Theme.border }
            Glide { id: pill }
            Column {
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.space.s3; topMargin: Theme.space.s5 }
                spacing: 2
                LText { role: "heading"; text: "Monitor"; leftPadding: Theme.space.s3; bottomPadding: Theme.space.s4 }
                Repeater {
                    model: win.tabs
                    delegate: NavRow {
                        required property var modelData
                        width: parent.width
                        icon: modelData.icon; label: modelData.label; on: win.tab === modelData.id; glide: pill
                        onActivated: win.tab = modelData.id
                    }
                }
            }
            // Machine at a glance
            Column {
                anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: Theme.space.s4 }
                spacing: 3
                LText { width: parent.width; elide: Text.ElideRight; role: "caption"; color: Theme.textSecondary; text: SystemMonitor.info.host ?? "" }
                LText { width: parent.width; elide: Text.ElideRight; role: "caption"; color: Theme.textMuted
                        text: SystemMonitor.s.uptime ? "Up " + SystemMonitor.duration(SystemMonitor.s.uptime) : "" }
            }
        }

        // ── header ──
        Item {
            id: header
            anchors { top: parent.top; left: rail.right; right: parent.right; leftMargin: Theme.space.s5; rightMargin: Theme.space.s4; topMargin: Theme.space.s4 }
            height: 40
            LText { anchors.verticalCenter: parent.verticalCenter; role: "title"; text: win.tabs.find(t => t.id === win.tab)?.label ?? "" }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.space.s2
                LField {
                    id: search
                    visible: win.tab === "processes" || win.tab === "services" || win.tab === "startup"
                    width: 260
                    icon: "search"
                    placeholder: win.tab === "processes" ? "Name, command or PID" : "Search"
                    clearOnAccept: false
                    input.Keys.onEscapePressed: { search.text = ""; win.contentItem.forceActiveFocus(); }
                }
                LDropdown {
                    visible: win.live
                    width: 130
                    anchors.verticalCenter: parent.verticalCenter
                    options: [{ id: "0.5", label: "Every 0.5 s" }, { id: "1", label: "Every 1 s" }, { id: "2", label: "Every 2 s" }, { id: "5", label: "Every 5 s" }]
                    current: String(SystemMonitor.interval)
                    onPicked: id => SystemMonitor.interval = parseFloat(id)
                }
                IconButton {
                    visible: win.live
                    icon: SystemMonitor.paused ? "play_arrow" : "pause"
                    tone: SystemMonitor.paused ? Theme.accent : Theme.textSecondary
                    onActivated: SystemMonitor.paused = !SystemMonitor.paused
                }
            }
        }

        // ── the view ──
        PageTransition {
            id: turn
            readonly property int at: win.tabs.findIndex(t => t.id === win.tab)
            property int was: 0
            key: win.tab
            onAtChanged: { direction = at < was ? -1 : 1; was = at; }
        }
        Loader {
            opacity: turn.reveal
            transform: Translate { y: turn.offset }
            anchors { top: header.bottom; topMargin: Theme.space.s3; bottom: footer.top; left: rail.right; right: parent.right }
            sourceComponent: ({ processes: processesC, performance: performanceC, history: historyC, startup: startupC, services: servicesC })[turn.presentedKey]
        }
        Component { id: processesC; ProcessesView { query: search.text } }
        Component { id: performanceC; PerformanceView { pick: win.resource || "cpu" } }
        Component { id: historyC; AppHistoryView {} }
        Component { id: startupC; StartupView { query: search.text } }
        Component { id: servicesC; ServicesView { query: search.text } }

        // ── what just happened (no totals: Processes and Performance show them) ──
        Item {
            id: footer
            anchors { bottom: parent.bottom; left: rail.right; right: parent.right; leftMargin: Theme.space.s5; rightMargin: Theme.space.s4 }
            readonly property string text: win.toast || (SystemMonitor.paused && win.live ? "Paused. Space to resume" : "")
            height: text ? 32 : Theme.space.s3
            LText { anchors.verticalCenter: parent.verticalCenter; role: "caption"; text: footer.text
                    color: win.toast ? (win.toastBad ? Theme.error : Theme.text) : Theme.textSecondary }
        }
    }
}

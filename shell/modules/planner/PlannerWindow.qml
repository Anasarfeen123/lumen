// Left sidebar — your day (Super+Shift+A): the date, the weather in one line,
// what's next, then three tabs:
//   Today      classes and events, to-dos      Calendar   the month and your agenda
//   Week       screen time and focus
// Sections are set apart by space and a heading, not boxes (DESIGN.md §26).
// The scratchpad opens in Lumen Notes.
// Esc or clicking elsewhere closes it. Data: services/Planner, services/Weather.
import QtQuick
import QtQuick.Controls.Basic as QQC
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services
import qs.modules.sidebar

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool isFocused: Quickshell.screens.length <= 1
                                      || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? "")
    readonly property bool showing: Planner.open && isFocused
    readonly property int panelWidth: Math.min(Theme.panels.plannerWidth, (screen?.width ?? Theme.panels.plannerWidth) - Theme.edgeGap * 2)

    visible: panel.retained
    anchors { top: true; bottom: true; left: true }
    margins.top: Theme.edgeGap + Theme.barHeight
    implicitWidth: panelWidth + Theme.edgeGap + Theme.space.s8
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-planner"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: win.showing ? panel : null }

    HyprlandFocusGrab { active: win.showing; windows: [win]; onCleared: Planner.open = false }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    property string tab: "today"
    readonly property var tabs: [{ id: "today", label: "Today" }, { id: "calendar", label: "Calendar" }, { id: "week", label: "Week" }]
                                  .concat(Accounts.mail.configured ? [{ id: "mail", label: "Mail" + (Accounts.inbox.length ? " " + Accounts.inbox.length : "") }] : [])
    property bool forecast: false       // the weather line, opened
    function go(t) { tab = tabs.some(x => x.id === t) ? t : "today"; }       // ("todo" was a tab once)
    // What's next today: the class you're in or the next one, or the next event
    readonly property var nextUp: {
        clock.date;
        const now = clock.date.getTime(), d0 = new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate()).getTime();
        const c = Amazecc.cfg?.enabled && Amazecc.ready ? (Amazecc.current ?? Amazecc.next) : null;
        const cls = c ? { title: c.title, where: c.venue, at: d0 + c.start * 60000, end: d0 + c.end * 60000, now: Amazecc.isCurrent(c), icon: "school" } : null;
        const ev = Planner.upcoming.find(e => !e.allDay && e.when > now && e.when < d0 + 86400000);
        const evn = ev ? { title: ev.title, where: ev.detail ?? "", at: ev.when, end: 0, now: false, icon: "event" } : null;
        const today = cls && (!evn || cls.now || cls.at <= evn.at) ? cls : evn;
        if (today) return today;
        // done for today: the first class of the next day with any
        const nd = Amazecc.cfg?.enabled && Amazecc.ready ? Amazecc.nextDay : null;
        if (!nd) return null;
        const at = nd.date.getTime() + nd.first.start * 60000;
        const tomorrow = nd.date.getTime() - d0 === 86400000;
        return { title: nd.first.title, where: nd.first.venue, at, end: 0, now: false, icon: "school",
                 label: tomorrow ? "Tomorrow" : Qt.formatDate(nd.date, "dddd"), when: Qt.formatTime(new Date(at), Theme.clock12h ? "h:mm AP" : "HH:mm") };
    }
    function untilText(ms) {
        const m = Math.round((ms - clock.date.getTime()) / 60000);
        return m <= 0 ? "now" : m < 60 ? "in " + m + " min" : "in " + Math.floor(m / 60) + " h" + (m % 60 ? " " + (m % 60) + " min" : "");
    }

    component MailButton: HoverTarget {
        id: mb
        property string icon: ""
        property string text: ""
        Accessible.role: Accessible.Button; Accessible.name: text
        width: mbRow.implicitWidth + 20; height: 28
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: "transparent"; border.width: 1; border.color: Theme.border }
        Row { id: mbRow; anchors.centerIn: parent; spacing: 5
              LIcon { icon: mb.icon; size: 14; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
              LText { role: "panelCaption"; text: mb.text; anchors.verticalCenter: parent.verticalCenter } }
    }
    // A section: a heading (with room for a control), then its rows
    component Section: Column {
        id: section
        property string title: ""
        default property alias body: inner.data
        transform: Translate { y: (1 - panel.unfold) * (10 + Math.min(6, section.y / 120) * 12) }
        property alias headerRight: right.data
        width: parent.width
        spacing: Theme.space.s2
        Item {
            width: parent.width; height: 24
            LText { role: "panelHeading"; text: section.title; anchors.verticalCenter: parent.verticalCenter }
            Row { id: right; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: Theme.space.s1 }
        }
        Item { id: inner; width: parent.width; height: childrenRect.height }
    }

    MotionSurface {
        id: panel
        shown: win.showing
        motionStyle: "sidebar"
        offsetX: -Theme.space.s5
        motionOrigin: Item.TopLeft
        level: "panel"
        radius: Theme.radius.lg
        width: win.panelWidth
        anchors { top: parent.top; left: parent.left; topMargin: Theme.edgeGap; leftMargin: Theme.edgeGap }
        height: Math.min(win.height - Theme.edgeGap * 2, header.height + Theme.space.s5 + flick.anchors.topMargin + flick.contentHeight)
        Behavior on height {
            enabled: panel.progress === 1 && !Theme.reducedMotion
            NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        }
        focus: win.showing
        Keys.onEscapePressed: Planner.open = false
        // Scroll with the keyboard too (a text field keeps its own keys)
        Keys.onPressed: e => {
            const page = flick.height * 0.85;
            if (e.key === Qt.Key_PageDown) flick.scrollTo(flick.contentY + page);
            else if (e.key === Qt.Key_PageUp) flick.scrollTo(flick.contentY - page);
            else if (e.key === Qt.Key_Home) flick.scrollTo(0);
            else if (e.key === Qt.Key_End) flick.scrollTo(flick.contentHeight);
            else return;
            e.accepted = true;
        }
        // Reset a fresh opening; a quick reversal keeps the current page and scroll.
        onOpening: fresh => {
            if (!fresh) return;
            win.go(Planner.wantTab); Planner.wantTab = ""; win.forecast = false;
            tabMotion.snap(); flick.cancelFlick(); flick.animating = false; flick.contentY = 0;
            classes.dayOffset = 0; classes.whatIf = false;
        }
        Connections { target: Planner; function onWantTabChanged() { if (Planner.wantTab && Planner.open) { win.go(Planner.wantTab); Planner.wantTab = ""; } } }
        PageTransition {
            id: tabMotion
            key: win.tab
            active: panel.retained
            distance: Theme.space.s2
            onSwapped: { flick.cancelFlick(); flick.animating = false; flick.contentY = 0; }
        }

        // ── Stays put while the rest scrolls: the date, the weather, what's next, the tabs ──
        Column {
            id: header
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.space.s5 }
            spacing: Theme.space.s4
            Column {
                width: parent.width
                spacing: Theme.space.s1
                LText { role: "panelTitle"; text: Qt.formatDate(clock.date, "dddd d MMMM"); width: parent.width; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 18 }
                // the weather, one line (click: the next days, and the place)
                HoverTarget {
                    x: -Theme.space.s2
                    width: wxRow.implicitWidth + Theme.space.s2 * 2; height: 28; radius: Theme.radius.sm
                    onClicked: { win.forecast = !(win.forecast && win.tab === "today"); win.tab = "today"; }
                    Row {
                        id: wxRow
                        anchors.centerIn: parent
                        spacing: Theme.space.s2
                        LIcon { visible: Weather.ready; icon: Weather.icon(Weather.now?.code ?? 0, Weather.now?.isDay ?? true); size: 18; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                        LText { color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter
                                text: Weather.ready ? Math.round(Weather.now?.temp ?? 0) + "°, " + Weather.describe(Weather.now?.code ?? 0).toLowerCase()
                                    : Weather.place === null ? "Set your city for the weather" : Weather.error !== "" ? Weather.error : "Weather…" }
                        LIcon { icon: "expand_more"; size: 16; color: Theme.textMuted; rotation: win.forecast ? 180 : 0; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
            // what's next, with a countdown
            Item {
                visible: !!win.nextUp
                width: parent.width; height: nextCol.height
                Column {
                    id: nextCol
                    anchors { left: parent.left; right: nextWhen.left; rightMargin: Theme.space.s3 }
                    LText { role: "panelCaption"; color: Theme.textSecondary; text: win.nextUp?.label ?? (win.nextUp?.now ? "Now" : "Next") }
                    LText { width: parent.width; elide: Text.ElideRight; role: "heading"; text: win.nextUp?.title ?? "" }
                    LText { width: parent.width; elide: Text.ElideRight; role: "panelCaption"; color: Theme.textSecondary; visible: text !== ""; text: win.nextUp?.where ?? "" }
                }
                LText {
                    id: nextWhen
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    role: "bodyStrong"; color: win.nextUp?.now ? Theme.accent : Theme.text
                    text: win.nextUp ? win.nextUp.when ?? (win.nextUp.now ? "till " + Qt.formatTime(new Date(win.nextUp.end), Theme.clock12h ? "h:mm AP" : "HH:mm") : win.untilText(win.nextUp.at)) : ""
                }
            }
            // the tabs: a track with the open one's pill gliding to it
            Rectangle {
                width: parent.width; height: 38; radius: height / 2
                color: Theme.withAlpha(Theme.bg, 0.45)
                border.width: 1; border.color: Theme.border
                Rectangle {
                    readonly property int i: Math.max(0, win.tabs.findIndex(t => t.id === win.tab))
                    y: 4; height: 30; radius: height / 2
                    width: (parent.width - 8) / win.tabs.length
                    x: 4 + i * width
                    color: Theme.surfaceHover
                    border.width: 1; border.color: Theme.withAlpha(Theme.text, 0.08)
                    Behavior on x { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                }
                Row {
                    anchors { fill: parent; margins: 4 }
                    Repeater {
                        model: win.tabs
                        delegate: MouseArea {
                            required property var modelData
                            readonly property bool on: win.tab === modelData.id
                            width: parent.width / win.tabs.length; height: parent.height
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.tab = modelData.id
                            LText { anchors.centerIn: parent; role: "bar"; text: modelData.label; color: parent.on ? Theme.text : Theme.textSecondary }
                        }
                    }
                }
            }
        }
        // A hairline under the date once the cards have scrolled beneath it
        Rectangle {
            anchors { top: flick.top; left: parent.left; right: parent.right; leftMargin: Theme.space.s4; rightMargin: Theme.space.s4 }
            height: 1; z: 2
            color: Theme.border
            opacity: flick.contentY > 2 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
        }

        Flickable {
            id: flick
            anchors { top: header.bottom; topMargin: Theme.space.s4; bottom: parent.bottom; left: parent.left; right: parent.right }
            clip: true
            contentWidth: width
            contentHeight: col.height + Theme.space.s4
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            maximumFlickVelocity: 3200
            SmoothScroll { view: flick }
            Behavior on contentY { enabled: flick.animating; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.OutCubic } }
            property bool animating: false
            function scrollTo(y) {
                animating = true;
                contentY = Math.max(0, Math.min(y, contentHeight - height));
                settle.restart();
            }
            Timer { id: settle; interval: Theme.motion.normal + 20; onTriggered: flick.animating = false }
            // Keep a spot (a field you're typing in) on screen
            function ensureVisible(item, y, h) {
                const p = item.mapToItem(col, 0, y);
                const pad = Theme.space.s3;
                if (p.y - pad < contentY) contentY = Math.max(0, p.y - pad);
                else if (p.y + h + pad > contentY + height) contentY = Math.min(contentHeight - height, p.y + h + pad - height);
            }

            QQC.ScrollBar.vertical: QQC.ScrollBar {
                id: bar
                policy: flick.contentHeight > flick.height ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff
                width: 10
                padding: 2
                contentItem: Rectangle {
                    implicitWidth: 4
                    radius: width / 2
                    color: Theme.withAlpha(Theme.text, bar.pressed ? 0.42 : bar.hovered ? 0.3 : 0.18)
                    opacity: bar.active || bar.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
                }
                background: null
            }

        Column {
            id: col
            x: Theme.space.s5
            width: flick.width - Theme.space.s5 * 2
            spacing: Theme.space.s6
            opacity: tabMotion.reveal
            enabled: win.tab === tabMotion.presentedKey
            transform: Translate { y: tabMotion.offset }

            // ── The weather line, opened: the next days, and the place ──
            Section {
                visible: tabMotion.presentedKey === "today" && win.forecast
                title: Weather.place ? Weather.place.name : "Weather"
                headerRight: [
                    HoverTarget { visible: Weather.place !== null; width: 26; height: 26; onClicked: Weather.refresh()
                                  LIcon { anchors.centerIn: parent; icon: "refresh"; size: 16; color: Theme.textMuted } },
                    HoverTarget { visible: Weather.place !== null; width: 26; height: 26; onClicked: Weather.clearPlace()
                                  LIcon { anchors.centerIn: parent; icon: "edit_location_alt"; size: 16; color: Theme.textMuted } }
                ]
                Column {
                    width: parent.width
                    spacing: Theme.space.s2
                    // Not set yet
                    LField {
                        visible: Weather.place === null
                        width: parent.width
                        icon: "search"
                        placeholder: "Your city, e.g. “Delhi” — then weather appears here"
                        onAccepted: t => Weather.setPlace(t)
                    }
                    // a one-tap guess: your college's city when AmazeCC is set up
                    HoverTarget {
                        visible: Weather.place === null && Amazecc.cfg?.enabled === true
                        width: guessRow.implicitWidth + 24; height: 30; radius: height / 2
                        onClicked: Weather.setPlace("Chennai")
                        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.withAlpha(Theme.accent, 0.12); border.width: 1; border.color: Theme.withAlpha(Theme.accent, 0.4) }
                        Row { id: guessRow; anchors.centerIn: parent; spacing: 6
                              LIcon { icon: "school"; size: 15; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                              LText { role: "panelCaption"; color: Theme.accent; text: "Use Chennai — your campus"; anchors.verticalCenter: parent.verticalCenter } }
                    }
                    LText { visible: Weather.error !== ""; role: "panelCaption"; color: Theme.error; text: Weather.error }
                    // Next days
                    Row {
                        visible: Weather.ready
                        width: parent.width
                        Repeater {
                            model: Weather.days.slice(1, 5)
                            delegate: Column {
                                required property var modelData
                                width: parent.width / 4
                                spacing: 2
                                LText { anchors.horizontalCenter: parent.horizontalCenter; role: "panelCaption"; color: Theme.textMuted
                                        text: Qt.formatDate(new Date(modelData.date + "T12:00"), "ddd") }
                                LIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: Weather.icon(modelData.code, true); size: 20; color: Theme.textSecondary }
                                LText { anchors.horizontalCenter: parent.horizontalCenter; role: "panelCaption"
                                        text: Math.round(modelData.max) + "° / " + Math.round(modelData.min) + "°" }
                            }
                        }
                    }
                }
            }

            // ── Calendar: the month ──
            MonthCard { visible: tabMotion.presentedKey === "calendar"; width: parent.width; today: clock.date }

            // ── Exam mode: the week before an exam, a countdown and today's revision ──
            Section {
                id: examMode
                readonly property var next: Amazecc.cfg.enabled ? Amazecc.nextExam : null
                readonly property int days: next ? Amazecc.daysTo(next.when) : 99
                readonly property var plan: visible ? (HaloCollege.plan(14)?.days ?? []) : []      // (plan() gives { exams, days })
                readonly property var todayPlan: plan.find(p => Amazecc.dateKey(p.day) === Amazecc.dateKey(clock.date)) ?? null
                visible: tabMotion.presentedKey === "today" && !!next && days <= 7
                title: "Exam mode"
                headerRight: LText { role: "panelCaption"; color: Theme.textMuted; anchors.verticalCenter: parent.verticalCenter
                                     text: Amazecc.exams.filter(e => e.when > Date.now() && Amazecc.daysTo(e.when) <= 7).length + " this week" }
                Column {
                    width: parent.width
                    spacing: Theme.space.s2
                    Row {
                        spacing: Theme.space.s3
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            LText { text: examMode.days === 0 ? "Today" : examMode.days === 1 ? "Tomorrow" : examMode.days + " days"
                                    font.pixelSize: Theme.size.panelTitle; font.weight: Font.DemiBold; color: examMode.days <= 2 ? Theme.warning : Theme.accent }
                            LText { role: "panelCaption"; color: Theme.textMuted; text: "until " + (examMode.next?.kind ?? "") }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: col.width - 140
                            LText { width: parent.width; elide: Text.ElideRight; role: "bodyStrong"; text: examMode.next?.title ?? "" }
                            LText { width: parent.width; elide: Text.ElideRight; role: "panelCaption"; color: Theme.textMuted
                                    text: examMode.next ? [Planner.whenLabel(examMode.next.when, !examMode.next.timed), examMode.next.venue, examMode.next.seat ? "seat " + examMode.next.seat : ""].filter(x => x).join(" · ") : "" }
                        }
                    }
                    // today's slot in the study plan
                    Rectangle {
                        visible: !!examMode.todayPlan
                        width: parent.width; height: todayCol.implicitHeight + Theme.space.s2 * 2
                        radius: Theme.radius.sm
                        color: Theme.withAlpha(Theme.accent, 0.08)
                        Column {
                            id: todayCol
                            x: Theme.space.s3; y: Theme.space.s2
                            width: parent.width - Theme.space.s3 * 2
                            LText { role: "panelCaption"; color: Theme.accent; text: examMode.todayPlan?.eve ? "Tonight, the eve of the exam" : "Revise today" }
                            LText { width: parent.width; wrapMode: Text.Wrap; role: "body"; text: (examMode.todayPlan?.items ?? []).join(" · ") }
                        }
                    }
                    // the rest of the week
                    Repeater {
                        model: Amazecc.exams.filter(e => e.when > Date.now() && e !== examMode.next && Amazecc.daysTo(e.when) <= 7).slice(0, 4)
                        Row {
                            required property var modelData
                            width: parent.width; spacing: Theme.space.s2
                            LText { width: 64; role: "panelCaption"; color: Theme.textMuted; text: Qt.formatDate(new Date(modelData.when), "ddd d MMM") }
                            LText { width: parent.width - 72; elide: Text.ElideRight; role: "panelCaption"; text: modelData.kind + " · " + modelData.title }
                        }
                    }
                    Row {
                        spacing: Theme.space.s2
                        HoverTarget {
                            width: rn.implicitWidth + 20; height: 28; radius: height / 2
                            onClicked: Amazecc.revisionNote(examMode.next)
                            Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: "transparent"; border.width: 1; border.color: Theme.border }
                            Row { id: rn; anchors.centerIn: parent; spacing: 5
                                  LIcon { icon: "checklist"; size: 14; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                  LText { role: "panelCaption"; text: "Revision note"; anchors.verticalCenter: parent.verticalCenter } }
                        }
                        HoverTarget {
                            width: pl.implicitWidth + 20; height: 28; radius: height / 2
                            onClicked: { Planner.open = false; Ai.show(); Halo.handle("make a revision plan", "panel"); }
                            Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: "transparent"; border.width: 1; border.color: Theme.border }
                            Row { id: pl; anchors.centerIn: parent; spacing: 5
                                  LIcon { icon: "event_note"; size: 14; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                  LText { role: "panelCaption"; text: "Full plan"; anchors.verticalCenter: parent.verticalCenter } }
                        }
                    }
                }
            }

            // ── Classes (AmazeCC: today's timetable, attendance that needs care) ──
            Section {
                id: classes
                visible: Amazecc.cfg.enabled && tabMotion.presentedKey === "today"
                property int dayOffset: 0                  // 0 today, 1 tomorrow…
                property bool whatIf: false
                readonly property var day: { clock.date; return new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate() + dayOffset); }
                readonly property var list: Amazecc.classesOn(day)
                readonly property var info: Amazecc.dayInfo(day)
                title: classes.info?.order ? "Classes · " + Amazecc.dayNames[classes.info.order] + " order" : "Classes"
                readonly property string ago: {
                    const m = Math.round((clock.date.getTime() - Amazecc.updated) / 60000);
                    return !Amazecc.updated ? "" : m < 1 ? "just now" : m < 60 ? m + " min ago" : m < 1440 ? Math.round(m / 60) + " h ago" : Math.round(m / 1440) + " d ago";
                }
                headerRight: [
                    LText { visible: Amazecc.ready; role: "panelCaption"; color: Amazecc.stale ? Theme.warning : Theme.textMuted; anchors.verticalCenter: parent.verticalCenter
                            text: Amazecc.syncing ? "Syncing…" : Amazecc.stale ? "Out of date · " + classes.ago : classes.ago },
                    HoverTarget { visible: Amazecc.hasLogin; width: 26; height: 26; onClicked: Amazecc.sync(true)
                                  LIcon { id: syncIcon; anchors.centerIn: parent; icon: "sync"; size: 16; color: Theme.textMuted
                                          RotationAnimation on rotation { running: Amazecc.syncing; loops: Animation.Infinite; from: 360; to: 0; duration: 1100 } } }
                ]
                Column {
                    width: parent.width
                    spacing: Theme.space.s1

                    // Not connected yet
                    HoverTarget {
                        visible: !Amazecc.hasLogin && !Amazecc.ready
                        width: parent.width; height: 36; radius: Theme.radius.sm
                        onClicked: { Planner.open = false; SettingsState.launch("amazecc"); }
                        Row {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            spacing: Theme.space.s2
                            LIcon { icon: "link"; size: 16; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                            LText { role: "bodyStrong"; text: "Connect VTOP"; anchors.verticalCenter: parent.verticalCenter }
                            LText { role: "panelCaption"; color: Theme.textMuted; text: "timetable, attendance, marks"; anchors.verticalCenter: parent.verticalCenter }
                        }
                        LIcon { anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                icon: "chevron_right"; size: 16; color: Theme.textMuted }
                    }
                    LText { visible: Amazecc.hasLogin && !Amazecc.ready && Amazecc.error === ""; role: "panelCaption"; color: Theme.textMuted
                            text: Amazecc.syncing ? "Fetching your timetable from VTOP… (about half a minute)" : "Not synced yet" }

                    // Which day: today and the next days that have classes (or a holiday to say)
                    Row {
                        visible: Amazecc.ready
                        spacing: 4
                        Repeater {
                            model: {
                                clock.date;
                                const out = [], base = new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate());
                                for (let i = 0; out.length < 5 && i < 10; i++) {
                                    const d = new Date(base.getTime() + i * 86400000);
                                    if (i === 0 || Amazecc.classesOn(d).length) out.push({ i, d, label: i === 0 ? "Today" : i === 1 ? "Tmrw" : Qt.formatDate(d, "ddd") });
                                }
                                return out;
                            }
                            delegate: HoverTarget {
                                required property var modelData
                                readonly property bool on: classes.dayOffset === modelData.i
                                width: chipText.implicitWidth + 20; height: 26; radius: height / 2
                                onClicked: { classes.dayOffset = modelData.i; }
                                Rectangle { anchors.fill: parent; radius: height / 2; z: -1
                                            color: parent.on ? Theme.withAlpha(Theme.accent, 0.18) : Theme.withAlpha(Theme.text, 0.05)
                                            border.width: 1; border.color: parent.on ? Theme.withAlpha(Theme.accent, 0.45) : Theme.border }
                                LText { id: chipText; anchors.centerIn: parent; role: "panelCaption"; color: parent.on ? Theme.accent : Theme.textSecondary; text: modelData.label }
                            }
                        }
                    }

                    // A holiday
                    LText { visible: Amazecc.ready && classes.info?.kind === "holiday"; width: parent.width; wrapMode: Text.Wrap
                            role: "panelCaption"; color: Theme.textSecondary
                            text: "No classes" + (classes.dayOffset === 0 ? " today" : "") + (classes.info?.text ? " — " + classes.info.text : "") }

                    // The day's classes
                    Repeater {
                        model: classes.list.slice(0, 7)
                        delegate: Item {
                            id: row
                            required property var modelData
                            readonly property bool isToday: classes.dayOffset === 0
                            readonly property bool now: isToday && Amazecc.isCurrent(modelData)
                            readonly property bool past: isToday && modelData.end <= Amazecc.nowMin
                            width: parent.width; height: 34
                            opacity: past && !classes.whatIf ? 0.45 : 1
                            Rectangle { width: 3; height: 24; radius: 1.5; anchors.verticalCenter: parent.verticalCenter
                                        color: row.now ? Theme.accent : Theme.withAlpha(Theme.textMuted, 0.5) }
                            LText { id: at; x: Theme.space.s3; width: 58; anchors.verticalCenter: parent.verticalCenter
                                    role: "panelCaption"; color: row.now ? Theme.accent : Theme.textSecondary
                                    font.features: { "tnum": 1 }
                                    text: Amazecc.clockLabel(modelData.start) }
                            Column {
                                anchors { left: at.right; leftMargin: Theme.space.s1; right: parent.right; verticalCenter: parent.verticalCenter }
                                LText { width: parent.width; elide: Text.ElideRight; role: "bodyStrong"; text: modelData.title }
                                LText { width: parent.width; elide: Text.ElideRight; role: "panelCaption"; color: Theme.textMuted
                                        text: [modelData.venue, modelData.kind === "lab" ? "Lab" : "", row.now ? "till " + Amazecc.clockLabel(modelData.end) : ""].filter(x => x).join(" · ") }
                            }
                        }
                    }
                    // Done for the day
                    LText {
                        visible: classes.dayOffset === 0 && Amazecc.ready && !Amazecc.next && !Amazecc.current && Amazecc.todayInfo?.kind !== "holiday"
                        width: parent.width; elide: Text.ElideRight; role: "panelCaption"; color: Theme.textMuted
                        text: (Amazecc.today.length ? "Done for today." : "No classes today.")
                              + (Amazecc.nextDay ? " " + Planner.whenLabel(Amazecc.nextDay.date.getTime() + Amazecc.nextDay.first.start * 60000, false) + " · " + Amazecc.nextDay.first.title : "")
                    }

                    // What if I skip this day?
                    HoverTarget {
                        visible: Amazecc.ready && classes.list.length > 0
                        width: wiRow.implicitWidth + 20; height: 28; radius: height / 2
                        onClicked: classes.whatIf = !classes.whatIf
                        Rectangle { anchors.fill: parent; radius: height / 2; z: -1
                                    color: classes.whatIf ? Theme.withAlpha(Theme.warning, 0.14) : "transparent"
                                    border.width: 1; border.color: classes.whatIf ? Theme.withAlpha(Theme.warning, 0.45) : Theme.border }
                        Row { id: wiRow; anchors.centerIn: parent; spacing: 5
                              LIcon { icon: "event_busy"; size: 14; color: classes.whatIf ? Theme.warning : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                              LText { role: "panelCaption"; color: classes.whatIf ? Theme.warning : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter
                                      text: classes.whatIf ? "If you skip " + (classes.dayOffset === 0 ? "today" : classes.dayOffset === 1 ? "tomorrow" : Qt.formatDate(classes.day, "dddd")) : "What if I skip it?" } }
                    }
                    Repeater {
                        model: classes.whatIf ? Amazecc.skipImpact(classes.day) : []
                        delegate: Row {
                            required property var modelData
                            width: parent.width; height: 22; spacing: Theme.space.s2
                            LIcon { anchors.verticalCenter: parent.verticalCenter; size: 14
                                    icon: modelData.below ? "error" : modelData.after < Amazecc.cfg.threshold + 5 ? "warning" : "check_circle"
                                    color: modelData.below ? Theme.error : modelData.after < Amazecc.cfg.threshold + 5 ? Theme.warning : Theme.success }
                            LText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 22; elide: Text.ElideRight; role: "panelCaption"
                                    text: Amazecc.courseName(modelData.course) + " · " + modelData.before + "% → " + modelData.after.toFixed(1) + "%"
                                          + (modelData.below ? " · under " + Amazecc.cfg.threshold + "%" : "") }
                        }
                    }

                    // Attendance that needs care
                    Repeater {
                        model: classes.whatIf ? [] : Amazecc.attention.slice(0, 3)
                        delegate: Row {
                            required property var modelData
                            readonly property string tone: Amazecc.attendanceTone(modelData)
                            width: parent.width; height: 22; spacing: Theme.space.s2
                            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: parent.tone === "error" ? "error" : "warning"; size: 14
                                    color: parent.tone === "error" ? Theme.error : Theme.warning }
                            LText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 22; elide: Text.ElideRight; role: "panelCaption"
                                    text: Amazecc.courseName(modelData) + " · " + modelData.pct + "% · "
                                          + (modelData.pct < Amazecc.cfg.threshold ? "attend the next " + Amazecc.needed(modelData)
                                             : Amazecc.skippable(modelData) === 0 ? "don't miss the next one" : "can miss " + Amazecc.skippable(modelData))
                                          + Amazecc.trendText(modelData) }
                        }
                    }
                    LText { visible: Amazecc.error !== ""; width: parent.width; wrapMode: Text.Wrap; role: "panelCaption"; color: Theme.error; text: Amazecc.error }
                }
            }

            // ── Agenda ──
            Section {
                id: agenda
                readonly property var day: tabMotion.presentedKey === "calendar" ? Planner.picked : null
                readonly property var list: { Planner.events; return day ? Planner.onDay(day) : Planner.upcoming.slice(0, tabMotion.presentedKey === "calendar" ? 12 : 5); }
                visible: ["today", "calendar"].includes(tabMotion.presentedKey)
                title: day ? Qt.formatDate(day, "dddd d MMMM") : "Agenda"
                Column {
                    width: parent.width
                    spacing: Theme.space.s1
                    Repeater {
                        model: agenda.list
                        delegate: HoverTarget {
                            id: ev
                            required property var modelData
                            readonly property bool own: !modelData.external
                            readonly property string link: Planner.callOf(modelData)
                            readonly property bool soon: !modelData.allDay && modelData.when - clock.date.getTime() < 60 * 60 * 1000 && !agenda.day
                            x: -Theme.space.s2; width: parent.width + Theme.space.s2 * 2; height: 42; radius: Theme.radius.sm
                            hoverFeedback: own
                            cursorShape: own ? Qt.PointingHandCursor : Qt.ArrowCursor
                            // yours: click to change it
                            onClicked: if (own) { Planner.editing = modelData.index; eventField.text = Planner.typed(modelData.index); eventField.input.forceActiveFocus(); }
                            Rectangle { x: Theme.space.s2; width: 3; height: 26; radius: 1.5; anchors.verticalCenter: parent.verticalCenter
                                        color: ev.soon ? Theme.accent : Theme.withAlpha(Theme.textMuted, 0.5) }
                            Column {
                                anchors { left: parent.left; leftMargin: Theme.space.s2 + Theme.space.s3; right: evEnd.left; rightMargin: Theme.space.s1; verticalCenter: parent.verticalCenter }
                                LText { width: parent.width; elide: Text.ElideRight; role: "bodyStrong"; textFormat: Text.PlainText; text: ev.modelData.title }
                                LText { width: parent.width; elide: Text.ElideRight; role: "panelCaption"; color: ev.soon ? Theme.accent : Theme.textMuted; textFormat: Text.PlainText
                                        text: Planner.about(ev.modelData, !!agenda.day) }
                            }
                            Row {
                                id: evEnd
                                anchors { right: parent.right; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                                spacing: 2
                                HoverTarget { visible: ev.link !== ""; width: joinT.implicitWidth + 20; height: 26; Accessible.role: Accessible.Button; Accessible.name: "Join"
                                              onClicked: { Planner.open = false; Qt.openUrlExternally(ev.link); }
                                              Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: ev.soon ? Theme.accent : "transparent"; border.width: ev.soon ? 0 : 1; border.color: Theme.border }
                                              LText { id: joinT; anchors.centerIn: parent; role: "panelCaption"; text: "Join"; color: ev.soon ? Theme.accentInk : Theme.text } }
                                // From VTOP or a linked calendar: read-only here
                                LIcon { visible: !ev.own; anchors.verticalCenter: parent.verticalCenter; icon: ev.modelData.source === "calendar" ? "calendar_month" : "school"; size: 14; color: Theme.textMuted }
                                HoverTarget { visible: ev.own; width: 24; height: 24; activeFocusOnTab: true; Accessible.role: Accessible.Button; Accessible.name: "Remove " + ev.modelData.title
                                              Keys.onReturnPressed: Planner.removeEvent(ev.modelData.index)
                                              opacity: ev.containsMouse || containsMouse || activeFocus ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                                              onClicked: Planner.removeEvent(ev.modelData.index)
                                              LIcon { anchors.centerIn: parent; icon: "close"; size: 14; color: Theme.textMuted } }
                            }
                        }
                    }
                    HoverTarget {
                        visible: !!Planner.removed
                        x: -Theme.space.s2; width: undoRow.implicitWidth + Theme.space.s2 * 2; height: 28; radius: Theme.radius.sm
                        onClicked: Planner.putBack()
                        Row { id: undoRow; anchors.centerIn: parent; spacing: 6
                              LIcon { icon: "undo"; size: 14; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                              LText { role: "panelCaption"; color: Theme.accent; textFormat: Text.PlainText; text: "Put “" + (Planner.removed?.title ?? "") + "” back"; anchors.verticalCenter: parent.verticalCenter } }
                    }
                    LText { visible: agenda.list.length === 0; role: "panelCaption"; color: Theme.textMuted; text: agenda.day ? "Nothing on this day" : "Nothing coming up" }
                    LField {
                        id: eventField
                        width: parent.width
                        icon: Planner.editing >= 0 ? "edit" : "add"
                        placeholder: agenda.day ? "Add: “6-7pm Gym @ Hall”" : "Add: “tomorrow 9:30 Standup”, “fri 6-7pm Gym every week”"
                        onTextChanged: if (text === "") Planner.editing = -1
                        onAccepted: t => { if (!Planner.addEvent(t) && t.trim()) { eventField.text = t; hint.bad = true; } }
                    }
                    // Live preview of what will be added
                    LText {
                        id: hint
                        property bool bad: false
                        readonly property var parsed: Planner.parse(eventField.text)
                        visible: eventField.text !== ""
                        onParsedChanged: bad = false
                        role: "panelCaption"
                        color: bad ? Theme.error : Theme.textMuted
                        text: parsed ? "→ " + parsed.title + " · " + Planner.about(parsed) : "Type a title (and optionally a day and time)"
                    }
                }
            }

            // ── Mail: what's unread. Opening one doesn't mark it ──
            Column {
                id: mailList
                property string openUid: ""
                visible: tabMotion.presentedKey === "mail"
                width: parent.width
                spacing: 2
                Row {
                    spacing: Theme.space.s2
                    MailButton { icon: "open_in_new"; text: "Open " + Accounts.mailAppName; onClicked: { Planner.open = false; Accounts.openInbox(); } }
                    MailButton { icon: "edit"; text: "Write"; onClicked: { Planner.open = false; Accounts.compose("", "", ""); } }
                }
                Item { width: 1; height: Theme.space.s2 }
                LText { visible: Accounts.mailError !== ""; width: parent.width; wrapMode: Text.Wrap; role: "panelCaption"; color: Theme.error; text: Accounts.mailError }
                LText { visible: Accounts.inbox.length === 0 && Accounts.mailError === ""; color: Theme.textMuted; text: "Nothing unread" }
                Repeater {
                    model: ScriptModel { values: Accounts.inbox; objectProp: "uid" }
                    delegate: HoverTarget {
                        id: mailRow
                        required property var modelData
                        readonly property bool opened: mailList.openUid === modelData.uid
                        x: -Theme.space.s2; width: mailList.width + Theme.space.s2 * 2; height: mailCol.implicitHeight + Theme.space.s2 * 2; radius: Theme.radius.sm
                        highlighted: opened
                        onClicked: { mailList.openUid = opened ? "" : modelData.uid; if (mailList.openUid) Accounts.openMail(modelData); }
                        Column {
                            id: mailCol
                            x: Theme.space.s2; y: Theme.space.s2; width: parent.width - Theme.space.s2 * 2
                            spacing: 2
                            Item {
                                width: parent.width; height: fromT.implicitHeight
                                LText { id: fromT; anchors { left: parent.left; right: whenT.left; rightMargin: Theme.space.s2 } elide: Text.ElideRight; role: "bodyStrong"; textFormat: Text.PlainText; text: mailRow.modelData.from }
                                LText { id: whenT; anchors { right: parent.right; baseline: fromT.baseline } role: "panelCaption"; color: Theme.textMuted; text: Notifications.relativeTime(mailRow.modelData.date, clock.date.getTime()) }
                            }
                            LText { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; wrapMode: mailRow.opened ? Text.Wrap : Text.NoWrap; text: mailRow.modelData.subject }
                            LText { visible: !mailRow.opened && text !== ""; width: parent.width; elide: Text.ElideRight; role: "panelCaption"; color: Theme.textMuted; textFormat: Text.PlainText; text: mailRow.modelData.snippet ?? "" }
                            LText { visible: mailRow.opened; topPadding: Theme.space.s2; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 40; elide: Text.ElideRight; color: Theme.textSecondary; textFormat: Text.PlainText
                                    text: Accounts.mailText[mailRow.modelData.uid] ?? mailRow.modelData.snippet ?? "" }
                            Flow {
                                visible: mailRow.opened || !!mailRow.modelData.code
                                topPadding: Theme.space.s2
                                width: parent.width; spacing: Theme.space.s2
                                MailButton { visible: !!mailRow.modelData.code; icon: "content_copy"; text: "Copy " + (mailRow.modelData.code ?? ""); onClicked: Accounts.copyCode(mailRow.modelData) }
                                MailButton { visible: mailRow.opened; icon: "reply"; text: "Reply"; onClicked: { Planner.open = false; Accounts.reply(mailRow.modelData); } }
                                MailButton { visible: mailRow.opened; icon: "done"; text: "Mark read"; onClicked: Accounts.markRead(mailRow.modelData) }
                                MailButton { visible: mailRow.opened; icon: "archive"; text: "Archive"; onClicked: Accounts.archive(mailRow.modelData) }
                            }
                        }
                    }
                }
            }

            // ── To-do ──
            Section {
                visible: tabMotion.presentedKey === "today"
                id: todoCard
                title: "To-do"
                headerRight: [
                    HoverTarget { visible: Planner.todos.some(t => t.done); width: clearLbl.implicitWidth + 16; height: 24; onClicked: Planner.clearDone()
                                  LText { id: clearLbl; anchors.centerIn: parent; role: "panelCaption"; color: Theme.textMuted; text: "Clear done" } }
                ]
                Column {
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: Planner.todos
                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: parent.width; height: 32
                            HoverHandler { id: todoHover }
                            HoverTarget {
                                anchors.fill: parent
                                radius: Theme.radius.sm
                                onClicked: Planner.toggleTodo(index)
                                Rectangle {
                                    id: box
                                    width: 18; height: 18; radius: Theme.radius.xs
                                    anchors { left: parent.left; leftMargin: Theme.space.s1; verticalCenter: parent.verticalCenter }
                                    color: modelData.done ? Theme.accent : "transparent"
                                    border.width: modelData.done ? 0 : 1.5; border.color: Theme.textMuted
                                    LIcon { anchors.centerIn: parent; visible: modelData.done; icon: "check"; size: 14; color: Theme.accentInk }
                                }
                                LText { anchors { left: box.right; leftMargin: Theme.space.s2; right: x.left; verticalCenter: parent.verticalCenter }
                                        elide: Text.ElideRight; text: modelData.text
                                        color: modelData.done ? Theme.textMuted : Theme.text; font.strikeout: modelData.done }
                                HoverTarget { id: x; width: 28; height: 28; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                              activeFocusOnTab: true; Accessible.role: Accessible.Button; Accessible.name: "Remove " + modelData.text
                                              Keys.onReturnPressed: Planner.removeTodo(index)
                                              opacity: todoHover.hovered || activeFocus ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                                              onClicked: Planner.removeTodo(index)
                                              LIcon { anchors.centerIn: parent; icon: "close"; size: 14; color: Theme.textMuted } }
                            }
                        }
                    }
                    LField { width: parent.width; icon: "add"; placeholder: "Add a to-do"; onAccepted: t => Planner.addTodo(t) }
                }
            }

            // ── College & hostel ──
            Section {
                visible: tabMotion.presentedKey === "today" && Amazecc.cfg.enabled
                title: "College & hostel"
                Column {
                    width: parent.width; spacing: Theme.space.s2
                    // laundry waiting to be picked up (from the last laundry day)
                    Row {
                        visible: !!Amazecc.laundryWaiting
                        width: parent.width; spacing: Theme.space.s2
                        LIcon { icon: "checkroom"; size: 16; color: Theme.warning; anchors.verticalCenter: parent.verticalCenter }
                        LText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 16 - pickT.width - 2 * Theme.space.s2; elide: Text.ElideRight
                                role: "bodyStrong"; text: "Pick up your laundry" + (Amazecc.laundryWaiting?.days > 1 ? " (since " + Qt.formatDate(new Date(Amazecc.laundryWaiting.when), "ddd") + ")" : "") }
                        HoverTarget { id: pickT; width: pickL.implicitWidth + 20; height: 26; radius: height / 2; anchors.verticalCenter: parent.verticalCenter
                                      onClicked: Amazecc.pickedUp()
                                      Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: "transparent"; border.width: 1; border.color: Theme.border }
                                      LText { id: pickL; anchors.centerIn: parent; role: "caption"; text: "Picked it up" } }
                    }
                    LText { visible: !!Amazecc.nextLaundry; width: parent.width; wrapMode: Text.Wrap; role: "bodyStrong"; color: Theme.accent; text: Amazecc.nextLaundry ? "Laundry · " + Qt.formatDate(new Date(Amazecc.nextLaundry.when), "ddd, d MMM") + " · Block " + (Amazecc.campusProfile.block || "") : "" }
                    Flow {
                        width: parent.width; spacing: Theme.space.s2
                        // outlined pills with an icon, so they read as buttons (they were bare words)
                        Repeater {
                            model: [{ id: "laundry", icon: "local_laundry_service", label: "Laundry" }, { id: "mess", icon: "restaurant", label: "Mess menu" }, { id: "grades", icon: "school", label: "Grades" }]
                            HoverTarget {
                                id: cbtn
                                required property var modelData
                                width: cbRow.implicitWidth + 24; height: 32; radius: height / 2
                                activeFocusOnTab: true
                                function go() { Planner.open = false; Amazecc.launch(modelData.id); }
                                onClicked: go()
                                Keys.onReturnPressed: go()
                                Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.withAlpha(Theme.text, cbtn.activeFocus ? 0.1 : 0.05); border.width: 1; border.color: cbtn.activeFocus ? Theme.accent : Theme.border }
                                Row { id: cbRow; anchors.centerIn: parent; spacing: 6
                                      LIcon { icon: cbtn.modelData.icon; size: 15; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                      LText { role: "caption"; text: cbtn.modelData.label; anchors.verticalCenter: parent.verticalCenter } }
                            }
                        }
                    }
                }
            }

            // ── Your week: screen time & focus (services/ScreenTime, this machine only) ──
            Section {
                id: weekCard
                visible: tabMotion.presentedKey === "week"
                title: "Your week"
                property bool menu: false
                property bool confirmClear: false
                readonly property var w: ScreenTime.week
                readonly property var todayData: ScreenTime.days.length ? ScreenTime.days[ScreenTime.days.length - 1] : null
                headerRight: [
                    LText { visible: ScreenTime.enabled && weekCard.todayData !== null; role: "panelCaption"; color: Theme.textMuted
                            text: ScreenTime.fmt(weekCard.todayData?.total ?? 0) + " today" + (weekCard.w.avg > 0 ? " · avg " + ScreenTime.fmt(weekCard.w.avg) : "")
                            anchors.verticalCenter: parent.verticalCenter },
                    HoverTarget { visible: ScreenTime.enabled; width: 24; height: 24; onClicked: { weekCard.menu = !weekCard.menu; weekCard.confirmClear = false; }
                                  LIcon { anchors.centerIn: parent; icon: "more_horiz"; size: 16; color: Theme.textMuted } }
                ]
                Column {
                    width: parent.width
                    spacing: Theme.space.s2

                    // Settings, behind ⋯
                    Row {
                        visible: weekCard.menu || !ScreenTime.enabled
                        spacing: Theme.space.s2
                        HoverTarget {
                            width: recRow.implicitWidth + 18; height: 26; radius: height / 2
                            onClicked: Persist.data.screenTime = !ScreenTime.enabled
                            Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: "transparent"; border.width: 1; border.color: Theme.border }
                            Row { id: recRow; anchors.centerIn: parent; spacing: 5
                                  LIcon { icon: ScreenTime.enabled ? "pause_circle" : "play_circle"; size: 14; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                  LText { role: "panelCaption"; text: ScreenTime.enabled ? "Stop recording" : "Record screen time"; anchors.verticalCenter: parent.verticalCenter } }
                        }
                        HoverTarget {
                            visible: ScreenTime.enabled
                            width: clrRow.implicitWidth + 18; height: 26; radius: height / 2
                            onClicked: { if (weekCard.confirmClear) { ScreenTime.clearHistory(); weekCard.confirmClear = false; weekCard.menu = false; } else weekCard.confirmClear = true; }
                            Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: weekCard.confirmClear ? Theme.withAlpha(Theme.error, 0.14) : "transparent"; border.width: 1; border.color: weekCard.confirmClear ? Theme.withAlpha(Theme.error, 0.4) : Theme.border }
                            Row { id: clrRow; anchors.centerIn: parent; spacing: 5
                                  LIcon { icon: "delete"; size: 14; color: weekCard.confirmClear ? Theme.error : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                  LText { role: "panelCaption"; color: weekCard.confirmClear ? Theme.error : Theme.text; text: weekCard.confirmClear ? "Press again to clear" : "Clear history"; anchors.verticalCenter: parent.verticalCenter } }
                        }
                    }
                    LText {
                        visible: weekCard.menu || !ScreenTime.enabled
                        width: parent.width; wrapMode: Text.Wrap
                        role: "panelCaption"; color: Theme.textMuted
                        text: "Counts which app is in front. Stays on this computer for 60 days."
                    }

                    // 7 small bars, today accented; the focused part of each day is brighter
                    Row {
                        id: bars
                        visible: ScreenTime.enabled && ScreenTime.days.length > 0
                        width: parent.width
                        height: 58
                        readonly property real peak: Math.max(3600, ...ScreenTime.days.map(d => d.total))
                        Repeater {
                            model: ScreenTime.days
                            delegate: Item {
                                required property var modelData
                                required property int index
                                readonly property bool isToday: index === ScreenTime.days.length - 1
                                width: bars.width / 7; height: bars.height
                                Rectangle {
                                    id: dayBar
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: dayLbl.top; bottomMargin: 4 }
                                    width: 14; radius: Theme.radius.xs
                                    height: Math.max(3, (parent.height - 18) * modelData.total / bars.peak)
                                    color: parent.isToday ? Theme.withAlpha(Theme.accent, 0.35) : Theme.withAlpha(Theme.text, 0.10)
                                    Behavior on height { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                                    Rectangle {   // focused time
                                        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                                        width: parent.width; radius: Theme.radius.xs
                                        height: modelData.total > 0 ? parent.height * Math.min(1, modelData.focus / modelData.total) : 0
                                        color: parent.parent.isToday ? Theme.accent : Theme.withAlpha(Theme.text, 0.28)
                                    }
                                }
                                LText {
                                    id: dayLbl
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                                    role: "panelCaption"
                                    color: parent.isToday ? Theme.accent : Theme.textMuted
                                    text: Qt.formatDate(new Date(modelData.date + "T12:00"), "ddd").charAt(0)
                                }
                            }
                        }
                    }

                    // Top apps this week
                    Row {
                        visible: ScreenTime.enabled && weekCard.w.top.length > 0
                        width: parent.width
                        Repeater {
                            model: weekCard.w.top
                            delegate: Column {
                                required property var modelData
                                width: parent.width / 5
                                spacing: 3
                                Image {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 22; height: 22
                                    sourceSize: Qt.size(44, 44)
                                    source: ScreenTime.iconOf(modelData.id)
                                    asynchronous: false
                                }
                                LText { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, parent.width - 4); elide: Text.ElideRight
                                        role: "panelCaption"; color: Theme.textSecondary; text: ScreenTime.nameOf(modelData.id) }
                                LText { anchors.horizontalCenter: parent.horizontalCenter; role: "panelCaption"; color: Theme.textMuted; text: ScreenTime.fmt(modelData.secs) }
                            }
                        }
                    }

                    // Focus
                    Flow {
                        visible: ScreenTime.enabled && weekCard.w.total > 0
                        width: parent.width
                        spacing: Theme.space.s3
                        Row { spacing: 4
                              LIcon { icon: "self_improvement"; size: 14; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                              LText { role: "panelCaption"; color: Theme.textSecondary; text: ScreenTime.fmt(weekCard.w.focus) + " focused"; anchors.verticalCenter: parent.verticalCenter } }
                        Row { spacing: 4
                              LIcon { icon: "timer"; size: 14; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                              LText { role: "panelCaption"; color: Theme.textSecondary; text: weekCard.w.rounds + (weekCard.w.rounds === 1 ? " Pomodoro round" : " Pomodoro rounds"); anchors.verticalCenter: parent.verticalCenter } }
                        LText { role: "panelCaption"; color: Theme.textMuted; text: ScreenTime.fmt(weekCard.w.total) + " this week" }
                    }
                    LText {
                        visible: ScreenTime.enabled && weekCard.w.total === 0 && ScreenTime.days.length > 0
                        role: "panelCaption"; color: Theme.textMuted
                        text: "Nothing recorded yet — it fills in as you work."
                    }
                }
            }

            // ── The scratchpad: its first line; it opens in Lumen Notes ──
            HoverTarget {
                visible: tabMotion.presentedKey === "today"
                x: -Theme.space.s2
                width: parent.width + Theme.space.s2 * 2; height: 36; radius: Theme.radius.sm
                Accessible.name: "Open the scratchpad"
                onClicked: { Planner.open = false; Notes.launch("Scratchpad.md"); }
                LText {
                    anchors { left: parent.left; leftMargin: Theme.space.s2; right: openIcon.left; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight; color: Theme.textSecondary
                    text: Planner.notes.trim().split("\n")[0].replace(/^#+\s*/, "") || "Open the scratchpad"
                }
                LIcon { id: openIcon; anchors { right: parent.right; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter } icon: "open_in_new"; size: 16; color: Theme.textMuted }
            }
        }
        }
    }
}

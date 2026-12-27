// The Ribbon's inner shoulders (DESIGN.md §30): once the bar has merged, the
// glass either side of the island carries a few calm chips — only the ones
// that have something to say right now, nearest-to-the-island first:
//
//   left   now playing (art, title, play/pause) · Focus mode / timer
//   right  low battery · your next event or class · the computer straining
// Weather lives in the planner, Halo is Super+Shift+Space.
//
// They follow the island's width as it grows and shrinks, and a chip that
// wouldn't fit before the app menu / status pill simply isn't shown.
import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    required property bool shown
    required property real leftLimit        // x where the left shoulder must stop (app menu's right edge)
    required property real rightLimit       // x where the right shoulder must stop (status pill's left edge)

    readonly property real gap: Theme.space.s3
    property real islandHalf: Island.shapeWidth / 2
    readonly property real centre: width / 2
    Behavior on islandHalf { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }

    // Sysinfo samples while the Ribbon wants to know about a busy system
    // (a request per screen, not a Binding: bars on other screens would override it)
    readonly property string sysKey: "ribbon:" + Math.random().toString(36).slice(2)
    onShownChanged: Sysinfo.request(sysKey, shown ? "ribbon" : "")
    Component.onCompleted: Sysinfo.request(sysKey, shown ? "ribbon" : "")
    Component.onDestruction: Sysinfo.request(sysKey, "")

    // Busy for half a minute, not for a moment: a build starting isn't news
    property bool cpuStrained: false
    readonly property bool cpuHigh: Sysinfo.cpu > 0.85
    onCpuHighChanged: if (!cpuHigh) cpuStrained = false
    Timer { interval: 30000; running: root.shown && root.cpuHigh && !root.cpuStrained; onTriggered: root.cpuStrained = true }

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property var nextEvent: {
        const now = clock.date.getTime();
        const e = (Planner.upcoming ?? []).find(e => !e.allDay && e.when > now - 5 * 60000 && e.when - now < 3 * 3600000);
        return e ?? null;
    }
    function inText(ms) {
        const m = Math.round((ms - clock.date.getTime()) / 60000);
        if (m <= 0) return "now";
        if (m < 60) return "in " + m + " min";
        return "at " + Qt.formatTime(new Date(ms), Theme.timeFormatFull);
    }

    // ── left shoulder: grows leftward from the island ──
    Shoulder {
        id: left
        alone: !root.shown && onAir.want
        rightToLeft: true
        x: root.centre - root.islandHalf - root.gap - width
        room: root.centre - root.islandHalf - root.gap - root.leftLimit - root.gap

        // On air: the mic or camera is in use (a privacy light; always first)
        Chip {
            id: onAir
            always: true
            want: Meeting.onAir || Meeting.live || MeetingNotes.recording
            onClicked: DesktopTools.show("meeting", "left")
            Rectangle {
                width: 8; height: 8; radius: height / 2
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.error
                SequentialAnimation on opacity {
                    running: onAir.fits && !Theme.reducedMotion; loops: Animation.Infinite; alwaysRunToEnd: true
                    NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                }
            }
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: MeetingNotes.recording ? "edit_note" : Meeting.icon; size: 15; fill: 1; color: Theme.error }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "barCaption"; color: Theme.text
                    text: MeetingNotes.recording ? "Notes · " + MeetingNotes.minutes(clock.date.getTime()) + " min" : Meeting.label }
        }
        // The call is over, its notes are being written
        Chip {
            want: MeetingNotes.busy && !MeetingNotes.recording
            onClicked: DesktopTools.show("meeting", "left")
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: "edit_note"; size: 15; color: Theme.accent }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "barCaption"; text: "Notes · " + Math.round(MeetingNotes.progress * 100) + "%" }
        }
        // A long file operation stays reachable while you work elsewhere.
        Chip {
            id: transfers
            want: FileOperations.remaining > 0
            onClicked: DesktopTools.show("operations", "left")
            readonly property var job: FileOperations.jobs.find(j => j.id === FileOperations.activeId)
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: "swap_horiz"; size: 15; color: Theme.accent }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "barCaption"; text: transfers.job ? "Files · " + Math.round(transfers.job.progress * 100) + "%" : "Files · " + FileOperations.remaining }
        }
        // Updates you started: how far they are, wherever you work meanwhile
        Chip {
            want: Updates.installing && !Updates.quiet
            onClicked: SettingsState.launch("updates")
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: "downloading"; size: 15; color: Theme.accent }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "barCaption"
                    text: Updates.phase === "system" && Updates.steps > 0 ? (Updates.stage === "download" ? "Downloading · " : "Installing · ") + Math.floor(100 * Updates.progress) + "%" : "Updating" }
        }
        // Messages (Lumen Inbox): a call, or how many chats are waiting
        Chip {
            id: messages
            readonly property var waiting: Inbox.unreadConversations
            readonly property bool hush: ShareScreen.active && Persist.data.shareQuiet       // others see the bar too
            want: WhatsApp.enabled && WhatsApp.cfg.ribbon && (Inbox.call !== null || waiting.length > 0)
            // Click: reply (or open WhatsApp for a call) · right/middle-click: clear
            onClicked: m => {
                if (m.button === Qt.RightButton || m.button === Qt.MiddleButton) { Inbox.call = null; Inbox.dismissAll(); return; }
                Inbox.call ? Inbox.focusApp(Inbox.call.provider) : Inbox.showPanel(waiting.length === 1 ? waiting[0].key : "");
            }
            LIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: Inbox.call ? (Inbox.call.video ? "videocam" : "call") : "forum"
                size: 15; fill: 1; color: Theme.accent
                SequentialAnimation on opacity {
                    running: Inbox.call !== null && !Theme.reducedMotion; loops: Animation.Infinite; alwaysRunToEnd: true
                    NumberAnimation { to: 0.35; duration: 600 } NumberAnimation { to: 1; duration: 600 }
                }
            }
            LText {
                anchors.verticalCenter: parent.verticalCenter
                role: "barCaption"
                width: Math.min(implicitWidth, 150)
                elide: Text.ElideRight
                text: Inbox.call ? (messages.hush ? "Call" : Inbox.call.title + " · calling")
                    : messages.waiting.length === 1 && !messages.hush ? messages.waiting[0].title + (messages.waiting[0].unread > 1 ? " · " + messages.waiting[0].unread : "")
                    : Inbox.unreadTotal + " in " + messages.waiting.length + " chats"
            }
        }
        Chip {
            id: media
            want: Media.present
            // left: the player in the island · middle: play/pause · right: next ·
            // back/forward buttons: previous/next · scroll: this player's volume
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton
            onClicked: m => {
                if (m.button === Qt.MiddleButton) Media.toggle();
                else if (m.button === Qt.RightButton || m.button === Qt.ForwardButton) Media.next();
                else if (m.button === Qt.BackButton) Media.previous();
                else Island.togglePinned();
            }
            onWheel: w => {
                const p = Media.active;
                if (!p?.volumeSupported) return;
                p.volume = Math.max(0, Math.min(1, p.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)));
            }
            // how far the song is: a hairline under the title. Read here, not through
            // positionChanged(), which would wake every other media widget too
            property real at: 0
            function readAt() { at = Media.length > 0 ? Math.max(0, Math.min(1, (Media.active?.position ?? 0) / Media.length)) : 0; }
            Timer { interval: 3000; repeat: true; running: media.fits && root.shown && Media.playing && Media.length > 0; triggeredOnStart: true; onTriggered: media.readAt() }
            LText {
                id: song
                // a new song slides up into place
                onTextChanged: { media.readAt(); if (media.fits && !Theme.reducedMotion) swap.restart(); }
                transform: Translate { id: songMove }
                ParallelAnimation {
                    id: swap
                    NumberAnimation { target: songMove; property: "y"; from: 8; to: 0; duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
                    NumberAnimation { target: song; property: "opacity"; from: 0; to: 1; duration: Theme.motion.normal }
                }
                Rectangle {
                    visible: Media.length > 0
                    anchors { left: parent.left; right: parent.right; top: parent.bottom; topMargin: 2 }
                    height: 2; radius: 1; color: Theme.withAlpha(Theme.text, 0.12)
                    Rectangle { height: parent.height; radius: 1; color: Theme.withAlpha(Theme.text, 0.55); width: parent.width * media.at }
                }
                anchors.verticalCenter: parent.verticalCenter
                role: "barCaption"
                width: Math.min(implicitWidth, 200)
                elide: Text.ElideRight
                text: Media.title + (Media.artist ? "  ·  " + Media.artist : "")
                color: Media.playing ? Theme.text : Theme.textSecondary
            }
            HoverTarget {
                width: 20; height: 20
                anchors.verticalCenter: parent.verticalCenter
                onClicked: Media.active?.togglePlaying()
                LIcon { anchors.centerIn: parent; icon: Media.playing ? "pause" : "play_arrow"; size: 15; fill: 1; color: Theme.textSecondary }
            }
        }
        Chip {
            // Caffeine on: a cup and, with a timer, what's left. Click: options
            want: Caffeine.on
            onClicked: Sidebar.showDetail("caffeine")
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: "coffee"; size: 15; fill: 1; color: Theme.accent }
            LText {
                anchors.verticalCenter: parent.verticalCenter
                role: "barCaption"
                text: Caffeine.until > 0 ? Caffeine.remainingText : "Awake"
            }
        }
        // the focus mode, by name (a running timer or Pomodoro shows in the island
        // itself — the chip repeated it beside it)
        Chip {
            want: Focus.mode !== "off"
            onClicked: Sidebar.showDetail("focus")
            LIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: Focus.current.icon
                size: 15; fill: 1; color: Theme.accent
            }
            LText {
                anchors.verticalCenter: parent.verticalCenter
                role: "barCaption"
                text: Focus.current.label
            }
        }
    }

    // ── right shoulder: grows rightward from the island ──
    Shoulder {
        id: right
        x: root.centre + root.islandHalf + root.gap
        room: root.rightLimit - root.gap - (root.centre + root.islandHalf + root.gap)

        // Time left, only when it matters: on battery and below 30 %
        Chip {
            want: Battery.forecastText !== "" && (Battery.mock || (Battery.available && !Battery.pluggedIn && Battery.percentage < 0.3))
            onClicked: SettingsState.launch("power")
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: Battery.icon; size: 15; color: Battery.forecastMin < 20 ? Theme.warning : Theme.textSecondary }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "barCaption"; text: Battery.forecastText + " left"; color: Battery.forecastMin < 20 ? Theme.warning : Theme.text }
        }
        // New mail since you last looked. Click: read it · middle-click: write one · right-click: seen
        Chip {
            want: Accounts.newMail > 0
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: m => { if (m.button === Qt.MiddleButton) Accounts.compose("", "", ""); else { if (m.button === Qt.LeftButton) Accounts.openInbox(); Accounts.mailLooked(); } }
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: "mail"; size: 15; fill: 1; color: Theme.accent }
            LText { anchors.verticalCenter: parent.verticalCenter; role: "barCaption"; text: Accounts.newMail + " new" }
        }
        Chip {
            want: root.nextEvent !== null
            onClicked: Planner.toggle()
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: "event"; size: 15; color: Theme.accent }
            Named { name: root.nextEvent?.title ?? ""; detail: root.nextEvent ? root.inText(root.nextEvent.when) : "" }
        }
        // Your class (AmazeCC): the one you're in, or the next within the hour
        Chip {
            id: classChip
            readonly property var cls: Amazecc.current ?? (Amazecc.next && Amazecc.next.start - Amazecc.nowMin <= 60 ? Amazecc.next : null)
            want: Amazecc.cfg.enabled && Amazecc.cfg.islandNext && cls !== null
            onClicked: Planner.toggle()
            // attendance on the line for this course: say so, in amber
            readonly property var course: cls ? Amazecc.courses.find(c => c.id === cls.id) ?? null : null
            readonly property bool risky: !!course?.total && course.pct < Amazecc.cfg.threshold + 2
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: classChip.risky ? "shield" : classChip.cls?.kind === "lab" ? "science" : "school"; size: 15
                    color: classChip.risky ? Theme.warning : Theme.accent }
            Named {
                name: classChip.cls?.title ?? ""
                detail: !classChip.cls ? "" : (classChip.cls.venue ? classChip.cls.venue + "  ·  " : "")
                      + (Amazecc.isCurrent(classChip.cls) ? "till " + Amazecc.clockLabel(classChip.cls.end) : Amazecc.inLabel(classChip.cls.start))
                      + (classChip.risky ? "  ·  " + classChip.course.pct + "%" : "")
            }
        }
        Chip {
            // Only when something is actually straining
            readonly property bool hot: root.cpuStrained || Sysinfo.cpuTemp > 88 || (Sysinfo.memTotal > 0 && Sysinfo.memUsed / Sysinfo.memTotal > 0.9)
            want: hot && (Persist.data.barVitals ?? "busy") === "busy"      // "always": Vitals already shows it
            onClicked: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-monitor", "performance"])
            LIcon { anchors.verticalCenter: parent.verticalCenter; icon: "speed"; size: 15; color: Theme.warning }
            LText {
                anchors.verticalCenter: parent.verticalCenter
                role: "barCaption"
                text: Sysinfo.cpuTemp > 88 ? Math.round(Sysinfo.cpuTemp) + "°C"
                    : root.cpuStrained ? "CPU " + Math.round(Sysinfo.cpu * 100) + "%"
                    : "Memory " + Math.round(Sysinfo.memUsed / Sysinfo.memTotal * 100) + "%"
            }
        }
    }

    // A row of chips that shows as many as fit in `room`, in order
    component Shoulder: Row {
        id: sh
        property bool rightToLeft: false
        property real room: 0
        property bool alone: false          // no bar behind it (an empty desktop): only a chip that must be seen
        layoutDirection: rightToLeft ? Qt.RightToLeft : Qt.LeftToRight
        spacing: Theme.space.s2
        height: parent.height
        opacity: (root.shown || alone) && room > 40 ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
        // Decide which chips fit, in order
        function fit() {
            let used = 0;
            for (const c of children) {
                if (c.want === undefined) continue;
                const w = c.naturalWidth + (used > 0 ? spacing : 0);
                c.fits = c.want && (root.shown || c.always) && used + w <= room;
                if (c.fits) used += w;
            }
        }
        onRoomChanged: Qt.callLater(fit)
        Connections { target: root; function onShownChanged() { Qt.callLater(sh.fit); } }
        Component.onCompleted: Qt.callLater(fit)
    }

    // A name, and the part that matters (when, where): only the name is ever cut short
    component Named: Row {
        property string name: ""
        property string detail: ""
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        LText { role: "barCaption"; width: Math.min(implicitWidth, 150); elide: Text.ElideRight; textFormat: Text.PlainText; text: parent.name }
        LText { role: "barCaption"; color: Theme.textSecondary; textFormat: Text.PlainText; text: parent.detail }
    }

    // Text on the bar's own glass; a background appears only under the pointer
    component Chip: HoverTarget {
        id: chip
        property bool want: false
        property bool always: false
        property bool fits: false
        default property alias content: chipRow.data
        readonly property real naturalWidth: chipRow.implicitWidth + Theme.space.s2 * 2
        onWantChanged: Qt.callLater(parent.fit)
        onNaturalWidthChanged: Qt.callLater(parent.fit)
        visible: fits
        width: naturalWidth
        height: Theme.barHeight - Theme.space.s2
        anchors.verticalCenter: parent.verticalCenter
        radius: height / 2
        GlassSurface { z: -1; anchors.fill: parent; radius: chip.radius; visible: chip.always && !root.shown }
        Row { id: chipRow; anchors.centerIn: parent; spacing: 6; height: parent.height }
        // Arrives gently when it becomes relevant
        opacity: fits ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
    }
}

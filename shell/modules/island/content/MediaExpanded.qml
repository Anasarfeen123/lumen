// media (expanded): the cover, what's playing, the shared buttons and line
// (Transport, SeekLine), and one quiet row underneath.
//   ╭──────────────────────────────────────────╮
//   │ [cover]  Title                  ⏮ (⏯) ⏭ │
//   │          Artist                          │
//   │          the line being sung             │
//   │ 1:42 ~~~~~~~~~~~~~~~~~|━━━━━━━━━━━ 3:30   │
//   │ YT Music ↗            lyrics ⤮ ↻ ☾ 🎧 ⧉ │
//   ╰──────────────────────────────────────────╯
// Under the pointer, the row's left side says what an icon does.
// Lyrics (LRCLIB, Settings → Sound): the current line sits under the artist;
// the lyrics icon opens three lines that glide up as the song plays.
import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    implicitWidth: Theme.island.expandedWidth - 2 * Theme.space.s4
    implicitHeight: art.height + Theme.space.s3 + (lyricsView.visible ? lyricsView.height + Theme.space.s3 : 0) + line.height + Theme.space.s2 + foot.height
    Behavior on implicitHeight { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }

    // Lyrics are looked up only while this view is on screen
    Binding { target: Lyrics; property: "wanted"; value: root.visible || MusicApp.pipVisible || MusicApp.lockShowing }
    readonly property bool showLyrics: Lyrics.mode && Lyrics.available
    property string hint: ""

    // As it opens the parts arrive one after another: cover, words, buttons, line
    component Rise: Translate {
        id: rise
        property int step: 0
        property Item of
        property real by: 14
        y: Theme.reducedMotion ? 0 : by
        Component.onCompleted: if (!Theme.reducedMotion) { of.opacity = 0; come.start(); }
        property SequentialAnimation come: SequentialAnimation {
            PauseAnimation { duration: rise.step * 35 }
            ParallelAnimation {
                NumberAnimation { target: rise; property: "y"; to: 0; duration: Theme.motion.large * 1.2; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
                NumberAnimation { target: rise.of; property: "opacity"; to: 1; duration: Theme.motion.normal }
            }
        }
    }

    // ── the cover (click: the app · scroll: this player's volume) ──
    Art {
        id: art; source: Media.artUrl; size: 72; transform: Rise { of: art }
        // sits back a little while paused
        scale: Media.playing || Theme.reducedMotion ? 1 : 0.92
        Behavior on scale { NumberAnimation { duration: Theme.motion.large * 1.4; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
    }
    MouseArea {
        anchors.fill: art
        cursorShape: Qt.PointingHandCursor
        onClicked: { Island.unpin(); MusicApp.openPlayer(); }
        onWheel: w => {
            const p = Media.active;
            if (!p?.volumeSupported || !p.canControl) return;
            p.volume = Math.max(0, Math.min(1, p.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)));
            Island.system("volume_up", Media.playerName(p) + " · " + Math.round(p.volume * 100) + "%", "");
        }
    }
    Column {
        id: words
        transform: Rise { of: words; step: 1 }
        anchors { left: art.right; leftMargin: Theme.space.s3; right: controls.left; rightMargin: Theme.space.s3; verticalCenter: art.verticalCenter }
        spacing: 2
        SongText { width: parent.width; role: "heading"; text: Media.title || "Nothing playing" }
        SongText { width: parent.width; role: "body"; color: Theme.textSecondary; text: Media.artist; visible: text !== ""; lag: 50 }
        SongText { width: parent.width; role: "caption"; color: line.ink
                visible: !root.showLyrics && Lyrics.state === "synced" && text !== ""; text: Lyrics.current }
    }
    Transport { id: controls; dot: 40; transform: Rise { of: controls; step: 2 } anchors { right: parent.right; verticalCenter: art.verticalCenter } }

    // ── Lyrics ──
    Item {
        id: lyricsView
        visible: root.showLyrics
        anchors { left: parent.left; right: parent.right; top: art.bottom; topMargin: Theme.space.s3 }
        height: 92
        clip: true

        // Synced: three lines, the sung one bright and centred; they glide up
        ListView {
            id: lines
            anchors.fill: parent
            visible: Lyrics.state === "synced"
            model: Lyrics.state === "synced" ? Lyrics.lines : []
            interactive: false
            currentIndex: Math.max(0, Lyrics.index)
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: height / 2 - 15
            preferredHighlightEnd: height / 2 + 15
            highlightMoveDuration: Theme.reducedMotion ? 0 : 420
            highlightMoveVelocity: -1
            delegate: Item {
                required property var modelData
                required property int index
                readonly property int dist: Math.abs(index - Lyrics.index)
                readonly property bool isNow: index === Lyrics.index
                width: lines.width
                height: 30
                LText {
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: modelData.text || "♪"
                    font.pixelSize: isNow ? 17 : 13
                    font.weight: isNow ? Font.DemiBold : Font.Normal
                    color: isNow ? Theme.text : Theme.textSecondary
                    opacity: isNow ? 1 : dist === 1 ? 0.7 : 0.3
                    Behavior on font.pixelSize { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                    Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
                }
            }
        }
        // Plain lyrics (no timing): scroll through them yourself
        Flickable {
            anchors.fill: parent
            visible: Lyrics.state === "plain"
            contentHeight: plainText.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            LText { id: plainText; width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; text: Lyrics.plain; verticalAlignment: Text.AlignTop }
        }
        LText { anchors.centerIn: parent; visible: Lyrics.state === "instrumental"; color: Theme.textSecondary; text: "Instrumental" }
    }

    SeekLine { id: line; transform: Rise { of: line; step: 3 } anchors { left: parent.left; right: parent.right; bottom: foot.top; bottomMargin: Theme.space.s2 } height: 16; timeInk: Theme.textSecondary }

    // ── the row underneath ──
    Item {
        id: foot
        transform: Rise { of: foot; step: 4 }
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 28

        LText { id: said; anchors { left: parent.left; right: tools.left; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                role: "caption"; color: Theme.textSecondary; elide: Text.ElideRight; text: root.hint; opacity: root.hint ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } } }
        // the player: click to open it. Several: click one to control it
        ListView {
            id: who
            anchors { left: parent.left; leftMargin: -8; right: tools.left; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
            height: 26
            orientation: ListView.Horizontal
            spacing: 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            opacity: root.hint ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
            model: Media.players
            delegate: HoverTarget {
                required property var modelData
                readonly property bool on: modelData === Media.active
                width: name.width + 16 + (on ? 16 : 0); height: 26
                onClicked: { if (!on) { Media.choose(modelData); return; } Island.unpin(); MusicApp.openPlayer(); }
                LText { id: name; x: 8; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: on ? Theme.text : Theme.textSecondary
                        width: Math.min(implicitWidth, 120); elide: Text.ElideRight; text: Media.playerName(modelData) }
                LIcon { visible: on; anchors { left: name.right; leftMargin: 3; verticalCenter: parent.verticalCenter } icon: "arrow_outward"; size: 13; color: Theme.textSecondary }
            }
        }

        component Tool: IconButton {
            id: tool
            property string says
            property bool on: false
            width: 30; height: 28
            iconSize: 18; fill: on ? 1 : 0
            tone: on ? line.ink : Theme.textSecondary
            onContainsMouseChanged: if (containsMouse) root.hint = Qt.binding(() => tool.says); else root.hint = "";
        }
        Row {
            id: tools
            anchors { right: parent.right; rightMargin: -6; verticalCenter: parent.verticalCenter }
            visible: Media.present
            Tool { visible: Lyrics.available; icon: "lyrics"; on: Lyrics.mode; says: Lyrics.mode ? "Hide lyrics" : "Lyrics"; onActivated: Lyrics.mode = !Lyrics.mode }
            Tool { visible: Media.shuffleOk; icon: "shuffle"; on: Media.active?.shuffle ?? false; says: on ? "Shuffle is on" : "Shuffle"; onActivated: Media.toggleShuffle() }
            Tool { visible: Media.loopOk; readonly property int ls: Media.active?.loopState ?? 0; icon: ls === 1 ? "repeat_one" : "repeat"; on: ls !== 0
                   says: ls === 1 ? "Repeating this song" : ls ? "Repeating all" : "Repeat"; onActivated: Media.cycleLoop() }
            Tool { readonly property bool there: Media.active !== null && Media.onPhone(Media.active)
                   visible: Link.connected; enabled: !Handoff.busy; icon: there ? "computer" : "phone_android"; says: there ? "Continue here" : "Continue on your phone"
                   onActivated: { Island.unpin(); if (there) Handoff.toPc(); else Handoff.toPhone(); } }
            Tool { icon: "bedtime"; on: Media.sleepLeft > 0; says: on ? "Stops in " + Media.sleepLeft + " min" : "Sleep timer"; onActivated: Media.sleepCycle() }
            Tool {
                visible: Audio.sinks.length > 1
                icon: /bluez|head|buds/i.test((Audio.sink?.name ?? "") + Audio.deviceName) ? "headphones" : "speaker"
                says: "Playing on " + Audio.label(Audio.sink)
                onActivated: { const s = Audio.sinks; Audio.setSink(s[(s.indexOf(Audio.sink) + 1) % s.length]); }
            }
            Tool { icon: "picture_in_picture_alt"; on: MusicApp.pipShown; says: on ? "Close mini player" : "Mini player"
                   onActivated: { if (MusicApp.pipShown) MusicApp.closePip(); else { Island.unpin(); MusicApp.showPip(); } } }
        }
    }
}

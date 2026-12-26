// The line every player shares: what's played ripples while the music plays
// and lies flat when it's paused; hover for the time, click or drag to seek.
import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    property color ink: !Media.hasTint ? Theme.accent : !Theme.dark ? Qt.darker(Media.tint, 1.7) : Qt.lighter(Media.tint, 1.35)
    property color rest: Theme.withAlpha(Theme.text, 0.14)
    property color timeInk: Theme.textMuted
    property bool times: true               // 1:42 ━━━━ 3:30
    property bool live: visible             // on screen: only then does it follow the music
    readonly property real length: Media.length
    readonly property real position: hand.pressed ? hand.at * length : Math.min(length, Media.active?.position ?? 0)
    implicitHeight: 16
    visible: length > 0

    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: root.live && Media.playing; onTriggered: Media.active?.positionChanged() }

    LText { id: at; visible: root.times; width: root.times ? Math.max(28, implicitWidth) : 0; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: root.timeInk
            font.features: ({ "tnum": 1 }); text: Media.formatTime(root.position) }
    LText { id: total; visible: root.times; width: root.times ? Math.max(28, implicitWidth) : 0; horizontalAlignment: Text.AlignRight; role: "caption"; color: root.timeInk
            anchors { right: parent.right; verticalCenter: parent.verticalCenter } font.features: ({ "tnum": 1 }); text: Media.formatTime(root.length) }

    Item {
        id: track
        anchors { left: at.right; right: total.left; leftMargin: root.times ? Theme.space.s2 : 0; rightMargin: root.times ? Theme.space.s2 : 0; verticalCenter: parent.verticalCenter }
        height: hand.containsMouse || hand.pressed ? 5 : 4
        Behavior on height { NumberAnimation { duration: Theme.motion.micro } }
        readonly property real target: width * (root.length > 0 ? root.position / root.length : 0)
        property real played: 0
        onTargetChanged: {
            // a second of music glides; a jump or a new song sweeps there; your hand, at once
            const step = width / Math.max(1, root.length);
            glide.stop();
            if (hand.pressed || dropped.running || Theme.reducedMotion || !root.live) { played = target; return; }
            const far = Math.abs(target - played) > step * 3;
            glide.duration = far ? Theme.motion.large * 1.6 : 1000;
            glide.easing.type = far ? Easing.OutCubic : Easing.Linear;
            glide.to = target; glide.start();
        }
        NumberAnimation { id: glide; target: track; property: "played"; duration: 1000 }

        Timer { id: dropped; interval: 400 }
        Rectangle { x: track.played + 5; width: Math.max(0, track.width - x); height: track.height; radius: height / 2; color: root.rest }
        Canvas {
            id: wave
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, track.played) + 2; height: 14
            property color ink: root.ink
            Behavior on ink { ColorAnimation { duration: Theme.motion.large * 1.5 } }
            property real amp: Media.playing && !Theme.reducedMotion && !hand.containsMouse && !hand.pressed ? 2 : 0
            Behavior on amp { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            property real phase: 0
            NumberAnimation on phase { running: wave.amp > 0 && root.live; from: 0; to: 2 * Math.PI; duration: 1600; loops: Animation.Infinite }
            onPhaseChanged: requestPaint()
            onAmpChanged: requestPaint()
            onWidthChanged: requestPaint()
            onInkChanged: requestPaint()
            onPaint: {
                const g = getContext("2d"), t = track.height, mid = height / 2, end = width - t / 2;
                g.reset();
                g.lineWidth = t; g.lineCap = "round"; g.lineJoin = "round"; g.strokeStyle = ink;
                g.beginPath();
                for (let x = t / 2; x <= end; x += 2) {
                    const y = mid + amp * Math.sin(x / 6 - phase);
                    if (x === t / 2) g.moveTo(x, y); else g.lineTo(x, y);
                }
                g.stroke();
            }
        }
        Rectangle { x: Math.min(track.width - width, Math.max(0, track.played - width / 2 + 1)); anchors.verticalCenter: parent.verticalCenter
                    width: 4; height: hand.pressed ? 16 : 12; radius: 2; color: wave.ink; Behavior on height { NumberAnimation { duration: Theme.motion.micro } } }
        // the time you'd jump to
        Rectangle {
            visible: hand.containsMouse && !hand.pressed
            x: Math.max(0, Math.min(track.width - width, hand.mouseX - width / 2)); y: -24
            width: tip.implicitWidth + 12; height: 18; radius: height / 2; color: Theme.surfaceElevated
            LText { id: tip; anchors.centerIn: parent; role: "caption"; font.features: ({ "tnum": 1 }); text: Media.formatTime(root.length * hand.frac(hand.mouseX)) }
        }
        MouseArea {
            id: hand
            anchors { fill: parent; topMargin: -8; bottomMargin: -8 }
            enabled: Media.canSeek
            hoverEnabled: true
            preventStealing: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            property real at: 0
            function frac(x) { return Math.max(0, Math.min(1, x / Math.max(1, track.width))); }
            onPressed: m => at = frac(m.x)
            onPositionChanged: m => { if (pressed) at = frac(m.x); }
            onReleased: { dropped.restart(); Media.seekTo(at); }
        }
    }
}

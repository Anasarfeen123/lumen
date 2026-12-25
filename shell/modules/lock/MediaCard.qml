// Now playing: artwork, title, artist, controls, and a seekable line.
import QtQuick
import qs.theme
import qs.components
import qs.services
import qs.modules.island.content

FrostPane {
    id: root
    implicitWidth: 400
    implicitHeight: Media.length > 0 ? 88 : 64
    readonly property string lyric: (Lyrics.enabled && Lyrics.state === "synced") ? Lyrics.current : ""
    Binding { target: MusicApp; property: "lockShowing"; value: root.visible }

    // Position only moves while this is on screen and playing
    Timer {
        interval: 1000
        repeat: true
        running: root.visible && Media.playing
        onTriggered: Media.active?.positionChanged()
    }

    Art {
        id: art
        anchors { left: parent.left; top: parent.top; margins: Theme.space.s3 }
        source: Media.artUrl
        size: 40
    }
    Column {
        anchors { left: art.right; leftMargin: Theme.space.s3; right: controls.left; rightMargin: Theme.space.s3; verticalCenter: art.verticalCenter }
        spacing: 1
        LText { color: Theme.onMedia; width: parent.width; role: "bodyStrong"; text: Media.title; elide: Text.ElideRight; textFormat: Text.PlainText }
        // the line being sung takes the artist's place
        LText { width: parent.width; role: "caption"; color: Theme.withAlpha(Theme.onMedia, 0.72); visible: text !== ""; textFormat: Text.PlainText
                text: root.lyric !== "" ? root.lyric : Media.artist; elide: Text.ElideRight }
    }
    Row {
        id: controls
        anchors { right: parent.right; rightMargin: Theme.space.s3; verticalCenter: art.verticalCenter }
        spacing: Theme.space.s1
        IconButton { hoverColor: Theme.withAlpha(Theme.onMedia, 0.16); icon: "skip_previous"; tone: Theme.onMedia; iconSize: 22; anchors.verticalCenter: parent.verticalCenter; onActivated: Media.previous() }
        IconButton { hoverColor: Theme.withAlpha(Theme.onMedia, 0.16); width: 40; height: 40; icon: Media.playing ? "pause" : "play_arrow"; tone: Theme.onMedia; iconSize: 28; onActivated: Media.toggle() }
        IconButton { hoverColor: Theme.withAlpha(Theme.onMedia, 0.16); icon: "skip_next"; tone: Theme.onMedia; iconSize: 22; anchors.verticalCenter: parent.verticalCenter; onActivated: Media.next() }
    }

    // Progress: click or drag to seek
    Item {
        id: line
        visible: Media.length > 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.space.s3 }
        height: 16
        LText { id: at; width: 34; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.withAlpha(Theme.onMedia, 0.72); font.features: ({ "tnum": 1 })
                text: Media.formatTime(seek.pressed ? seek.at * Media.length : (Media.active?.position ?? 0)) }
        LText { id: total; width: 34; horizontalAlignment: Text.AlignRight; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                role: "caption"; color: Theme.withAlpha(Theme.onMedia, 0.72); font.features: ({ "tnum": 1 }); text: Media.formatTime(Media.length) }
        Item {
            id: bar
            anchors { left: at.right; right: total.left; leftMargin: Theme.space.s2; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
            height: 4
            readonly property bool canSeek: (Media.active?.canSeek ?? false) && (Media.active?.positionSupported ?? false)
            readonly property real frac: seek.pressed ? seek.at : Math.max(0, Math.min(1, (Media.active?.position ?? 0) / Math.max(1, Media.length)))
            Rectangle { anchors.fill: parent; radius: height / 2; color: Theme.withAlpha(Theme.onMedia, 0.18) }
            Rectangle { height: parent.height; radius: height / 2; color: Theme.onMedia; width: parent.width * bar.frac }
            Rectangle { x: parent.width * bar.frac - 6; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: height / 2; color: Theme.onMedia
                        visible: bar.canSeek; scale: seek.containsMouse || seek.pressed ? 1 : 0; Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } } }
            MouseArea {
                id: seek
                anchors { fill: parent; topMargin: -10; bottomMargin: -10 }
                enabled: bar.canSeek
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true
                property real at: 0
                function frac(x) { return Math.max(0, Math.min(1, x / bar.width)); }
                onPressed: m => at = frac(m.x)
                onPositionChanged: m => { if (pressed) at = frac(m.x); }
                onReleased: Media.active.position = at * Media.length
            }
        }
    }
}

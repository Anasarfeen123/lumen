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
    Transport { id: controls; dot: 38; ink: Theme.onMedia; hover: Theme.withAlpha(Theme.onMedia, 0.16); anchors { right: parent.right; rightMargin: Theme.space.s3; verticalCenter: art.verticalCenter } }
    SeekLine { live: root.visible; ink: Media.hasTint ? Qt.lighter(Media.tint, 1.35) : Theme.onMedia; rest: Theme.withAlpha(Theme.onMedia, 0.2); timeInk: Theme.withAlpha(Theme.onMedia, 0.75)
               anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.space.s3; bottomMargin: Theme.space.s2 } }
}

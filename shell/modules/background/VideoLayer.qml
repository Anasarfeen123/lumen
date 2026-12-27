// A moving wallpaper (services/Wallpapers.video): silent, looping, and still whenever nobody
// would see it move. Built only when one is chosen: it brings Qt's video player with it.
import QtQuick
import QtMultimedia

Item {
    id: root
    property string path: ""
    property bool moving: true
    property bool seen: false                   // its first frame is up; until then the still picture shows
    onPathChanged: seen = false

    MediaPlayer {
        id: player
        source: root.path ? encodeURI("file://" + root.path).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
        videoOutput: out
        loops: MediaPlayer.Infinite             // and no audioOutput: it can't make a sound
        onMediaStatusChanged: root.go()
        onErrorOccurred: (e, text) => { console.warn("wallpaper video:", text); root.seen = false; }
        onPositionChanged: if (position > 0) root.seen = true
    }
    VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
    function go() { if (moving) player.play(); else player.pause(); }
    onMovingChanged: go()
}

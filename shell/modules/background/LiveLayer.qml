// One of Lumen's own wallpapers, moving: the same picture, drawn live by the graphics chip, so it's
// sharp on any screen (shaders: live/, from scripts/wallpaper-make.py). It starts as the still
// picture under it and sways around that. 30 pictures a second is plenty at this pace.
import QtQuick
import qs.services

ShaderEffect {
    id: root
    property string name: ""
    property bool moving: true
    property var source: null                   // the still picture, for the night skies
    readonly property bool seen: status !== ShaderEffect.Error && settled       // ("Compiled" only comes once it has been drawn)
    property bool settled: false                // a new picture opens first, then it starts to move
    property real turn: 0
    readonly property real wide: width / Math.max(1, height)
    readonly property real high: height * Screen.devicePixelRatio
    readonly property real period: ({ calm: 90, slow: 45, lively: 22 })[Persist.data.wallpaperPace] ?? 45

    blending: false
    fragmentShader: name ? Qt.resolvedUrl("live/" + encodeURIComponent(name) + ".qsb") : ""
    onNameChanged: { settled = false; turn = 0; wait.restart(); }
    onStatusChanged: if (status === ShaderEffect.Error) console.warn("live wallpaper:", log)
    Timer { id: wait; interval: 1200; running: true; onTriggered: root.settled = true }
    Timer {
        property real last: 0
        interval: 33; repeat: true
        running: root.moving && root.seen
        onRunningChanged: last = 0
        onTriggered: {
            const now = Date.now();
            if (last > 0) root.turn = (root.turn + Math.min(100, now - last) / 1000 / root.period) % 1;
            last = now;
        }
    }
}

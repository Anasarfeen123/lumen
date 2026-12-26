// The cover, and the next one arriving over it: it fades in and settles from
// slightly larger once it has loaded, so there's never an empty square.
import QtQuick
import qs.theme

Item {
    id: root
    property string source: ""
    property size resolution: Qt.size(width * 2, height * 2)
    readonly property bool ready: front.status === Image.Ready
    property Image front: a
    readonly property Image back: front === a ? b : a
    clip: true

    onSourceChanged: change()
    Component.onCompleted: { a.source = source; a.opacity = 1; }
    function change() {
        if (front.source == source) return;
        if (arrive.running) arrive.complete();
        back.source = source;
        if (source !== "") back.settle();
    }
    function bring(side) {
        front = side;
        side.z = 1; root.back.z = 0;
        side.opacity = 0; side.scale = Theme.reducedMotion ? 1 : 1.16;
        arrive.restart();
    }

    component Side: Image {
        id: side
        anchors.fill: parent
        sourceSize: root.resolution
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: 0
        function settle() { if (status === Image.Ready && root.front !== side && source == root.source) root.bring(side); }
        onStatusChanged: settle()
    }
    Side { id: a }
    Side { id: b }
    // the old one stays underneath until it's covered
    ParallelAnimation {
        id: arrive
        NumberAnimation { target: root.front; property: "opacity"; to: 1; duration: Theme.motion.large * 1.2; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root.front; property: "scale"; to: 1; duration: Theme.motion.large * 1.9; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        onFinished: root.back.opacity = 0
    }
}

// The highlight behind the selected row of a list. It slides from the old row to the new one,
// so your eye can follow it; layout changes (scrolling, filtering) move it at once.
import QtQuick
import qs.theme

Rectangle {
    id: root
    property Item target: null
    property int duration: Theme.motion.normal
    property bool placed: false
    property bool sliding: false

    function place() {
        if (!target || !parent) return;
        const p = target.mapToItem(parent, 0, 0);
        x = p.x; y = p.y; width = target.width; height = target.height;
        placed = true;
    }
    function follow() { sliding = placed && !Theme.reducedMotion; place(); sliding = false; }

    z: -1
    radius: Theme.radius.sm
    color: Theme.withAlpha(Theme.text, 0.12)
    opacity: target ? 1 : 0
    onTargetChanged: target ? follow() : Qt.callLater(() => { if (!root.target) root.placed = false; })
    onParentChanged: place()

    Connections {
        target: root.target
        function onYChanged() { Qt.callLater(root.place); }
        function onWidthChanged() { Qt.callLater(root.place); }
        function onHeightChanged() { Qt.callLater(root.place); }
    }
    Connections { target: root.target?.parent ?? null; function onYChanged() { Qt.callLater(root.place); } }

    component Slide: NumberAnimation { duration: root.duration; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
    Behavior on x { enabled: root.sliding; Slide {} }
    Behavior on y { enabled: root.sliding; Slide {} }
    Behavior on width { enabled: root.sliding; Slide {} }
    Behavior on height { enabled: root.sliding; Slide {} }
}

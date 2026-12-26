// A line about the song. When the song changes the old words leave and the new
// ones come in from the side you were heading: next from the right, previous
// from the left. `lag` lets the artist follow the title.
import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    property string text: ""
    property string role: "body"
    property color color: Theme.text
    property int lag: 0
    property string was: ""
    property string now: ""
    readonly property real natural: here.implicitWidth
    implicitWidth: here.implicitWidth
    implicitHeight: here.implicitHeight
    clip: turn.running
    Component.onCompleted: now = text
    onTextChanged: {
        if (now === text) return;
        turn.stop(); was = now; now = text;
        if (Theme.reducedMotion || !visible || was === "") { was = ""; here.x = 0; here.opacity = 1; return; }
        here.opacity = 0; gone.x = 0; gone.opacity = 1; turn.start();
    }
    LText { id: gone; width: root.width; role: root.role; color: root.color; text: root.was; visible: root.was !== ""; elide: Text.ElideRight; textFormat: Text.PlainText }
    LText { id: here; width: root.width; role: root.role; color: root.color; text: root.now; elide: Text.ElideRight; textFormat: Text.PlainText }
    SequentialAnimation {
        id: turn
        PauseAnimation { duration: root.lag }
        ParallelAnimation {
            NumberAnimation { target: gone; property: "x"; to: -24 * Media.heading; duration: Theme.motion.normal * 0.6; easing.type: Easing.InQuad }
            NumberAnimation { target: gone; property: "opacity"; to: 0; duration: Theme.motion.normal * 0.5 }
            SequentialAnimation {
                PauseAnimation { duration: Theme.motion.normal * 0.5 }
                ParallelAnimation {
                    NumberAnimation { target: here; property: "x"; from: 36 * Media.heading; to: 0; duration: Theme.motion.large * 1.2; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
                    NumberAnimation { target: here; property: "opacity"; from: 0; to: 1; duration: Theme.motion.normal }
                }
            }
        }
        ScriptAction { script: root.was = "" }
    }
}

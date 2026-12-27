// One big digit of the lock screen's clock: when it changes, the new one rises in as the old one leaves.
import QtQuick
import qs.theme

Item {
    id: root
    property int pixelSize: 168
    property string digit: ""
    property string old: ""
    property string now: ""
    property real t: 1
    onDigitChanged: { if (now === "" || Theme.reducedMotion) { now = digit; return; } old = now; now = digit; turn.restart(); }
    width: Math.max(0, fresh.implicitWidth - (digit !== "" ? 5 : 0))
    height: fresh.implicitHeight
    NumberAnimation { id: turn; target: root; property: "t"; from: 0; to: 1; duration: 620; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
    Big { id: fresh; text: root.now; opacity: root.t; y: (1 - root.t) * 46 }
    Big { text: root.old; visible: root.t < 1; opacity: 1 - Math.min(1, root.t * 1.6); y: -root.t * 46 }
    component Big: Text { color: Theme.onMedia; font.family: Theme.fontUi; font.pixelSize: root.pixelSize
                          font.variableAxes: ({ "wght": 300, "ROND": 100 }); font.features: ({ "tnum": 1 }) }
}

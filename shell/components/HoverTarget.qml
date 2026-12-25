// Clickable area with the standard hover/press feedback: a surface-hover
// capsule that fades in (motion-micro). Children are laid over it.
import QtQuick
import qs.theme

MouseArea {
    id: root
    property real radius: height / 2
    property bool highlighted: false
    property bool hoverFeedback: true   // false: the item draws its own selection (no second highlight under a resting pointer)
    property color hoverColor: Theme.surfaceHover
    readonly property bool menuTarget: true     // LumenPopup moves between these with the arrow keys
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    // It gives a little under the finger and springs back: small things more, whole rows barely
    scale: pressed && !Theme.reducedMotion ? 1 - Math.min(0.06, 5 / Math.max(width, 1)) : 1
    Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: root.pressed ? 70 : Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: root.pressed ? Theme.curveStandard : Theme.curveOvershoot } }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.activeFocus ? Theme.withAlpha(Theme.text, 0.12) : root.hoverColor      // clear in Light too
        opacity: root.pressed ? 1 : ((root.containsMouse && root.hoverFeedback) || root.highlighted || root.activeFocus) ? 0.7 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
    }
}

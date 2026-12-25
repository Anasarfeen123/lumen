// A row in a window's sidebar (Settings, AmazeCC): icon and name; the current
// one is filled and its icon takes the accent.
import QtQuick
import qs.theme

HoverTarget {
    id: root
    property string icon: ""
    property string label: ""
    property bool on: false
    property var glide: null           // the list's sliding highlight, if it has one
    signal activated()
    onOnChanged: if (on && glide) glide.target = root
    onGlideChanged: if (on && glide) glide.target = root
    height: 38
    radius: Theme.radius.sm
    highlighted: (on && !glide) || activeFocus
    hoverColor: Theme.withAlpha(Theme.text, 0.12)      // shows on glass in Light too
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: label
    onClicked: activated()
    Keys.onReturnPressed: activated()
    Keys.onSpacePressed: activated()
    Row {
        anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
        spacing: Theme.space.s3
        LIcon { icon: root.icon; size: Theme.size.iconSmall; fill: root.on ? 1 : 0; color: root.on ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
        LText { role: root.on ? "bodyStrong" : "body"; text: root.label; color: root.on ? Theme.text : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
    }
}

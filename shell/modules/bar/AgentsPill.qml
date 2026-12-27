// Claude Code and Codex at a glance, beside the tray: a ring while any of them works, a
// dot and its name when one wants you. Click goes there; with several, click opens the list.
// The ring only turns in the open list: on the bar it would redraw the screen for as long as an
// agent works, which can be all day. Nothing shows while they all sit idle and you know it.
import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.components
import qs.services

HoverTarget {
    id: root
    required property var window
    readonly property var wanting: Agents.wanting
    readonly property int busy: Agents.working.length
    readonly property bool on: wanting.length > 0 || busy > 0
    readonly property string words: wanting.length === 1 ? wanting[0].name : wanting.length > 1 ? wanting.length + " want you" : busy > 1 ? String(busy) : ""

    visible: width > 1
    width: on || menu.visible ? row.implicitWidth + Theme.space.s3 * 2 : 0
    height: Theme.barHeight - Theme.space.s2
    opacity: on || menu.visible ? 1 : 0
    clip: true
    Behavior on width { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
    Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
    Accessible.role: Accessible.Button
    Accessible.name: wanting.length ? words : busy + " agents working"
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: m => {
        if (menu.shown) menu.close();
        else if (m.button === Qt.LeftButton && Agents.list.length === 1) Agents.go(Agents.list[0]);
        else menu.open();
    }

    // A thin ring with a gap, turning while it works
    component Ring: Item {
        id: ring
        property bool turning: false
        property color tone: Theme.textSecondary
        width: 12; height: 12
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: ring.tone; strokeWidth: 1.6; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 6; centerY: 6; radiusX: 4.6; radiusY: 4.6; startAngle: 0; sweepAngle: 270 }
            }
            RotationAnimation on rotation { running: ring.turning && ring.visible && !Theme.reducedMotion; from: 0; to: 360; duration: 1400; loops: Animation.Infinite }
        }
    }
    component Mark: Item {
        property string state_: "idle"          // working | wants | idle
        property bool lively: false
        width: 12; height: 12
        Ring { visible: parent.state_ === "working"; turning: parent.lively }
        Rectangle {
            anchors.centerIn: parent
            width: 8; height: 8; radius: height / 2
            visible: parent.state_ !== "working"
            color: parent.state_ === "wants" ? Theme.accent : Theme.withAlpha(Theme.text, 0.2)
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Mark { anchors.verticalCenter: parent.verticalCenter; state_: root.wanting.length ? "wants" : "working" }
        LText {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            role: "barCaption"
            width: Math.min(implicitWidth, 150)
            elide: Text.ElideRight; textFormat: Text.PlainText
            text: root.words
        }
    }

    LumenPopup {
        id: menu
        returnFocus: root
        motionOrigin: Item.TopRight
        anchor.window: root.window
        anchor.rect.x: { openings; return Math.min(root.window.width - Theme.edgeGap - contentWidth, root.mapToItem(root.window.contentItem, 0, 0).x) - margin; }
        anchor.rect.y: Theme.edgeGap + Theme.barHeight + Theme.space.s2 - margin
        contentWidth: 340
        contentHeight: body.implicitHeight + Theme.space.s2 * 2

        Column {
            id: body
            x: Theme.space.s2; y: Theme.space.s2
            width: menu.contentWidth - Theme.space.s2 * 2
            Repeater {
                model: Agents.list
                delegate: HoverTarget {
                    id: line
                    required property var modelData
                    width: body.width
                    height: 48
                    radius: Theme.radius.sm
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: title.text + ", " + detail.text
                    function choose() { menu.close(); Agents.go(modelData); }
                    onClicked: choose()
                    Keys.onReturnPressed: choose()
                    Mark {
                        id: mark
                        anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                        lively: menu.shown
                        state_: Agents.wants(line.modelData) ? "wants" : line.modelData.state
                    }
                    Column {
                        anchors { left: mark.right; leftMargin: Theme.space.s3; right: parent.right; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                        LText { id: title; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: line.modelData.name }
                        LText {
                            id: detail
                            width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                            role: "caption"; color: Theme.textSecondary
                            text: Agents.label(line.modelData) + " · " + Agents.kindName(line.modelData)
                                + (line.modelData.dir.split("/").pop() !== line.modelData.name ? " · " + line.modelData.dir.split("/").pop() : "")
                        }
                    }
                }
            }
        }
    }
    // the last session ended while the list was open
    Connections { target: Agents; function onListChanged() { if (!Agents.list.length) menu.close(); } }
}

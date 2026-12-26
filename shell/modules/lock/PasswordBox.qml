// The password pill. The real TextInput is invisible; what you see is one
// dot per character, a spinner while PAM checks, a check on success, and a
// shake + red edge on failure.
//   Enter: unlock · Esc: clear
import QtQuick
import qs.theme
import qs.components
import qs.services

FrostPane {
    id: root
    property alias input: input
    readonly property bool typing: Lock.status === "idle" || Lock.status === "failed"
    // While it checks, the pill closes round the spinner; a wrong password opens it again
    implicitWidth: typing ? 300 : implicitHeight
    Behavior on implicitWidth { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
    implicitHeight: 48
    radius: height / 2
    // Darker than the widgets: it holds text, and must read on any wallpaper
    tint: Theme.withAlpha(Theme.scrim, 0.58)
    edge: Lock.status === "failed" ? Qt.tint(Theme.error, Theme.withAlpha(Theme.onMedia, 0.25))
        : input.activeFocus && input.text !== "" ? Theme.withAlpha(Theme.onMedia, 0.35) : Theme.withAlpha(Theme.onMedia, 0.18)

    Connections {
        target: Lock
        function onFailed() { shake.restart(); }
    }

    TextInput {
        id: input
        anchors.fill: parent
        opacity: 0
        focus: true
        echoMode: TextInput.Password
        maximumLength: 256
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        Keys.onReturnPressed: { const pw = text; text = ""; Lock.submit(pw); }
        Keys.onEnterPressed: { const pw = text; text = ""; Lock.submit(pw); }
        Keys.onEscapePressed: text = ""
        // F2: scan my face now (the only trigger on battery).
        // Any other key is "I'm here": starts Face ID on AC power.
        Keys.onPressed: event => {
            if (event.key === Qt.Key_F2) { Lock.requestFace(); event.accepted = true; return; }
            Lock.intent();
            event.accepted = false;
        }
        onTextChanged: if (text !== "" && Lock.status === "failed") Lock.status = "idle"
    }

    // What it's showing: words, dots, the spinner or the tick. The next one fades in as the last one goes.
    component Face: Item {
        id: face
        property bool on: false
        property real there: 0
        anchors.centerIn: parent
        opacity: there
        visible: there > 0.01
        scale: Theme.reducedMotion ? 1 : 0.7 + 0.3 * there
        // the old one goes at once, so two are never read over each other
        onOnChanged: { arrive.stop(); there = 0; if (on) arrive.start(); }
        Component.onCompleted: if (on) { arrive.stop(); there = 1; }
        SequentialAnimation {
            id: arrive
            PauseAnimation { duration: Theme.reducedMotion ? 0 : 60 }
            NumberAnimation { target: face; property: "there"; to: 1; duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        }
    }

    // One dot per character: they pop in, shrink away when deleted, and the row stays centred
    Face {
        on: root.typing && input.text !== ""
        Row {
            id: dots
            anchors.centerIn: parent
            Repeater {
                model: 20
                delegate: Item {
                    required property int index
                    readonly property bool there: index < input.text.length
                    width: there ? 15 : 0; height: 8
                    Behavior on width { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.OutCubic } }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 8; height: 8; radius: height / 2
                        color: Theme.onMedia
                        scale: parent.there ? 1 : 0
                        Behavior on scale { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
                    }
                }
            }
        }
    }
    Face {
        on: root.typing && input.text === ""
        LText { anchors.centerIn: parent; role: "body"; color: Theme.withAlpha(Theme.onMedia, 0.72); text: "Enter password" }
    }
    Face {
        on: Lock.status === "checking"
        LIcon {
            anchors.centerIn: parent
            icon: "progress_activity"
            color: Theme.withAlpha(Theme.onMedia, 0.72)
            RotationAnimation on rotation { running: Lock.status === "checking"; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
        }
    }
    Face {
        on: Lock.status === "success"
        LIcon { anchors.centerIn: parent; icon: "check"; fill: 1; color: Theme.success }
    }

    // Enter hint
    LIcon {
        anchors { right: parent.right; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
        opacity: root.typing && input.text !== "" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
        icon: "arrow_forward"
        size: Theme.size.iconSmall
        color: Theme.withAlpha(Theme.onMedia, 0.72)
    }

    SequentialAnimation {
        id: shake
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: -12; duration: 50 }
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: 10; duration: 70 }
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: -6; duration: 60 }
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: 3; duration: 50 }
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: 0; duration: 40 }
    }
}

// Talking with Halo (services/Converse.qml): a glass sheet rises from the
// bottom of the focused screen. One thing is large: your words while you speak,
// then Halo's answer, with the question small above it. The round button shows
// the rest: bars that move with your voice or Halo's, or that it's thinking.
//   Esc closes · Space talks again · Enter sends what you typed
import QtQuick
import QtQuick.Effects
import QtQuick.Controls.Basic as QQC
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services
import "../../services/speech.js" as Speech

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool isFocused: Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? "")
    readonly property bool showing: Converse.open && isFocused
    property bool typing: false
    function talk() { typing = false; keys.forceActiveFocus(); Converse.show(); }
    // an answer is on its way or here (and you're not already saying the next thing)
    readonly property bool answering: !!Converse.last && !Voice.partial && !(Voice.listening && !Converse.followUp)
                                      && (!!Converse.last.answer || (Converse.last.state === "thinking" && Ai.busy && Ai.streamText !== ""))

    visible: showing || rise > 0.01
    anchors { top: true; left: true; right: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-voice"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    // Everywhere takes clicks from the moment it appears (no mask), nothing while it leaves.
    mask: showing ? null : nothing
    Region { id: nothing }

    // A click anywhere else closes it
    MouseArea { id: outside; anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: Converse.close() }

    // arriving: a spring up from below; leaving: down and away
    property real rise: showing ? 1 : 0
    Behavior on rise { NumberAnimation { duration: Theme.reducedMotion ? 0 : (win.showing ? 520 : 240); easing.type: win.showing ? Easing.OutBack : Easing.InCubic; easing.overshoot: 0.9 } }
    onShowingChanged: { typing = !Voice.canListen; if (showing) { field.text = ""; Qt.callLater(() => (typing ? field : keys).forceActiveFocus()); if (!Voice.canListen) Voice.refresh(); } }
    // whisper.cpp set up while the shell was running: switch to talking once the re-check says so
    Connections {
        target: Voice
        function onCanListenChanged() { if (win.showing && Voice.canListen && win.typing && field.text === "") { win.typing = false; keys.forceActiveFocus(); } }
    }

    // ── the sheet ──
    Rectangle {
        id: sheet
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }        // the sheet itself isn't "outside"
        width: Math.min(620, win.width - 48)
        height: col.implicitHeight + Theme.space.s5 * 2
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.height - height - 28 + (1 - win.rise) * (height + 60)
        radius: Theme.radius.lg + 6
        color: Theme.withAlpha(Qt.tint(Theme.surface, Theme.withAlpha(Theme.bg, 0.35)), 0.92)
        border.width: 1; border.color: Theme.withAlpha(Theme.text, 0.1)
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#000000"; shadowBlur: 1; shadowOpacity: 0.4; shadowVerticalOffset: 10; shadowHorizontalOffset: 0 }
        Behavior on height { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }

        Column {
            id: col
            x: Theme.space.s5; y: Theme.space.s5
            width: parent.width - Theme.space.s5 * 2
            spacing: Theme.space.s4

            // the headline: your words while you speak, or what to do
            LText {
                id: said
                visible: !win.answering
                width: parent.width
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                font.pixelSize: Theme.size.panelTitle; font.weight: Font.DemiBold
                color: Voice.partial || (!Voice.listening && Converse.last?.you) ? Theme.text : Theme.textSecondary
                text: Voice.partial && (Voice.listening || Voice.transcribing) ? Voice.partial      // your words, live
                    : Voice.listening ? (Converse.followUp ? "Anything else?" : "Hi" + (Halo.you ? " " + Halo.you : "") + ", what can I do?")
                    : Voice.transcribing ? "Got it…"
                    : Converse.last?.you ? Converse.last.you
                    : Voice.lastMiss === "nothing" ? "I didn't hear anything"
                    : Voice.lastMiss === "silent" ? "Your mic isn't sending any sound. Is it muted?"
                    : Voice.lastMiss === "muted" ? "Your mic is muted"
                    : Voice.lastMiss && Voice.lastMiss !== "no-stt" ? "The mic didn't work that time"
                    : !Voice.canListen ? "Type to " + Halo.name : "Tap to talk"
                onTextChanged: if (!Theme.reducedMotion && !Voice.partial) { saidIn.restart(); }     // live words just update
                NumberAnimation { id: saidIn; target: said; property: "opacity"; from: 0.2; to: 1; duration: 260 }
            }

            // Halo's answer
            Column {
                visible: win.answering
                width: parent.width
                spacing: Theme.space.s3
                // what you asked, small
                LText { visible: text !== ""; width: parent.width; color: Theme.textMuted; text: Converse.last?.you ?? ""; elide: Text.ElideRight; textFormat: Text.PlainText }
                // a card's title as the headline (when Halo did something)
                Row {
                    visible: !!Converse.last?.card
                    spacing: 8
                    Rectangle {
                        width: 30; height: 30; radius: Theme.radius.sm
                        color: Theme.withAlpha(Converse.last?.card?.tone === "concerned" ? Theme.warning : Theme.accent, 0.16)
                        LIcon { anchors.centerIn: parent; icon: Converse.last?.card?.icon ?? "auto_awesome"; size: 17; fill: 1
                                color: Converse.last?.card?.tone === "concerned" ? Theme.warning : Theme.accent }
                    }
                    LText { anchors.verticalCenter: parent.verticalCenter; role: "bodyStrong"; text: Converse.last?.card?.title ?? ""; textFormat: Text.PlainText }
                }
                LText {
                    id: answer
                    width: parent.width
                    visible: text !== ""
                    wrapMode: Text.Wrap; textFormat: Text.PlainText
                    font.pixelSize: Theme.size.panelHeading
                    color: Converse.last?.card ? Theme.textSecondary : Theme.text; lineHeight: 1.15
                    text: Converse.last?.state === "thinking" && Ai.busy ? Speech.plain(Ai.streamText, true)
                        : (Converse.last?.card ? (Converse.last.card.text || "") : Speech.plain(Converse.last?.answer ?? "", true))
                    maximumLineCount: 8; elide: Text.ElideRight
                }
                Flow {
                    visible: (Converse.last?.card?.actions ?? []).length > 0
                    width: parent.width; spacing: 6
                    Repeater {
                        model: (Converse.last?.card?.actions ?? []).filter(a => a)
                        Chip { required property var modelData; required property int index; primary: index === 0; icon: modelData.icon ?? ""; text: modelData.label; onClicked: modelData.run?.() }
                    }
                }
            }

            // a muted mic: unmute it and listen, in one tap
            Chip {
                visible: Voice.lastMiss === "muted" && !Voice.listening
                primary: true; icon: "mic"; text: "Unmute and talk"
                onClicked: Voice.unmuteAndListen()
            }

            // to start with
            Flow {
                visible: Converse.turns.length === 0 && !Voice.heardSpeech
                width: parent.width; spacing: 8
                Repeater {
                    model: [HaloCollege.on && Amazecc.next ? "What's my next class?" : "What's the weather?", "What did I miss?", "Remind me in 20 minutes to stretch"]
                    Chip { required property string modelData; text: modelData; onClicked: Converse.say(modelData) }
                }
            }

            // typing instead
            Rectangle {
                visible: win.typing
                width: parent.width; height: 46; radius: height / 2
                color: Theme.withAlpha(Theme.text, 0.06)
                border.width: 1; border.color: field.activeFocus ? Theme.withAlpha(Theme.accent, 0.6) : Theme.border
                QQC.TextField {
                    id: field
                    anchors { left: parent.left; leftMargin: 18; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    background: null; color: Theme.text
                    placeholderText: "Type to " + Halo.name + "…"; placeholderTextColor: Theme.textMuted
                    font.family: Theme.fontUi; font.pixelSize: Theme.size.heading
                    onAccepted: { if (text.trim()) Converse.say(text); text = ""; }
                    Keys.onEscapePressed: Converse.close()
                }
            }

            // the button, and what you can do
            Item {
                width: parent.width; height: 56
                Row {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: 4
                    Round { visible: !win.typing; icon: "keyboard"; text: "Type instead"; onClicked: { win.typing = true; Voice.cancel(); field.forceActiveFocus(); } }
                    Round { visible: win.typing && !Voice.canListen; icon: "mic_off"; text: "Set up voice"; onClicked: { Converse.close(); SettingsState.launch("ai"); } }
                    Round { visible: win.answering && Ai.messages.length > 0; icon: "open_in_full"; text: "Open in " + Halo.name; onClicked: { Converse.close(); Ai.show(); } }
                }
                // talk · stop, one round button
                Rectangle {
                    id: orb
                    anchors.centerIn: parent
                    visible: Voice.canListen || lively || busy
                    readonly property bool busy: !Voice.listening && !Voice.speaking && (Ai.busy || Voice.transcribing || Converse.last?.state === "thinking")
                    readonly property bool lively: (Voice.listening && Voice.micReady) || Voice.speaking
                    readonly property real loud: Voice.speaking ? Voice.mouth : Math.min(1, Voice.level)
                    width: 56; height: width; radius: width / 2
                    color: lively ? Theme.accent : Theme.withAlpha(Theme.text, orbArea.containsMouse ? 0.14 : 0.08)
                    scale: orbArea.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.motion.micro } }
                    Behavior on color { ColorAnimation { duration: Theme.motion.normal } }
                    // your voice, or Halo's
                    Row {
                        anchors.centerIn: parent
                        spacing: 3
                        opacity: orb.lively ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                        Repeater {
                            model: [0.45, 0.8, 1, 0.7, 0.4]
                            Rectangle {
                                required property real modelData
                                anchors.verticalCenter: parent.verticalCenter
                                width: 4; radius: 2; color: Theme.accentInk
                                height: 5 + (Theme.reducedMotion ? 0.5 : orb.loud) * modelData * 21
                                Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
                            }
                        }
                    }
                    LIcon {
                        anchors.centerIn: parent; size: 24; fill: 1; icon: "mic"; color: Theme.text
                        opacity: orb.lively || orb.busy ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                    }
                    LIcon {
                        anchors.centerIn: parent; size: 24; icon: "progress_activity"; color: Theme.textSecondary
                        visible: orb.busy
                        RotationAnimation on rotation { running: orb.busy && win.visible && !Theme.reducedMotion; from: 0; to: 360; duration: 1000; loops: Animation.Infinite }
                    }
                    MouseArea { id: orbArea; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                Accessible.role: Accessible.Button
                                Accessible.name: Voice.listening ? "Stop listening" : Voice.speaking ? "Stop talking" : "Talk"
                                onClicked: Voice.listening ? Voice.stopListening() : Voice.speaking ? Voice.stop() : win.talk() }
                }
                Round { anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "close"; text: "Close"; onClicked: Converse.close() }
            }
            // one quiet line, only while there's something to say about the mic
            LText {
                visible: text !== ""
                width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                role: "caption"; color: Theme.textMuted
                text: Voice.listening ? (!Voice.micReady ? (Voice.micSwitched ? "The headphones' mic didn't respond, trying the laptop's…" : "Starting the mic…")
                                         : (Voice.heardSpeech ? "I'll answer when you pause" : "Listening") + (Voice.micKind === "laptop" || Voice.micSwitched ? " on the laptop's mic" : ""))
                    : Voice.speaking ? "" : Voice.lastMiss && Voice.canListen && !win.typing ? "Tap the mic to try again" : ""
            }
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { Converse.close(); e.accepted = true; }
            else if (e.key === Qt.Key_Space && !win.typing) { if (Voice.listening) Voice.stopListening(); else if (Voice.speaking) Voice.stop(); else win.talk(); e.accepted = true; }
            else if (e.text && e.text.trim() && !win.typing) { win.typing = true; Voice.cancel(); field.text = e.text; field.forceActiveFocus(); e.accepted = true; }
        }
    }

    component Round: HoverTarget {
        id: rd
        property string icon
        property string text
        width: 40; height: 40; radius: width / 2
        activeFocusOnTab: true
        highlighted: activeFocus
        Accessible.role: Accessible.Button
        Accessible.name: text
        Keys.onReturnPressed: clicked(null)
        LIcon { anchors.centerIn: parent; icon: rd.icon; size: 20; color: Theme.textSecondary }
        // what it does, on hover
        Rectangle {
            visible: rd.containsMouse
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: 4 }
            width: tip.implicitWidth + 16; height: 24; radius: Theme.radius.sm
            color: Theme.surfaceElevated; border.width: 1; border.color: Theme.border
            LText { id: tip; anchors.centerIn: parent; role: "caption"; text: rd.text }
        }
    }
    component Chip: HoverTarget {
        id: ch
        property string icon
        property string text
        property bool primary: false
        width: chRow.implicitWidth + 26; height: 34
        scale: pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1
                    color: ch.primary ? Theme.withAlpha(Theme.accent, 0.2) : Theme.withAlpha(Theme.text, ch.containsMouse ? 0.1 : 0.06)
                    border.width: 1; border.color: ch.primary ? Theme.withAlpha(Theme.accent, 0.45) : Theme.border }
        Row { id: chRow; anchors.centerIn: parent; spacing: 7
              LIcon { visible: ch.icon !== ""; icon: ch.icon; size: 16; color: ch.primary ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
              LText { role: "body"; text: ch.text; color: ch.primary ? Theme.accent : Theme.text; anchors.verticalCenter: parent.verticalCenter } }
    }
}

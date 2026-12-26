// Talking with Halo (services/Converse.qml): a glass sheet rises from the
// bottom of the focused screen. What you said is large;
// Halo's answer under it, with what you can do about it. Suggestions to start,
// "Type instead" when speaking isn't handy.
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

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool isFocused: Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? "")
    readonly property bool showing: Converse.open && isFocused
    property bool typing: false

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
        width: Math.min(760, win.width - 48)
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

            // earlier turns, dimmed
            Repeater {
                model: Converse.turns.slice(Math.max(0, Converse.turns.length - 3), -1)
                Column {
                    required property var modelData
                    width: col.width
                    spacing: 2
                    opacity: 0.45
                    LText { visible: !!modelData.you; width: parent.width; role: "body"; color: Theme.textSecondary; text: modelData.you; elide: Text.ElideRight; textFormat: Text.PlainText }
                    LText { visible: !!modelData.answer; width: parent.width; role: "caption"; color: Theme.textMuted; text: modelData.answer; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.PlainText }
                }
            }

            // the mic, plainly: starting → on (talk now) → working out what you said
            Rectangle {
                id: micPill
                readonly property bool live: Voice.listening && Voice.micReady
                visible: Voice.listening || Voice.transcribing
                width: micRow.implicitWidth + 24; height: 30; radius: height / 2
                color: live ? Theme.withAlpha(Theme.error, 0.16) : Theme.withAlpha(Theme.text, 0.06)
                border.width: 1; border.color: live ? Theme.withAlpha(Theme.error, 0.5) : Theme.border
                Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
                Row {
                    id: micRow
                    anchors.centerIn: parent; spacing: 8
                    // a recording dot that breathes while the mic is open
                    Rectangle {
                        id: recDot
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8; height: 8; radius: height / 2
                        color: micPill.live ? Theme.error : Theme.textMuted
                        SequentialAnimation on opacity {
                            running: micPill.live && win.visible && !Theme.reducedMotion; loops: Animation.Infinite
                            NumberAnimation { to: 0.3; duration: 600 } NumberAnimation { to: 1; duration: 600 }
                            onRunningChanged: if (!running) recDot.opacity = 1
                        }
                    }
                    LIcon { anchors.verticalCenter: parent.verticalCenter; icon: Voice.transcribing ? "graphic_eq" : "mic"; size: 16; fill: micPill.live ? 1 : 0
                            color: micPill.live ? Theme.error : Theme.textSecondary }
                    LText { anchors.verticalCenter: parent.verticalCenter; role: "caption"; textFormat: Text.PlainText
                            color: micPill.live ? Theme.text : Theme.textSecondary
                            text: Voice.transcribing ? "Mic off · working out what you said"
                                : !Voice.micReady ? (Voice.micSwitched ? "Headphones' mic didn't respond · trying the laptop's…" : "Starting the mic…")
                                : Voice.micSwitched ? (Voice.heardSpeech ? "Mic on · hearing you" : "Mic on · talk now") + " · laptop mic (headphones' didn't respond)"
                                : (Voice.heardSpeech ? "Mic on · hearing you" : "Mic on · talk now") + (Voice.micKind === "laptop" ? " · laptop mic" : "") }
                }
            }

            // what you said — big, as it arrives
            LText {
                id: said
                width: parent.width
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                font.pixelSize: Theme.size.panelTitle; font.weight: Font.DemiBold
                color: Converse.last?.you || Voice.partial ? Theme.text : Theme.textMuted
                text: Voice.partial && (Voice.listening || Voice.transcribing) ? Voice.partial      // your words, live
                    : Voice.listening ? (!Voice.micReady ? "One moment…" : Voice.heardSpeech ? "Listening…" : (Converse.followUp ? "Anything else?" : "Hi" + (Halo.you ? " " + Halo.you : "") + ", what can I do?"))
                    : Voice.transcribing ? "Got it…"
                    : Converse.last?.you ? Converse.last.you
                    : Voice.lastMiss === "nothing" ? "I didn't hear anything"
                    : Voice.lastMiss === "silent" ? "Your mic isn't sending any sound. Is it muted?"
                    : Voice.lastMiss === "muted" ? "Your mic is muted"
                    : Voice.lastMiss && Voice.lastMiss !== "no-stt" ? "The mic didn't work that time"
                    : !Voice.canListen ? "Type to " + Halo.name : "Tap to talk"
                onTextChanged: if (!Theme.reducedMotion && !Voice.partial) { saidIn.restart(); }     // live words just update
                opacity: 1
                transform: Translate { id: saidT; y: 0 }
                ParallelAnimation {
                    id: saidIn
                    NumberAnimation { target: said; property: "opacity"; from: 0.2; to: 1; duration: 260 }
                    NumberAnimation { target: saidT; property: "y"; from: 8; to: 0; duration: 320; easing.type: Easing.OutCubic }
                }
            }

            // Halo's answer
            Column {
                visible: !!Converse.last && (Converse.last.state === "thinking" || !!Converse.last.answer)
                width: parent.width
                spacing: Theme.space.s3
                // thinking: three dots that breathe in turn
                Row {
                    visible: Converse.last?.state === "thinking" && !(Ai.busy && Ai.streamText)
                    spacing: 7
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            width: 9; height: 9; radius: height / 2; color: Theme.accent
                            SequentialAnimation on opacity { running: win.visible && !Theme.reducedMotion; loops: Animation.Infinite
                                PauseAnimation { duration: index * 160 } NumberAnimation { to: 0.25; duration: 360 } NumberAnimation { to: 1; duration: 360 } PauseAnimation { duration: (2 - index) * 160 } }
                        }
                    }
                }
                LText {
                    width: parent.width
                    visible: text !== ""
                    wrapMode: Text.Wrap; textFormat: Text.PlainText
                    font.pixelSize: Theme.size.panelHeading
                    color: Theme.textSecondary
                    text: Converse.last?.state === "thinking" && Ai.busy ? Voice.speakable(Ai.streamText) || Ai.streamText
                        : (Converse.last?.card ? (Converse.last.card.text || "") : (Converse.last?.answer ?? ""))
                    maximumLineCount: 8; elide: Text.ElideRight
                }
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
                visible: Converse.turns.length === 0
                width: parent.width; spacing: 8
                Repeater {
                    model: [HaloCollege.on && Amazecc.next ? "What's my next class?" : "What's the weather?", "What did I miss?", "Remind me in 20 minutes to stretch"]
                    Chip { required property string modelData; icon: "chat_bubble"; text: modelData; onClicked: Converse.say(modelData) }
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
                width: parent.width; height: 64
                Chip { anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                       icon: win.typing ? "mic" : "keyboard"; text: win.typing ? (Voice.canListen ? "Talk instead" : "Voice needs whisper.cpp") : "Type instead"
                       onClicked: { if (win.typing && Voice.canListen) { win.typing = false; Converse.show(); keys.forceActiveFocus(); } else if (!win.typing) { win.typing = true; Voice.cancel(); field.forceActiveFocus(); } else SettingsState.launch("ai"); } }
                // around it while the mic is open: grows with your voice
                Rectangle {
                    anchors.centerIn: orb
                    readonly property bool live: Voice.listening && Voice.micReady
                    width: orb.width + 14 + (live ? Math.min(1, Voice.level) * 22 : 0); height: width; radius: width / 2
                    color: "transparent"
                    border.width: 2; border.color: Theme.withAlpha(live ? Theme.error : Theme.text, live ? 0.7 : 0.18)
                    visible: Voice.listening
                    Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                }
                // talk · stop, one round button
                Rectangle {
                    id: orb
                    anchors.centerIn: parent
                    readonly property bool busy: !Voice.listening && !Voice.speaking && (Ai.busy || Voice.transcribing || Converse.last?.state === "thinking")
                    width: 56; height: width; radius: width / 2
                    color: Voice.listening || Voice.speaking ? Theme.accent : Theme.withAlpha(Theme.text, orbArea.containsMouse ? 0.14 : 0.08)
                    Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
                    LIcon {
                        anchors.centerIn: parent; size: 24; fill: 1
                        icon: orb.busy ? "progress_activity" : Voice.speaking ? "stop" : "mic"
                        color: Voice.listening || Voice.speaking ? Theme.accentInk : Theme.text
                        RotationAnimation on rotation { running: orb.busy && !Theme.reducedMotion; from: 0; to: 360; duration: 1000; loops: Animation.Infinite; onStopped: target.rotation = 0 }
                    }
                    MouseArea { id: orbArea; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Voice.listening ? Voice.stopListening() : Voice.speaking ? Voice.stop() : Converse.show() }
                }
                LText { anchors { left: orb.right; leftMargin: 14; verticalCenter: parent.verticalCenter } role: "caption"; color: Theme.textMuted
                        text: Voice.listening ? (!Voice.micReady ? "Starting the mic…" : Voice.heardSpeech ? "I'll stop when you pause" : "Go ahead, I'm listening")
                            : Voice.speaking ? "Tap to stop" : Voice.lastMiss && Voice.canListen ? "Tap to try again" : Voice.canListen ? "Tap to talk" : "" }
                Chip { anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "close"; text: "Done"; onClicked: Converse.close() }
            }
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { Converse.close(); e.accepted = true; }
            else if (e.key === Qt.Key_Space && !win.typing) { if (Voice.listening) Voice.stopListening(); else if (Voice.speaking) Voice.stop(); else Converse.show(); e.accepted = true; }
            else if (e.text && e.text.trim() && !win.typing) { win.typing = true; Voice.cancel(); field.text = e.text; field.forceActiveFocus(); e.accepted = true; }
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

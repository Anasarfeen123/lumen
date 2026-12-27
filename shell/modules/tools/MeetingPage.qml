// Everything a call needs in one place: the call, which microphone and speakers,
// and what the desktop does meanwhile.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

Flickable {
    id: root
    contentHeight: content.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
    SystemClock { id: clock; precision: MeetingNotes.recording ? SystemClock.Seconds : SystemClock.Minutes }
    Component.onCompleted: MeetingNotes.list()
    function elapsed(ms) {
        const s = Math.max(0, Math.floor(ms / 1000));
        const two = n => String(n).padStart(2, "0");
        return (s >= 3600 ? Math.floor(s / 3600) + ":" + two(Math.floor(s / 60) % 60) : Math.floor(s / 60)) + ":" + two(s % 60);
    }

    component Heading: LText { role: "bodyStrong"; color: Theme.textSecondary; leftPadding: Theme.space.s3; bottomPadding: Theme.space.s1 }
    // One device: the one in use has the tick
    component Device: HoverTarget {
        property string name
        property bool on
        width: content.width; height: 40; radius: Theme.radius.sm
        activeFocusOnTab: true; highlighted: activeFocus
        Accessible.name: name
        Keys.onReturnPressed: clicked(null)
        LText { anchors { left: parent.left; leftMargin: Theme.space.s3; right: tick.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                role: parent.on ? "bodyStrong" : "body"; color: parent.on ? Theme.text : Theme.textSecondary; elide: Text.ElideRight; text: parent.name }
        LIcon { id: tick; anchors { right: parent.right; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter } visible: parent.on; icon: "check"; size: Theme.size.iconSmall; color: Theme.accent }
    }
    component Toggle: HoverTarget {
        property string icon
        property string name
        property bool on
        signal flipped()
        width: content.width; height: 44; radius: Theme.radius.sm
        onClicked: flipped()
        LIcon { id: glyph; x: Theme.space.s3; anchors.verticalCenter: parent.verticalCenter; icon: parent.icon; size: Theme.size.iconSmall; color: Theme.textSecondary }
        LText { anchors { left: glyph.right; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter } text: parent.name }
        LSwitch { anchors { right: parent.right; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter } checked: parent.on; onToggled: parent.flipped() }
    }

    Column {
        id: content; width: root.width; spacing: Theme.space.s5
        Column {
            width: parent.width; spacing: Theme.space.s3
            LText { visible: Meeting.live; role: "heading"; leftPadding: Theme.space.s3
                    text: Meeting.label + (Meeting.since ? " · " + Math.floor(Math.max(0, clock.date.getTime() - Meeting.since) / 60000) + " min" : "") }
            Flow {
                width: parent.width; spacing: Theme.space.s2
                ToolButton { glyph: Audio.micMuted ? "mic_off" : "mic"; label: Audio.micMuted ? "Unmute" : "Mute"; enabled: Audio.source !== null; onClicked: Audio.toggleMicMute() }
                ToolButton { visible: Meeting.meetingWindow !== null; glyph: "open_in_new"; label: "Return to call"; onClicked: DesktopTools.returnToCall() }
                ToolButton { glyph: "photo_camera_front"; label: "Camera preview"; onClicked: DesktopTools.cameraPreview() }
            }
        }
        Column {
            width: parent.width; spacing: Theme.space.s3
            Heading { text: "Notes"; bottomPadding: 0 }
            Row {
                visible: MeetingNotes.recording; leftPadding: Theme.space.s3; spacing: Theme.space.s3
                Rectangle { width: 10; height: 10; radius: 5; color: Theme.error; anchors.verticalCenter: parent.verticalCenter }
                LText { role: "heading"; anchors.verticalCenter: parent.verticalCenter; font.features: { "tnum": 1 }; text: root.elapsed(clock.date.getTime() - (MeetingNotes.rec.began ?? 0)) }
                LText { visible: (MeetingNotes.rec.marks ?? 0) > 0; anchors.verticalCenter: parent.verticalCenter; color: Theme.textSecondary; text: MeetingNotes.rec.marks + " marked" }
            }
            LText { visible: MeetingNotes.recording && MeetingNotes.rec.quiet === true; width: parent.width; leftPadding: Theme.space.s3; rightPadding: Theme.space.s3; wrapMode: Text.Wrap; color: Theme.warning
                    text: "I can't hear the others yet. Is the call playing on the speakers chosen below?" }
            Flow {
                width: parent.width; spacing: Theme.space.s2
                ToolButton { visible: !MeetingNotes.recording; primary: true; glyph: "edit_note"; label: "Take notes"; onClicked: MeetingNotes.start() }
                ToolButton { visible: !MeetingNotes.recording; glyph: "edit"; label: "Write my own"; onClicked: DesktopTools.meetingNotes() }
                ToolButton { visible: MeetingNotes.recording; primary: true; glyph: "star"; label: "Mark this moment"; onClicked: MeetingNotes.mark() }
                ToolButton { visible: MeetingNotes.recording; glyph: "history"; label: MeetingNotes.catchingUp ? "Listening back…" : "Catch me up"; enabled: !MeetingNotes.catchingUp; onClicked: MeetingNotes.catchUp(5) }
                ToolButton { visible: MeetingNotes.recording; glyph: "stop_circle"; label: "Finish"; onClicked: MeetingNotes.stop() }
                ToolButton { visible: MeetingNotes.recording; glyph: "delete"; label: discard.armed ? "Throw it away?" : "Discard"
                             onClicked: { if (discard.armed) MeetingNotes.discard(); discard.armed = !discard.armed; if (discard.armed) discard.restart(); }
                             Timer { id: discard; property bool armed: false; interval: 4000; onTriggered: armed = false } }
            }
            // What you missed
            Rectangle {
                visible: MeetingNotes.catchup !== null
                width: parent.width; height: missed.implicitHeight + Theme.space.s4 * 2; radius: Theme.radius.md; color: Theme.withAlpha(Theme.text, .05)
                Column {
                    id: missed
                    readonly property var c: MeetingNotes.catchup ?? ({})
                    readonly property var said: (c.points ?? []).length ? c.points : (c.last ?? [])
                    x: Theme.space.s4; y: Theme.space.s4; width: parent.width - 2 * x; spacing: Theme.space.s2
                    LText { visible: !!missed.c.asked; width: parent.width; wrapMode: Text.Wrap; role: "bodyStrong"; textFormat: Text.PlainText; text: "Last question: " + (missed.c.asked ?? "") }
                    LText { visible: missed.said.length === 0; color: Theme.textSecondary; text: "Nobody has said anything" }
                    Repeater { model: missed.said; LText { required property string modelData; width: missed.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: modelData } }
                }
            }
            // The last call's notes on their way
            Column {
                visible: MeetingNotes.busy; width: parent.width; spacing: Theme.space.s2; leftPadding: Theme.space.s3
                LText { color: Theme.textSecondary; text: MeetingNotes.workText + "…" }
                Rectangle {
                    width: parent.width - Theme.space.s3 * 2; height: 4; radius: 2; color: Theme.withAlpha(Theme.text, .08)
                    Rectangle { height: parent.height; radius: 2; color: Theme.accent; width: parent.width * MeetingNotes.progress; Behavior on width { NumberAnimation { duration: Theme.motion.normal } } }
                }
            }
        }
        Column {
            width: parent.width; visible: MeetingNotes.past.length > 0
            Heading { text: "Past meetings" }
            Repeater {
                model: MeetingNotes.past
                HoverTarget {
                    id: past
                    required property var modelData
                    width: content.width; height: 52; radius: Theme.radius.sm
                    activeFocusOnTab: true; highlighted: activeFocus
                    Accessible.name: modelData.title
                    Keys.onReturnPressed: clicked(null)
                    onClicked: Notes.launch(modelData.file)
                    Column {
                        anchors { left: parent.left; leftMargin: Theme.space.s3; right: acts.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                        LText { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: past.modelData.title }
                        LText { width: parent.width; elide: Text.ElideRight; role: "caption"; color: Theme.textSecondary; textFormat: Text.PlainText; text: past.modelData.line }
                    }
                    Row {
                        id: acts
                        anchors { right: parent.right; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                        ToolButton { visible: past.modelData.open > 0; flat: true; glyph: "add_task"; Accessible.name: "Add your to-dos to the planner"; onClicked: MeetingNotes.addTodos(past.modelData.file) }
                        ToolButton { flat: true; glyph: "content_copy"; Accessible.name: "Copy the notes"; onClicked: MeetingNotes.copy(past.modelData.file) }
                    }
                }
            }
        }
        Column {
            width: parent.width
            Heading { text: "Microphone" }
            Repeater { model: Audio.sources; Device { required property var modelData; name: Audio.label(modelData); on: modelData === Audio.source; onClicked: Audio.setSource(modelData) } }
            LText { visible: Audio.sources.length === 0; leftPadding: Theme.space.s3; color: Theme.textMuted; text: "No microphone found" }
            Row {
                leftPadding: Theme.space.s3; topPadding: Theme.space.s2; spacing: Theme.space.s3
                ToolButton { label: Audio.micTesting ? "Stop" : "Test microphone"; enabled: Audio.source !== null; onClicked: Audio.micTesting ? Audio.micTesting = false : Audio.testMic() }
                Rectangle {
                    visible: Audio.micTesting && !Audio.micMuted; anchors.verticalCenter: parent.verticalCenter
                    width: 220; height: Theme.space.s2; radius: height / 2; color: Theme.withAlpha(Theme.text, .08)
                    Rectangle { width: parent.width * Audio.micLevel; height: parent.height; radius: parent.radius; color: Theme.accent }
                }
                LText { visible: Audio.micTesting && Audio.micMuted; anchors.verticalCenter: parent.verticalCenter; color: Theme.textSecondary; text: "It's muted" }
            }
        }
        Column {
            width: parent.width
            Heading { text: "Speakers" }
            Repeater { model: Audio.sinks; Device { required property var modelData; name: Audio.label(modelData); on: modelData === Audio.sink; onClicked: Audio.setSink(modelData) } }
        }
        Column {
            width: parent.width
            Heading { text: "During a call" }
            Toggle { icon: "closed_caption"; name: "Live captions"; on: Captions.on; onFlipped: Captions.toggle() }
            Toggle { icon: "notifications_off"; name: "Do not disturb"; on: Notifications.dnd; onFlipped: Notifications.setDnd(!Notifications.dnd) }
            Toggle { icon: "coffee"; name: "Keep awake"; on: Caffeine.on; onFlipped: Caffeine.toggle() }
        }
    }
}

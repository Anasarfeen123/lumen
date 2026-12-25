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
    SystemClock { id: clock; precision: SystemClock.Minutes }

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
                ToolButton { glyph: "edit_note"; label: "Meeting notes"; onClicked: DesktopTools.meetingNotes() }
                ToolButton { glyph: "photo_camera_front"; label: "Camera preview"; onClicked: DesktopTools.cameraPreview() }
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
            Toggle { icon: "notifications_off"; name: "Do not disturb"; on: Notifications.dnd; onFlipped: Notifications.setDnd(!Notifications.dnd) }
            Toggle { icon: "coffee"; name: "Keep awake"; on: Caffeine.on; onFlipped: Caffeine.toggle() }
        }
    }
}

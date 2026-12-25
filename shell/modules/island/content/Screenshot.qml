// screenshot — a card: the picture and what you might do next. A finished recording
// uses it too. The island stays open while the pointer is on it.
//   picture: Mark up · Copy text · WhatsApp · Folder
//   recording: Play · Copy · Trim (the Captures page) · WhatsApp · Folder
import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    required property var info
    readonly property bool fits: true
    readonly property bool video: info.video ?? false
    implicitWidth: 96 + row.spacing + acts.implicitWidth
    implicitHeight: row.implicitHeight

    function run(args) { Island.dismiss(); Quickshell.execDetached(args); }

    Row {
        id: row
        width: parent.width
        spacing: Theme.space.s3
        ClippingRectangle {
            width: 96; height: 62
            radius: Theme.radius.sm
            color: Theme.surfaceElevated
            border.width: 1; border.color: Theme.border
            Image {
                anchors.fill: parent
                source: root.video ? "file://" + root.info.thumb : root.info.path ? "file://" + root.info.path : ""
                sourceSize: Qt.size(224, 140)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            LIcon { visible: root.video; anchors.centerIn: parent; icon: "play_circle"; fill: 1; size: 26; color: Theme.onMedia }
        }
        Column {
            width: parent.width - 96 - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.s2
            LText { role: "heading"; textFormat: Text.PlainText; text: root.video ? "Recording, " + Capture.length(root.info.seconds) : "Screenshot copied" }
            Row {
                id: acts
                spacing: Theme.space.s2
                CardButton { visible: !root.video; primary: true; icon: "draw"; label: "Mark up"; onClicked: { Island.dismiss(); Markup.open(root.info.path); } }
                CardButton { visible: !root.video; icon: "document_scanner"; label: "Copy text"
                             onClicked: root.run([Theme.lumenRoot + "/scripts/screen-text.sh", "--image", root.info.path]) }
                CardButton { visible: root.video; primary: true; icon: "play_arrow"; label: "Play"; onClicked: root.run(["xdg-open", root.info.path]) }
                CardButton { visible: root.video; icon: "content_copy"; label: "Copy"; onClicked: { Island.dismiss(); DesktopTools.clipAction("copy-file", root.info.path); } }
                CardButton { visible: root.video; icon: "content_cut"; label: "Trim"; onClicked: { Island.dismiss(); DesktopTools.inspectScreenshot(root.info.path); } }
                CardButton { visible: WhatsApp.enabled && WhatsApp.available; icon: "forum"; onClicked: { Island.dismiss(); Inbox.share("", [root.info.path]); } }
                CardButton { icon: "folder_open"; onClicked: root.run(["xdg-open", root.info.path.replace(/\/[^/]+$/, "")]) }
            }
        }
    }
}

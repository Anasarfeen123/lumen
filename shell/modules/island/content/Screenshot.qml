// screenshot — a card: the picture, "Copied to clipboard", and what you
// might do next. The island stays open while the pointer is on it.
//   Edit (the workbench, which also has the shelf) · Copy text (OCR) · WhatsApp · Folder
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
                source: root.info.path ? "file://" + root.info.path : ""
                sourceSize: Qt.size(224, 140)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
        Column {
            width: parent.width - 96 - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.s2
            LText { role: "heading"; text: "Screenshot copied" }
            Row {
                id: acts
                spacing: Theme.space.s2
                CardButton { primary: true; icon: "edit"; label: "Edit"; onClicked: { Island.dismiss(); DesktopTools.inspectScreenshot(root.info.path); } }
                CardButton { icon: "document_scanner"; label: "Copy text"
                             onClicked: { Island.dismiss(); DesktopTools.inspectScreenshot(root.info.path); DesktopTools.imageAction("ocr"); } }
                CardButton { visible: WhatsApp.enabled && WhatsApp.available; icon: "forum"; onClicked: { Island.dismiss(); Inbox.share("", [root.info.path]); } }
                CardButton { icon: "folder_open"; onClicked: root.run(["xdg-open", root.info.path.replace(/\/[^/]+$/, "")]) }
            }
        }
    }
}

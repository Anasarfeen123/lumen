// message — a chat speaking up (Lumen Inbox): the sender's picture, the chat,
// the preview (or just "New message" if previews are off), and what you can do.
//   message   Reply · Open · Mute   (right-click, or just leave it, dismisses)
//   call      Open WhatsApp to answer · Dismiss   (calls are answered in WhatsApp itself)
//   missed    Call back (opens the chat) · Mute
//   info: { key, provider, title, isGroup, avatar, text, unread, kind, video, others }
import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    required property var info
    readonly property bool isCall: info.kind === "call"
    readonly property bool isMissed: info.kind === "missed"
    readonly property bool fits: true
    implicitWidth: pic.width + Theme.space.s3 + Math.max(mTitle.implicitWidth + from.implicitWidth + Theme.space.s4 + 2, mText.implicitWidth + 2, acts.implicitWidth)
    implicitHeight: Math.max(40, col.implicitHeight) + Theme.space.s3 + 28

    Measure { id: mTitle; role: "heading"; of: title.text }
    Measure { id: mText; role: "body"; of: preview.text }

    // Picture: the sender's photo, else their initial
    Item {
        id: pic
        width: 40; height: 40
        Rectangle {
            anchors.fill: parent; radius: width / 2
            color: Theme.withAlpha(Theme.accent, root.isCall ? 0.3 : 0.16)
            visible: img.status !== Image.Ready
            LText { anchors.centerIn: parent; visible: !root.isCall && !root.isMissed; role: "heading"; color: Theme.accent
                    text: (Array.from((root.info.title ?? "?").replace(/^[~+\s\d()-]+/, "") || "?")[0] ?? "?").toUpperCase() }
            LIcon { anchors.centerIn: parent; visible: root.isCall || root.isMissed; fill: 1; color: root.isMissed ? Theme.warning : Theme.accent
                    icon: root.isMissed ? "phone_missed" : (root.info.video ? "videocam" : "call") }
        }
        ClippingRectangle {
            anchors.fill: parent; radius: width / 2
            color: "transparent"
            visible: img.status === Image.Ready
            Image { id: img; anchors.fill: parent; source: root.info.avatar || ""; sourceSize: Qt.size(88, 88); fillMode: Image.PreserveAspectCrop; asynchronous: true }
        }
        // A ringing call breathes
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 8; height: width; radius: width / 2
            color: "transparent"; border.width: 2; border.color: Theme.accent
            visible: root.isCall && !Theme.reducedMotion
            SequentialAnimation on opacity { running: root.isCall; loops: Animation.Infinite
                NumberAnimation { from: 0.8; to: 0; duration: 1100; easing.type: Easing.OutQuad } }
            SequentialAnimation on scale { running: root.isCall; loops: Animation.Infinite
                NumberAnimation { from: 0.9; to: 1.25; duration: 1100; easing.type: Easing.OutQuad } }
        }
    }

    Column {
        id: col
        anchors { left: pic.right; leftMargin: Theme.space.s3; right: parent.right; top: parent.top }
        spacing: 2
        Item {
            width: parent.width; height: title.implicitHeight
            LText { id: title; width: Math.min(implicitWidth, parent.width - from.width - Theme.space.s3); role: "heading"
                    text: root.isCall ? (root.info.title + " is calling") : (root.info.title ?? ""); elide: Text.ElideRight; textFormat: Text.PlainText }
            LText {
                id: from
                anchors { right: parent.right; baseline: title.baseline }
                role: "caption"; color: Theme.textMuted
                text: (root.info.isGroup ? "Group" : "WhatsApp")
                      + ((root.info.unread ?? 0) > 1 ? " · " + root.info.unread + " new" : "")
                      + ((root.info.others ?? 0) > 0 ? " · +" + root.info.others + " chat" + (root.info.others > 1 ? "s" : "") : "")
            }
        }
        LText {
            id: preview
            width: parent.width; role: "body"; color: Theme.textSecondary; textFormat: Text.PlainText
            elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap
            text: root.isCall ? (root.info.video ? "Video call" : "Voice call") + " · answer it in WhatsApp" : (root.info.text ?? "")
        }
    }

    Row {
        id: acts
        anchors { left: col.left; bottom: parent.bottom }
        spacing: Theme.space.s2
        CardButton { visible: !root.isCall && !root.isMissed; primary: true; icon: "reply"; label: "Reply"
              onClicked: { Island.dismiss(); Inbox.showPanel(root.info.key); } }
        CardButton { visible: root.isCall; primary: true; icon: "call"; label: "Open WhatsApp to answer"
              onClicked: { Island.dismiss(); Inbox.focusApp(root.info.provider); } }
        CardButton { visible: root.isMissed; primary: true; icon: "call"; label: "Call back"
              onClicked: { Island.dismiss(); Inbox.open(root.info.key); } }
        CardButton { visible: !root.isCall && !root.isMissed; icon: "open_in_new"; label: "Open"
              onClicked: { Island.dismiss(); Inbox.open(root.info.key); } }
        CardButton { visible: root.isCall; icon: ""; label: "Dismiss"
              onClicked: { Inbox.dismiss(root.info.key); if (root.isCall) Inbox.call = null; Island.dismiss(); } }
        CardButton { visible: !root.isCall; icon: "notifications_off"; label: "Mute"
              onClicked: { Inbox.mute(root.info.key, true); Inbox.dismiss(root.info.key); Island.dismiss(); } }
    }
}

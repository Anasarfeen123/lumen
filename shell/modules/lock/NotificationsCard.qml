// What's waiting: how many, and from which apps. Counts and app names only,
// never a sender or a word of a message: anyone at the desk can see this.
import QtQuick
import qs.theme
import qs.components
import qs.services

LockRow {
    id: root
    readonly property int unread: Persist.data.lockMessages && WhatsApp.enabled ? Inbox.unreadTotal : 0
    readonly property int waiting: Persist.data.lockNotifications ? Notifications.count : 0
    readonly property bool wanted: waiting > 0 || unread > 0

    readonly property var apps: {
        Notifications.count;                       // re-evaluate on change
        const seen = [], out = [];
        for (let i = 0; i < Notifications.model.count; i++) {
            const e = Notifications.model.get(i);
            // Messaging entries are "WhatsApp · <chat>": the app only, never the chat
            const name = (e.appName ?? "").split(" · ")[0];
            if (name && !seen.includes(name)) { seen.push(name); out.push({ name, icon: e.chatKey ? "" : (e.icon ?? "") }); }
        }
        return out;
    }

    icon: waiting > 0 ? "notifications" : "forum"
    heading: waiting > 0 ? waiting + (waiting === 1 ? " notification" : " notifications")
                         : unread + (unread === 1 ? " unread message" : " unread messages")
    body: waiting === 0 ? "" : apps.slice(0, 3).map(a => a.name).join(", ") + (apps.length > 3 ? " and " + (apps.length - 3) + " more" : "")

    Repeater {
        model: root.waiting > 0 ? root.apps.filter(a => a.icon !== "").slice(0, 3) : []
        delegate: Image {
            required property var modelData
            width: visible ? 20 : 0; height: 20
            sourceSize: Qt.size(40, 40)
            source: modelData.icon
            visible: status === Image.Ready
        }
    }
}

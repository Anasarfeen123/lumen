// Your phone (services/Link.qml): what you do with it most. Setting it up is in Settings → Phone.
import QtQuick
import qs.theme
import qs.components
import qs.services

DetailPage {
    id: page
    title: Link.phone?.name ?? "Phone"
    status: !Link.connected ? "Not here now" : Link.phone.battery >= 0 ? Link.phone.battery + "%" : ""
    Component.onCompleted: { Link.lookingAtMedia = true; Link.refreshClip(); }
    Component.onDestruction: Link.lookingAtMedia = false

    readonly property bool plays: Link.connected && !!Link.media?.title
    model: !Link.connected ? [] : [
        { id: "files", icon: "upload_file", label: "Send files" },
        { id: "clipboard", icon: "content_paste_go", label: "Send the clipboard" },
        { id: "shot", icon: "screenshot_region", label: "Send part of the screen" },
        { id: "browse", icon: "folder_open", label: "Look through its files" },
        { id: "ring", icon: "phone_in_talk", label: "Ring it" },
        { id: "sync", icon: "sync_alt", label: "Share the clipboard both ways" }
    ].concat(plays ? [{ id: "media" }] : [])
    emptyText: "Open KDE Connect on the phone"
    delegate: ListRow {
        required property var modelData
        readonly property bool song: modelData.id === "media"
        current: modelData.id === "sync" ? Link.clipSync === "on" : false
        section: song ? "Playing on it" : ""
        icon: song ? (Link.media?.playing ? "pause" : "play_arrow") : modelData.icon
        title: song ? Link.media?.title ?? "" : modelData.label
        subtitle: song ? Link.media?.artist ?? "" : ""
        trailing: current ? "check" : ""
        trailingAction: song ? "skip_next" : ""
        onTrailingClicked: Link.mediaDo("Next")
        onClicked: {
            if (song) { Link.mediaDo("PlayPause"); return; }
            if (modelData.id === "sync") { Link.setClipSync(Link.clipSync !== "on"); return; }
            Sidebar.hide();
            ({ files: () => Link.pickAndSend(), clipboard: () => Link.sendClipboard(), shot: () => Link.screenshotToPhone(), browse: () => Link.browse(), ring: () => Link.ring() })[modelData.id]();
        }
    }
    footerText: "Phone settings"
    onFooterActivated: { Sidebar.hide(); SettingsState.launch("phone"); }
}

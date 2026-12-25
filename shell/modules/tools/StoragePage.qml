import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    Row {
        id: pathRow; width: parent.width; spacing: Theme.space.s1
        IconButton { anchors.verticalCenter: parent.verticalCenter; icon: "arrow_upward"; Accessible.name: "Scan the folder above"; enabled: !DesktopTools.scanning && !!DesktopTools.storage.parent; opacity: enabled ? 1 : .4; onActivated: DesktopTools.scan(DesktopTools.storage.parent) }
        LField { width: parent.width - scanButton.width - 64 - Theme.space.s1 * 3; text: DesktopTools.storagePath; clearOnAccept: false; placeholder: "Folder to scan"; onAccepted: value => DesktopTools.scan(value); input.onTextEdited: DesktopTools.storagePath = text }
        IconButton { anchors.verticalCenter: parent.verticalCenter; icon: "open_in_new"; Accessible.name: "Open in the file manager"; onActivated: DesktopTools.openPath(DesktopTools.storage.path || DesktopTools.storagePath) }
        ToolButton { id: scanButton; label: DesktopTools.cancellingScan ? "Stopping…" : DesktopTools.scanning ? "Stop" : "Scan"; enabled: !DesktopTools.cancellingScan; primary: true; onClicked: DesktopTools.scanning ? DesktopTools.cancelScan() : DesktopTools.scan(DesktopTools.storagePath) }
    }
    Column {
        id: summary
        visible: DesktopTools.scanning || !!DesktopTools.storage.path
        anchors { top: pathRow.bottom; topMargin: Theme.space.s4; left: parent.left; right: parent.right } spacing: Theme.space.s2
        Item {
            width: parent.width; height: total.height
            LText { id: total; width: parent.width - free.width - Theme.space.s3; role: "bodyStrong"; elide: Text.ElideMiddle; textFormat: Text.PlainText
                    text: DesktopTools.scanning ? DesktopTools.scanLabel : DesktopTools.size(DesktopTools.storage.total) + " here" + (DesktopTools.storage.skipped ? " · " + DesktopTools.storage.skipped + " skipped" : "") }
            LText { id: free; anchors { right: parent.right; baseline: total.baseline } role: "caption"; color: Theme.textSecondary
                    text: DesktopTools.storage.capacity ? DesktopTools.size(DesktopTools.storage.free) + " free of " + DesktopTools.size(DesktopTools.storage.capacity) : "" }
        }
        Rectangle {
            visible: DesktopTools.storage.capacity > 0
            width: parent.width; height: Theme.space.s2; radius: height / 2; color: Theme.withAlpha(Theme.text, .08)
            Rectangle { height: parent.height; width: parent.width * ((DesktopTools.storage.used ?? 0) / Math.max(1, DesktopTools.storage.capacity ?? 1)); radius: parent.radius; color: Theme.textSecondary }
        }
    }
    ListView {
        id: rows
        anchors { top: summary.bottom; topMargin: Theme.space.s4; left: parent.left; right: parent.right; bottom: parent.bottom }
        boundsBehavior: Flickable.StopAtBounds
        clip: true; spacing: 0; model: DesktopTools.storage.entries ?? []
        delegate: ToolButton {
            id: row
            required property var modelData
            width: rows.width; height: 52; plain: true
            enabled: !DesktopTools.scanning
            Accessible.name: modelData.name + ", " + DesktopTools.size(modelData.size)
            contentItem: Column {
                spacing: Theme.space.s2
                Row {
                    width: parent.width; spacing: Theme.space.s2
                    LIcon { icon: row.modelData.directory ? "folder" : "description"; size: Theme.size.heading; color: Theme.textSecondary }
                    LText { width: parent.width - amount.implicitWidth - Theme.size.heading - Theme.space.s2 * 2; text: row.modelData.name; elide: Text.ElideMiddle; textFormat: Text.PlainText }
                    LText { id: amount; role: "bodyStrong"; text: DesktopTools.size(row.modelData.size); color: Theme.textSecondary }
                }
                Rectangle {
                    width: parent.width; height: Theme.space.s1; radius: height / 2; color: Theme.withAlpha(Theme.text, .06)
                    Rectangle { height: parent.height; width: parent.width * row.modelData.size / Math.max(1, DesktopTools.storage.total ?? 0); radius: parent.radius; color: Theme.textSecondary }
                }
            }
            onClicked: { if (modelData.directory && !modelData.link) DesktopTools.scan(modelData.path); else DesktopTools.openPath(modelData.path); }
        }
    }
    EmptyState { anchors.centerIn: rows; width: Math.min(360, rows.width); visible: !DesktopTools.scanning && !rows.count; icon: "hard_drive"; title: DesktopTools.scanFinished ? "Empty folder" : "Scan a folder to see what takes up space" }
}

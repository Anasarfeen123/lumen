import QtQuick
import qs.theme
import qs.components
import qs.services
import qs.modules.dropzone

Item {
    id: root
    Flow {
        id: pins; width: parent.width; spacing: Theme.space.s2
        Repeater {
            model: DesktopTools.defaultFolders.concat(DesktopTools.pinnedFolders).filter((f, i, all) => all.findIndex(x => x.path === f.path) === i)
            ToolButton {
                required property var modelData
                label: modelData.name
                primary: DesktopTools.folder.path === modelData.path
                onClicked: DesktopTools.browse(modelData.path)
            }
        }
    }
    Row {
        id: pathRow
        anchors { top: pins.bottom; topMargin: Theme.space.s3; left: parent.left; right: parent.right }
        spacing: Theme.space.s1
        IconButton { id: up; anchors.verticalCenter: parent.verticalCenter; icon: "arrow_upward"; Accessible.name: "Parent folder"; enabled: !DesktopTools.browsing; onActivated: DesktopTools.browse(DesktopTools.folder.parent) }
        LField { id: where; width: pathRow.width - 32 * 4 - filter.width - pathRow.spacing * 5; text: DesktopTools.folder.path; placeholder: "Folder path"; clearOnAccept: false; onAccepted: value => DesktopTools.browse(value) }
        LField { id: filter; width: 180; icon: "search"; placeholder: "Filter"; text: DesktopTools.folderFilter; input.onTextEdited: DesktopTools.folderFilter = text }
        IconButton { anchors.verticalCenter: parent.verticalCenter; icon: DesktopTools.showHidden ? "visibility" : "visibility_off"; tone: DesktopTools.showHidden ? Theme.accent : Theme.textSecondary; Accessible.name: "Show hidden files"; onActivated: DesktopTools.showHidden = !DesktopTools.showHidden }
        IconButton {
            readonly property bool pinned: DesktopTools.pinnedFolders.some(f => f.path === DesktopTools.folder.path)
            anchors.verticalCenter: parent.verticalCenter
            icon: pinned ? "keep_off" : "keep"; Accessible.name: pinned ? "Unpin this folder" : "Pin this folder"
            onActivated: pinned ? DesktopTools.unpinFolder(DesktopTools.folder.path) : DesktopTools.pinFolder()
        }
        IconButton { anchors.verticalCenter: parent.verticalCenter; icon: "open_in_new"; Accessible.name: "Open in the file manager"; onActivated: DesktopTools.openPath(DesktopTools.folder.path) }
    }
    // Files dropped anywhere on the page go on the shelf
    DropArea { anchors.fill: parent; onEntered: drag => { if (drag.hasUrls) drag.accept(Qt.CopyAction); }; onDropped: drop => { if (drop.hasUrls) { DropZone.run("shelve", DropZone.pathsOf(drop.urls)); drop.accept(Qt.CopyAction); } } }
    Item {
        anchors { top: pathRow.bottom; topMargin: Theme.space.s3; left: parent.left; right: parent.right; bottom: parent.bottom }
        ListView {
            id: files
            width: shelf.visible ? parent.width * .60 : parent.width; height: parent.height - (more.visible ? more.height : 0)
            clip: true; spacing: 0; boundsBehavior: Flickable.StopAtBounds
            model: DesktopTools.folderEntries
            delegate: Item {
                id: file
                required property var modelData
                width: files.width; height: 40
                ToolButton {
                    plain: true
                    width: parent.width; height: parent.height
                    Accessible.name: (file.modelData.directory ? "Open folder " : "Open ") + file.modelData.name
                    contentItem: Row {
                        spacing: Theme.space.s2
                        LIcon { anchors.verticalCenter: parent.verticalCenter; icon: file.modelData.directory ? "folder" : file.modelData.link ? "link" : "description"; size: Theme.size.heading; color: Theme.textSecondary }
                        LText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - Theme.size.heading - amount.width - 48 - Theme.space.s2 * 3; text: file.modelData.name; elide: Text.ElideMiddle; textFormat: Text.PlainText }
                        LText { id: amount; anchors.verticalCenter: parent.verticalCenter; width: 72; horizontalAlignment: Text.AlignRight; role: "caption"; color: Theme.textMuted; text: file.modelData.directory ? "" : DesktopTools.size(file.modelData.size) }
                    }
                    onClicked: file.modelData.directory ? DesktopTools.browse(file.modelData.path) : DesktopTools.openPath(file.modelData.path)
                }
                IconButton { anchors { right: parent.right; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter } icon: "add"; Accessible.name: "Add " + file.modelData.name + " to shelf"; onActivated: DropZone.run("shelve", [file.modelData.path]) }
            }
            EmptyState { anchors.centerIn: parent; width: parent.width - Theme.space.s4; visible: files.count === 0; title: DesktopTools.browsing ? "Opening folder…" : DesktopTools.folderFilter ? "No matching files" : "Empty folder" }
        }
        Rectangle {
            id: shelf
            visible: DropZone.shelf.length > 0
            anchors { left: files.right; leftMargin: Theme.space.s4; right: parent.right; top: parent.top; bottom: parent.bottom }
            color: Theme.withAlpha(Theme.bg, .35); radius: Theme.radius.md
            Column {
                id: shelfHeader
                x: Theme.space.s3; y: Theme.space.s3; width: parent.width - Theme.space.s3 * 2; spacing: Theme.space.s2
                Item {
                    width: parent.width; height: 32
                    LText { anchors.verticalCenter: parent.verticalCenter; role: "bodyStrong"; text: "Shelf" }
                    IconButton { anchors.right: parent.right; icon: "close"; Accessible.name: "Clear the shelf"; onActivated: DropZone.clearShelf() }
                }
                ShelfBundle { width: parent.width; visible: DropZone.shelf.length > 1 }
            }
            ListView {
                anchors { top: shelfHeader.bottom; topMargin: Theme.space.s3; left: parent.left; right: parent.right; bottom: here.top; margins: Theme.space.s3 }
                clip: true; spacing: Theme.space.s1; model: DropZone.shelf
                delegate: ShelfItem { required property string modelData; width: ListView.view.width; path: modelData }
            }
            Column {
                id: here
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.space.s3 }
                spacing: Theme.space.s1
                LText { role: "caption"; color: Theme.textMuted; text: "Put them in this folder" }
                Row {
                    spacing: Theme.space.s2
                    enabled: !DesktopTools.browsing
                    ToolButton { label: "Copy"; primary: true; onClicked: DesktopTools.queue("copy", DropZone.shelf, DesktopTools.folder.path) }
                    ToolButton { label: "Move"; onClicked: DesktopTools.queue("move", DropZone.shelf, DesktopTools.folder.path) }
                    ToolButton { label: "ZIP"; onClicked: DesktopTools.queue("compress", DropZone.shelf, DesktopTools.folder.path) }
                }
            }
        }
        LText { id: more; visible: !!DesktopTools.folder.truncated; anchors { left: parent.left; bottom: parent.bottom } height: 24; verticalAlignment: Text.AlignBottom
                role: "caption"; color: Theme.textMuted; text: "Showing the first 2,000 items" }
    }
}

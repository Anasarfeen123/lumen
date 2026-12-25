import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    Flow {
        id: header; width: parent.width; spacing: Theme.space.s2
        ToolButton { glyph: "colorize"; label: "Pick from screen"; primary: true; enabled: !DesktopTools.picking; onClicked: DesktopTools.pickColour() }
        LField { width: Math.min(260, root.width); placeholder: "#52D1E9"; icon: "add"; onAccepted: value => DesktopTools.addColour(value) }
    }
    ListView {
        id: list
        anchors { top: header.bottom; topMargin: Theme.space.s4; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true; spacing: Theme.space.s1; boundsBehavior: Flickable.StopAtBounds; model: DesktopTools.colours
        delegate: Item {
            id: colour
            required property var modelData
            width: list.width; height: 48
            HoverHandler { id: over }
            Rectangle { id: swatch; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: Theme.radius.sm; color: colour.modelData.hex; border.width: 1; border.color: Theme.border }
            LField { anchors { left: swatch.right; leftMargin: Theme.space.s3; right: formats.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                     text: colour.modelData.name; placeholder: "Name"; clearOnAccept: false
                     color: "transparent"; border.width: input.activeFocus || over.hovered ? 1 : 0
                     onAccepted: value => DesktopTools.renameColour(colour.modelData.hex, value) }
            Row {
                id: formats
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.space.s1
                ToolButton { plain: true; width: 84; label: colour.modelData.hex; Accessible.name: "Copy " + label; onClicked: DesktopTools.copyText(label) }
                ToolButton { plain: true; width: 146; label: DesktopTools.rgb(colour.modelData.hex); Accessible.name: "Copy " + label; onClicked: DesktopTools.copyText(label) }
                ToolButton { plain: true; width: 146; label: DesktopTools.hsl(colour.modelData.hex); Accessible.name: "Copy " + label; onClicked: DesktopTools.copyText(label) }
                IconButton { anchors.verticalCenter: parent.verticalCenter; opacity: over.hovered || activeFocus ? 1 : 0; icon: "close"; Accessible.name: "Remove " + colour.modelData.hex; onActivated: DesktopTools.removeColour(colour.modelData.hex) }
            }
        }
    }
    EmptyState { anchors.centerIn: list; width: Math.min(360, list.width); visible: !list.count; icon: "palette"; title: "No colours saved" }
}

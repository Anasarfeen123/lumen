// Shared desktop tools. Only the current page is constructed; scans and jobs
// live in services and survive closing this surface. Ctrl+1…8 switches pages.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool showing: DesktopTools.open && !Lock.locked && (Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? ""))
    visible: panel.retained
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-tools"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: win.showing ? panel : null }
    HyprlandFocusGrab { active: win.showing; windows: [win]; onCleared: DesktopTools.hide() }

    MotionSurface {
        id: panel
        shown: win.showing
        level: "panel"
        radius: Theme.radius.lg
        width: Math.min(1000, win.width - Theme.space.s4 * 2)
        height: Math.min(720, win.height - y - Theme.space.s4)
        x: (win.width - width) / 2
        y: Theme.edgeGap + Theme.barHeight + Theme.space.s3
        motionOrigin: DesktopTools.origin === "left" ? Item.TopLeft : DesktopTools.origin === "right" ? Item.TopRight : Item.Top
        focus: win.showing
        Keys.onEscapePressed: DesktopTools.hide()
        Keys.onPressed: event => {
            if ((event.modifiers & Qt.ControlModifier) && event.key >= Qt.Key_1 && event.key < Qt.Key_1 + DesktopTools.pages.length) {
                DesktopTools.show(DesktopTools.pages[event.key - Qt.Key_1].id, DesktopTools.origin);
                event.accepted = true;
            }
        }
        Connections { target: win; function onShowingChanged() { if (win.showing) panel.forceActiveFocus(); } }

        Item {
            id: rail
            width: win.width < 720 ? 60 : 196
            height: parent.height
            Rectangle { anchors { top: parent.top; bottom: parent.bottom; right: parent.right } width: 1; color: Theme.border }
            Glide { id: pill }
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.space.s3; topMargin: Theme.space.s5 }
                spacing: 2
                LText { visible: rail.width > 60; role: "heading"; text: "Tools"; leftPadding: Theme.space.s3; bottomPadding: Theme.space.s4 }
                Repeater {
                    model: DesktopTools.pages
                    NavRow {
                        required property var modelData
                        width: parent.width
                        glide: pill
                        icon: modelData.icon
                        label: rail.width > 60 ? modelData.name + (modelData.id === "operations" && FileOperations.remaining ? " · " + FileOperations.remaining : "") : ""
                        Accessible.name: modelData.name
                        on: DesktopTools.currentPage.id === modelData.id
                        onActivated: DesktopTools.show(modelData.id, DesktopTools.origin)
                    }
                }
            }
        }
        LText { id: heading; anchors { left: rail.right; right: closeButton.left; top: parent.top; leftMargin: Theme.space.s5; topMargin: Theme.space.s5 }
                role: "title"; text: DesktopTools.currentPage.name; elide: Text.ElideRight }
        IconButton { id: closeButton; anchors { right: parent.right; rightMargin: Theme.space.s4; verticalCenter: heading.verticalCenter } icon: "close"; Accessible.name: "Close tools"; onActivated: DesktopTools.hide() }
        PageTransition {
            id: turn
            readonly property int at: DesktopTools.pages.findIndex(p => p.id === DesktopTools.page)
            property int was: 0
            key: DesktopTools.page
            active: win.showing
            onAtChanged: { direction = at < was ? -1 : 1; was = at; }
        }
        Loader {
            id: pageLoader
            opacity: turn.reveal
            transform: Translate { y: turn.offset }
            anchors { left: heading.left; right: parent.right; rightMargin: Theme.space.s5; top: heading.bottom; topMargin: Theme.space.s4; bottom: feedback.top; bottomMargin: Theme.space.s3 }
            active: win.visible
            source: ({ screenshots: "ScreenshotPage.qml", folders: "FoldersPage.qml", operations: "OperationsPage.qml", storage: "StoragePage.qml", dev: "DevPage.qml", colours: "ColoursPage.qml", meeting: "MeetingPage.qml", usage: "UsagePage.qml" })[turn.presentedKey] ?? "ScreenshotPage.qml"
        }
        LText {
            id: feedback
            anchors { left: heading.left; right: pageLoader.right; bottom: parent.bottom; bottomMargin: text ? Theme.space.s4 : Theme.space.s2 }
            height: text ? implicitHeight : 0
            role: "caption"; color: Theme.textSecondary
            text: DesktopTools.message
            wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; textFormat: Text.PlainText
        }
    }
}

// Right-hand glass panel with two tabs:
//   Controls       (click the status pill, Super+A)   — control centre
//   Notifications  (Super+N, or the unread dot)       — grouped by app
// Ctrl+Tab switches tabs · Esc or clicking elsewhere closes.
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
    readonly property bool isFocused: Quickshell.screens.length <= 1
                                      || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? "")
    readonly property bool showing: Sidebar.open && isFocused
    readonly property int panelWidth: Math.min(Theme.panels.controlsWidth, (screen?.width ?? Theme.panels.controlsWidth) - Theme.edgeGap * 2)

    // Always mapped, so an open doesn't rebuild the window's surface first
    // (suspected cause of an occasional 100–150 ms hitch at the start of the
    // slide; 2026-12-19 measurements improved, but didn't settle it). Closed,
    // it is transparent (opacity 0 skips drawing), click-through (empty mask)
    // and takes no keys.
    visible: true
    anchors { top: true; bottom: true; right: true }
    margins.top: Theme.edgeGap + Theme.barHeight
    implicitWidth: panelWidth + Theme.edgeGap + Theme.space.s8
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-sidebar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: Region { item: win.showing ? panel : null }


    HyprlandFocusGrab {
        active: win.showing
        windows: [win]
        onCleared: Sidebar.hide()
    }

    MotionSurface {
        id: panel
        shown: win.showing
        motionStyle: "sidebar"
        offsetX: Theme.space.s5
        motionOrigin: Item.TopRight
        level: "panel"
        radius: Theme.radius.lg
        width: win.panelWidth
        anchors { top: parent.top; right: parent.right; topMargin: Theme.edgeGap; rightMargin: Theme.edgeGap }

        // Only as tall as what's in it, up to the screen
        readonly property real fullHeight: win.height - Theme.edgeGap * 2
        readonly property real controlsHeight: tabs.height + Theme.space.s4 * 2 + controlsPage.contentHeight
        readonly property real notifHeight: tabs.height + Theme.space.s4 * 3 + notifPage.wantedHeight
        height: Math.min(fullHeight, Sidebar.tab === "controls" ? controlsHeight : notifHeight)
        Behavior on height {
            enabled: panel.progress === 1 && !Theme.reducedMotion     // not while it slides in or out
            NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        }

        focus: win.showing
        Keys.onEscapePressed: Sidebar.hide()

        // Keyboard focus follows the visible tab (so arrows reach the toggles)
        function focusPage() { if (!win.showing) return; (Sidebar.tab === "controls" ? controls : notifPage).forceActiveFocus(); }
        onSettled: opened => { if (!opened) controls.detail = ""; }
        Connections { target: win; function onShowingChanged() { Qt.callLater(panel.focusPage); } }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Tab && (event.modifiers & Qt.ControlModifier)) {
                Sidebar.tab = Sidebar.tab === "controls" ? "notifications" : "controls";
                event.accepted = true;
            }
        }

        SidebarTabs {
            id: tabs
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.space.s4 }
        }

        // Change content only at the transparent midpoint, keeping text crisp.
        Item {
            id: pages
            anchors { top: tabs.bottom; topMargin: Theme.space.s4; left: parent.left; right: parent.right; bottom: parent.bottom }
            clip: true
            PageTransition {
                id: tabsMotion
                key: Sidebar.tab
                active: panel.retained
                direction: key === "notifications" ? 1 : -1
                onSwapped: Qt.callLater(panel.focusPage)
            }

            Flickable {
                id: controlsPage
                x: tabsMotion.offset
                width: pages.width; height: pages.height
                opacity: tabsMotion.reveal
                visible: tabsMotion.presentedKey === "controls"
                enabled: Sidebar.tab === "controls"
                contentHeight: controls.implicitHeight + Theme.space.s4
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                ControlCenter {
                    id: controls
                    motionActive: panel.retained
                    unfold: panel.unfold
                    focus: Sidebar.tab === "controls"
                    x: Theme.space.s5; y: 0
                    width: parent.width - Theme.space.s5 * 2
                }
            }

            NotificationCenter {
                id: notifPage
                x: tabsMotion.offset + Theme.space.s4
                y: 0
                width: pages.width - Theme.space.s4 * 2
                height: pages.height - Theme.space.s4
                opacity: tabsMotion.reveal
                visible: tabsMotion.presentedKey === "notifications"
                enabled: Sidebar.tab === "notifications"
            }
        }
    }
}

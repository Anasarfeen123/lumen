// Every Lumen popup (bar app menu, tray drawer, …) opens and closes the same
// way: a frosted panel that settles 4 px and grows from 98.5 % while fading in,
// and reverses on close. The popup window is larger than the panel by
// `margin` on every side, so the soft shadow isn't clipped; only the panel
// takes input. xdg-popup grab: it gets pointer + keyboard, and a click
// outside closes it. Esc closes too.
//
//   anchor.rect.x/y: pass the PANEL's position minus `margin`.
import QtQuick
import Quickshell
import qs.theme
import qs.services

PopupWindow {
    id: pop
    property real contentWidth: 300
    property real contentHeight: 200
    property int margin: 28
    property bool shown: false
    property int motionOrigin: Item.Top
    property Item initialFocus: null
    property Item returnFocus: null
    property bool restoreOnClose: false
    default property alias content: inner.data

    implicitWidth: contentWidth + margin * 2
    implicitHeight: contentHeight + margin * 2
    color: "transparent"
    visible: false
    grabFocus: true
    mask: Region { item: pop.shown ? panel : null }

    function open() {
        SurfaceState.claim(pop);
        restoreOnClose = false;
        visible = true; shown = true;
        Qt.callLater(() => { if (pop.visible && pop.shown) (pop.initialFocus || inner).forceActiveFocus(Qt.PopupFocusReason); });
    }
    function close(restoreFocus = false) {
        if (!visible || !shown) return;
        restoreOnClose = restoreFocus;
        shown = false;
        SurfaceState.release(pop);
    }
    // Native xdg dismissal ends the grab immediately. Explicit close waits
    // for the actual final animation frame, including reduced-motion fades.
    Connections {
        target: SurfaceState
        function onActiveChanged() { if (pop.shown && SurfaceState.active !== pop) pop.close(); }
    }
    Component.onDestruction: SurfaceState.release(pop)
    Connections {
        target: pop
        function onVisibleChanged() {
            if (pop.visible) return;
            pop.shown = false; panel.resetClosed();
            SurfaceState.release(pop);
            const restore = pop.restoreOnClose;
            pop.restoreOnClose = false;
            if (restore) Qt.callLater(() => {
                if (!pop.visible && !pop.shown && !SurfaceState.active && pop.returnFocus && pop.returnFocus.visible && pop.returnFocus.enabled)
                    pop.returnFocus.forceActiveFocus(Qt.PopupFocusReason);
            });
        }
    }

    MotionSurface {
        id: panel
        shown: pop.shown
        onRetainedChanged: if (!retained && !pop.shown) pop.visible = false
        motionOrigin: pop.motionOrigin
        x: pop.margin; y: pop.margin
        width: pop.contentWidth
        height: pop.contentHeight
        level: "panel"
        radius: Theme.radius.md

        // Menus hold text: a denser backing than panels, still frosted
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.withAlpha(Theme.bg, 0.45) }
        FocusScope {
            id: inner
            anchors.fill: parent
            focus: pop.shown
            enabled: pop.shown
            Keys.onEscapePressed: pop.close(true)
        }
    }
}

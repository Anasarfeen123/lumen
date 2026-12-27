// Every Lumen popup (bar app menu, tray drawer, …) opens and closes the same
// way: a frosted panel that settles 4 px and grows from 98.5 % while fading in,
// and reverses on close. The popup window is larger than the panel by
// `margin` on every side, so the soft shadow isn't clipped; only the panel
// takes input. Hyprland's focus grab gives it the keyboard, and a click outside
// closes it; Esc closes too. (Not the xdg-popup grab: that is refused unless a
// click came first, so a popup opened with a shortcut never appeared.)
//
//   anchor.rect.x/y: pass the PANEL's position minus `margin`. From mapToItem, write it
//   as `{ openings; return … }`: mapToItem alone is worked out once, before the bar is
//   laid out, and the popup then opens at the far left.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.theme
import qs.services

PopupWindow {
    id: pop
    property real contentWidth: 300
    property real contentHeight: 200
    property int margin: 28
    property bool shown: false
    property int openings: 0            // goes up just before each opening
    property int motionOrigin: Item.Top
    property Item initialFocus: null
    property Item returnFocus: null
    property bool restoreOnClose: false
    default property alias content: inner.data

    implicitWidth: contentWidth + margin * 2
    implicitHeight: contentHeight + margin * 2
    color: "transparent"
    visible: false
    mask: Region { item: pop.shown ? panel : null }

    function open() {
        inner.at = null;
        SurfaceState.claim(pop);
        restoreOnClose = false;
        openings++;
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
    HyprlandFocusGrab {
        active: pop.visible && pop.shown
        windows: [pop]
        onCleared: pop.close()
    }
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
            // ↑/↓ (or Tab) walk the rows, Enter presses the one you're on
            property Item at: null
            function rows(item, out) {
                for (const c of [...item.children].sort((a, b) => a.y - b.y || a.x - b.x)) {
                    if (!c.visible || !c.enabled) continue;
                    if (c.menuTarget === true) out.push(c);
                    rows(c, out);
                }
                return out;
            }
            function step(by) {
                const l = rows(inner, []);
                if (!l.length) return;
                const k = l.indexOf(at);
                at = l[k < 0 ? (by > 0 ? 0 : l.length - 1) : (k + by + l.length) % l.length];
                at.forceActiveFocus(Qt.TabFocusReason);
            }
            function press() { if (at && at.activeFocus) at.click ? at.click() : at.clicked(null); }
            Keys.onDownPressed: step(1)
            Keys.onUpPressed: step(-1)
            Keys.onTabPressed: step(1)
            Keys.onBacktabPressed: step(-1)
            Keys.onReturnPressed: press()
            Keys.onSpacePressed: press()
        }
    }
}

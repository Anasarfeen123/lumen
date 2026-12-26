// The widgets on the wallpaper (services/Desktop.qml), below the windows. Only the
// widgets take clicks. While arranging it comes in front of everything: drag to move
// (it snaps to edges, centres and a grid), drag the corner or scroll to resize.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services

PanelWindow {
    id: win
    readonly property bool editing: Desktop.editing
    // seen: nothing but floating windows on this workspace. They leave while windows cover them.
    readonly property bool uncovered: editing || !(Hyprland.monitorFor(screen)?.activeWorkspace?.toplevels.values ?? []).some(t => !(t.lastIpcObject?.floating ?? false))
    visible: Desktop.on && (Desktop.layout.length > 0 || editing)
    anchors { top: true; left: true; right: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-desktop-widgets"
    WlrLayershell.layer: editing ? WlrLayer.Overlay : WlrLayer.Bottom
    WlrLayershell.keyboardFocus: editing && (Hyprland.focusedMonitor?.name ?? "") === (screen?.name ?? "") ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: editing ? null : hits
    Region { id: hits; regions: areas.instances }
    Variants { id: areas; model: win.shownItems; Region { required property var modelData; item: modelData } }
    property var shownItems: []
    function collect() { const a = []; for (let i = 0; i < all.count; i++) { const it = all.itemAt(i); if (it) a.push(it); } shownItems = a; }

    // the room widgets may use: clear of the bar and the edges
    readonly property real edge: 40
    readonly property real top: Theme.barHeight + 32
    readonly property real roomW: width - edge * 2
    readonly property real roomH: height - top - edge

    Item {
        anchors.fill: parent
        focus: win.editing
        Keys.onEscapePressed: Desktop.done()
        Keys.onReturnPressed: Desktop.done()

        Rectangle {
            anchors.fill: parent
            color: Theme.scrim
            opacity: win.editing ? 0.28 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
            MouseArea { anchors.fill: parent; enabled: win.editing; onClicked: Desktop.done() }
        }
        // centre lines, while something sits on them
        Rectangle { visible: win.editing && win.onMiddleX; x: win.edge + win.roomW / 2; width: 1; height: parent.height; color: Theme.withAlpha(Theme.onMedia, 0.5) }
        Rectangle { visible: win.editing && win.onMiddleY; y: win.top + win.roomH / 2; height: 1; width: parent.width; color: Theme.withAlpha(Theme.onMedia, 0.5) }

        Repeater {
            id: all
            model: Desktop.layout.map(w => w.kind)
            onItemAdded: Qt.callLater(win.collect)
            onItemRemoved: Qt.callLater(win.collect)
            delegate: Item {
                id: slot
                required property string modelData
                readonly property var spec: Desktop.layout.find(w => w.kind === modelData) ?? ({ x: 0, y: 0, size: 1, style: "" })
                property real trySize: 0            // while the corner is dragged
                readonly property real freeW: Math.max(1, win.roomW - width)
                readonly property real freeH: Math.max(1, win.roomH - height)
                property bool moving: hand.drag.active
                // the last spot under the pointer: on release the binding below already pulls it back
                property point held: Qt.point(-1, -1)
                onXChanged: if (moving) held = Qt.point(x, y)
                onYChanged: if (moving) held = Qt.point(x, y)
                width: inner.width; height: inner.height
                Binding { target: slot; property: "x"; value: Math.round(win.edge + slot.spec.x * slot.freeW); when: !hand.drag.active; restoreMode: Binding.RestoreNone }
                Binding { target: slot; property: "y"; value: Math.round(win.top + slot.spec.y * slot.freeH); when: !hand.drag.active; restoreMode: Binding.RestoreNone }
                Behavior on x { enabled: !hand.drag.active && !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                Behavior on y { enabled: !hand.drag.active && !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                z: moving ? 2 : 1
                scale: (moving && !Theme.reducedMotion ? 1.03 : 1) * (0.94 + 0.06 * rise)
                Behavior on scale { enabled: !coming.running && !leaving.running; NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
                readonly property bool wanted: win.editing || modelData !== "music" || (Media.present && !MusicApp.pipVisible)      // no empty card on the wallpaper
                opacity: wanted ? rise : 0
                visible: opacity > 0
                // they come up one after another as the desktop clears, and leave together
                required property int index
                property real rise: 0
                readonly property bool here: win.uncovered
                onHereChanged: enter()
                Component.onCompleted: if (Reload.again && here) rise = 1; else enter()
                function enter() { coming.stop(); leaving.stop(); if (Theme.reducedMotion) rise = here ? 1 : 0; else if (here) coming.start(); else leaving.start(); }
                SequentialAnimation {
                    id: coming
                    PauseAnimation { duration: 120 + slot.index * 55 }
                    NumberAnimation { target: slot; property: "rise"; to: 1; duration: 520; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveSpring }
                }
                NumberAnimation { id: leaving; target: slot; property: "rise"; to: 0; duration: Theme.motion.micro; easing.type: Easing.OutQuad }
                transform: Translate { y: (1 - slot.rise) * 40 }
                Behavior on opacity { enabled: !coming.running && !leaving.running; NumberAnimation { duration: Theme.motion.normal } }

                // where a drop would land: edges and centre first, then a 16 px grid
                function snapped(at, free) {
                    for (const s of [0, 0.5, 1]) if (Math.abs(at - s * free) < 14) return s;
                    return Math.max(0, Math.min(1, Math.round(at / 16) * 16 / free));
                }

                DesktopFace { id: inner; shaded: !win.editing; overLight: Desktop.shade((slot.x + slot.width / 2) / win.width, (slot.y + slot.height / 2) / win.height) > 0.6
                              kind: slot.modelData; look: slot.spec.style ?? ""; u: slot.trySize || slot.spec.size || 1; live: win.uncovered && win.visible && slot.rise > 0.2 }
                // a right click arranges
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; enabled: !win.editing; onClicked: Desktop.edit() }

                MouseArea {
                    id: hand
                    anchors.fill: parent
                    enabled: win.editing; visible: win.editing; hoverEnabled: true
                    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    drag { target: slot; threshold: 3; minimumX: win.edge; maximumX: win.edge + slot.freeW; minimumY: win.top; maximumY: win.top + slot.freeH }
                    onPositionChanged: if (drag.active) { win.onMiddleX = slot.snapped(slot.x - win.edge, slot.freeW) === 0.5; win.onMiddleY = slot.snapped(slot.y - win.top, slot.freeH) === 0.5; }
                    function drop() {
                        win.onMiddleX = false; win.onMiddleY = false;
                        if (slot.held.x < 0) return;            // a click, not a drag
                        Desktop.change(slot.modelData, { x: slot.snapped(slot.held.x - win.edge, slot.freeW), y: slot.snapped(slot.held.y - win.top, slot.freeH) });
                        slot.held = Qt.point(-1, -1);
                    }
                    onReleased: drop()
                    onCanceled: drop()
                    ScrollSteps { id: resize; onStep: dir => Desktop.change(slot.modelData, { size: win.sized((slot.spec.size ?? 1) + dir * 0.1) }) }
                    onWheel: w => resize.feed(w.angleDelta.y)
                    Rectangle { anchors.fill: parent; anchors.margins: -6; radius: Theme.radius.lg; color: "transparent"; border.width: 1.5
                                border.color: Theme.withAlpha(Theme.onMedia, hand.containsMouse || hand.drag.active ? 0.9 : 0.35) }
                }
                Row {
                    visible: win.editing && !hand.drag.active
                    anchors { right: parent.right; top: parent.top; margins: -14 }
                    spacing: 6
                    EditButton { visible: (Desktop.kind(slot.modelData)?.styles.length ?? 0) > 1; icon: "style"; label: "Change style"; onClicked: Desktop.nextStyle(slot.modelData) }
                    EditButton { icon: "close"; label: "Remove"; onClicked: Desktop.remove(slot.modelData) }
                }
                EditButton {
                    id: corner
                    visible: win.editing && !hand.drag.active
                    anchors { right: parent.right; bottom: parent.bottom; margins: -14 }
                    icon: "open_in_full"; label: "Resize"; cursorShape: Qt.SizeFDiagCursor; preventStealing: true
                    property point from
                    property real was
                    property real wide
                    onPressed: m => { from = mapToItem(null, m.x, m.y); was = slot.spec.size ?? 1; wide = slot.width; }
                    onPositionChanged: m => { if (pressed) slot.trySize = win.sized(was * (wide + mapToItem(null, m.x, m.y).x - from.x) / wide); }
                    onReleased: { if (slot.trySize) Desktop.change(slot.modelData, { size: slot.trySize }); slot.trySize = 0; }
                }
            }
        }

        // what can be added, and Done
        GlassSurface {
            z: 10
            visible: opacity > 0
            opacity: win.editing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
            level: "panel"; radius: height / 2; shadow: false      // the dimmed picture behind would turn it into a ring
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: win.editing ? Theme.barHeight + 32 : Theme.barHeight + 12 }
            Behavior on anchors.topMargin { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveSurface } }
            width: tray.width + 16; height: 52
            Row {
                id: tray
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: Desktop.missing
                    TrayButton { required property var modelData; icon: modelData.icon; text: modelData.label; onClicked: Desktop.add(modelData.id) }
                }
                TrayButton { icon: "check"; text: "Done"; primary: true; onClicked: Desktop.done() }
            }
        }
    }
    property bool onMiddleX: false
    property bool onMiddleY: false
    function sized(v) { return Math.max(0.6, Math.min(2, Math.round(v * 20) / 20)); }

    component EditButton: HoverTarget {
        id: eb
        property string icon
        property string label
        width: 28; height: 28
        Accessible.role: Accessible.Button; Accessible.name: label
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.surfaceElevated; border.width: 1; border.color: Theme.borderStrong }
        LIcon { anchors.centerIn: parent; icon: eb.icon; size: 16; color: Theme.text }
    }
    component TrayButton: HoverTarget {
        id: tb
        property string icon
        property string text
        property bool primary: false
        width: tbRow.implicitWidth + 28; height: 36
        Accessible.role: Accessible.Button; Accessible.name: text
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: tb.primary ? Theme.accent : Theme.withAlpha(Theme.text, 0.06) }
        Row { id: tbRow; anchors.centerIn: parent; spacing: 6
              LIcon { icon: tb.icon; size: 16; color: tb.primary ? Theme.accentInk : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
              LText { role: "bodyStrong"; text: tb.text; color: tb.primary ? Theme.accentInk : Theme.text; anchors.verticalCenter: parent.verticalCenter } }
    }
}

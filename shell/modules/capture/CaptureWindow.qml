// The capture overlay (services/Capture.qml), one per screen: the frozen screen, dimmed.
//   click a window · drag an area (Space moves it, Shift keeps it square) · Enter: the whole screen
//   Tab changes what you make · Esc or right-click leaves
// While a countdown runs only the number is left, and clicks go through.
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
    readonly property string still: Capture.shots[screen?.name ?? ""] ?? ""
    readonly property bool picking: Capture.picking && still !== ""
    readonly property bool focusedHere: (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? "")
    readonly property bool counting: Capture.phase === "counting" && here(Capture.area)
    function here(r) { const cx = r.x + r.width / 2, cy = r.y + r.height / 2; return cx >= screen.x && cx < screen.x + screen.width && cy >= screen.y && cy < screen.y + screen.height; }

    property real fade: picking ? 1 : 0
    // arrives at once (it is the screen); leaves softly
    Behavior on fade { enabled: !win.picking && !Theme.reducedMotion; NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }
    visible: picking || counting || fade > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-capture"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: picking && focusedHere ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: picking ? null : nothing
    Region { id: nothing }

    readonly property real scale: shot.sourceSize.width > 0 ? shot.sourceSize.width / width : 1

    // ── the choice ──
    property rect drag: Qt.rect(0, 0, 0, 0)
    property bool dragging: false
    property rect under: Qt.rect(0, 0, 0, 0)        // the window the pointer is on
    readonly property rect box: dragging ? drag : under
    readonly property bool has: box.width > 0
    onPickingChanged: { dragging = false; drag = Qt.rect(0, 0, 0, 0); under = Qt.rect(0, 0, 0, 0); if (picking) { dim.level = 0; dim.level = 1; Qt.callLater(() => keys.forceActiveFocus()); } }

    function windowAt(x, y) {
        const ws = monitor?.activeWorkspace?.id, special = monitor?.lastIpcObject?.specialWorkspace?.name ?? "";        // by name: Hyprland 0.57 gives it no number
        const hit = Hyprland.toplevels.values.map(t => t.lastIpcObject ?? {})
            .filter(o => o.at && o.size && (o.workspace?.id === ws || (special && o.workspace?.name === special)))
            .sort((a, b) => (b.workspace.name === special) - (a.workspace.name === special) || (b.floating === true) - (a.floating === true) || a.focusHistoryID - b.focusHistoryID)
            .find(o => x >= o.at[0] - screen.x && x < o.at[0] - screen.x + o.size[0] && y >= o.at[1] - screen.y && y < o.at[1] - screen.y + o.size[1]);
        if (!hit) return Qt.rect(0, 0, 0, 0);
        const l = Math.max(0, hit.at[0] - screen.x), t = Math.max(0, hit.at[1] - screen.y);
        return Qt.rect(l, t, Math.min(width, hit.at[0] - screen.x + hit.size[0]) - l, Math.min(height, hit.at[1] - screen.y + hit.size[1]) - t);
    }
    function everything() { Capture.choose(screen, Qt.rect(0, 0, width, height), scale, true); }
    function take() { if (has) Capture.choose(screen, box, scale, false); else everything(); }

    Item {
        anchors.fill: parent
        opacity: win.fade
        Image { id: shot; anchors.fill: parent; source: win.still ? "file://" + win.still : ""; cache: false; asynchronous: false; fillMode: Image.Stretch }

        // the dim, with a hole
        Item {
            id: dim
            anchors.fill: parent
            property real level: 0
            Behavior on level { NumberAnimation { duration: Theme.motion.normal } }
            opacity: level
            // the hole glides between windows, and follows a drag exactly
            component Glide: NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
            property real l: win.has ? win.box.x : 0
            property real t: win.has ? win.box.y : 0
            property real r: win.has ? win.box.x + win.box.width : win.width
            property real b: win.has ? win.box.y + win.box.height : win.height
            readonly property bool glides: !win.dragging && !Theme.reducedMotion
            Behavior on l { enabled: dim.glides; Glide {} }
            Behavior on t { enabled: dim.glides; Glide {} }
            Behavior on r { enabled: dim.glides; Glide {} }
            Behavior on b { enabled: dim.glides; Glide {} }
            readonly property color shade: Theme.withAlpha(Theme.scrim, 0.5)
            Rectangle { width: parent.width; height: dim.t; color: dim.shade }
            Rectangle { y: dim.b; width: parent.width; height: parent.height - y; color: dim.shade }
            Rectangle { y: dim.t; width: dim.l; height: dim.b - dim.t; color: dim.shade }
            Rectangle { x: dim.r; y: dim.t; width: parent.width - x; height: dim.b - dim.t; color: dim.shade }
            Rectangle {
                x: dim.l - 2; y: dim.t - 2; width: dim.r - dim.l + 4; height: dim.b - dim.t + 4
                color: "transparent"; border.width: 2; border.color: win.has ? Theme.accent : Theme.withAlpha(Theme.onMedia, 0.35)
            }
        }

        // how big it is, under the corner
        Rectangle {
            visible: win.has
            readonly property real below: win.box.y + win.box.height + 10
            x: Math.max(8, Math.min(win.width - width - 8, win.box.x + win.box.width - width))
            y: below + height < win.height - 8 ? below : win.box.y + win.box.height - height - 10
            width: size.implicitWidth + 20; height: 26; radius: height / 2
            color: Theme.withAlpha(Theme.scrim, 0.78)
            LText { id: size; anchors.centerIn: parent; role: "caption"; font.features: ({ "tnum": 1 }); color: Theme.onMedia
                    text: Math.round(win.box.width * win.scale) + " × " + Math.round(win.box.height * win.scale) }
        }

        // up close, for an exact corner
        Rectangle {
            id: loupe
            visible: win.dragging
            readonly property real cells: 17
            width: 132; height: 132; radius: width / 2
            x: pointer.mouseX + 26 + width > win.width ? pointer.mouseX - 26 - width : pointer.mouseX + 26
            y: pointer.mouseY - 26 - height < 0 ? pointer.mouseY + 26 : pointer.mouseY - 26 - height
            color: Theme.scrim
            ShaderEffectSource {
                id: closeUp
                anchors.fill: parent
                sourceItem: loupe.visible ? shot : null
                sourceRect: Qt.rect(pointer.mouseX - loupe.cells / 2, pointer.mouseY - loupe.cells / 2, loupe.cells, loupe.cells)
                smooth: false
                visible: false
            }
            ClipCircle { anchors.fill: parent; source: closeUp }
            Rectangle { anchors.centerIn: parent; width: parent.width - 24; height: 1; color: Theme.withAlpha(Theme.accent, 0.7) }
            Rectangle { anchors.centerIn: parent; height: parent.height - 24; width: 1; color: Theme.withAlpha(Theme.accent, 0.7) }
            Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: 2; border.color: Theme.withAlpha(Theme.onMedia, 0.8) }
        }

        MouseArea {
            id: pointer
            anchors.fill: parent
            enabled: win.picking
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            property point from
            property point last
            onPressed: m => {
                if (m.button === Qt.RightButton) { Capture.close(); return; }
                from = Qt.point(m.x, m.y); last = from;
            }
            onPositionChanged: m => {
                if (!(m.buttons & Qt.LeftButton)) { win.under = win.windowAt(m.x, m.y); return; }
                if (!win.dragging && Math.hypot(m.x - from.x, m.y - from.y) < 5) return;
                win.dragging = true;
                if (keys.space) from = Qt.point(from.x + m.x - last.x, from.y + m.y - last.y);
                last = Qt.point(m.x, m.y);
                let w = m.x - from.x, h = m.y - from.y;
                if (m.modifiers & Qt.ShiftModifier) { const s = Math.max(Math.abs(w), Math.abs(h)); w = w < 0 ? -s : s; h = h < 0 ? -s : s; }
                const l = Math.max(0, Math.min(from.x, from.x + w)), t = Math.max(0, Math.min(from.y, from.y + h));
                win.drag = Qt.rect(l, t, Math.min(win.width, Math.max(from.x, from.x + w)) - l, Math.min(win.height, Math.max(from.y, from.y + h)) - t);
            }
            onReleased: m => {
                if (m.button !== Qt.LeftButton) return;
                if (win.dragging && (win.drag.width < 4 || win.drag.height < 4)) { win.dragging = false; return; }
                if (!win.dragging) win.under = win.windowAt(m.x, m.y);
                win.take();
            }
        }

        // ── what to make ──
        GlassSurface {
            id: bar
            visible: win.focusedHere && opacity > 0
            opacity: win.dragging ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
            level: "panel"; radius: height / 2
            property real rise: win.picking ? 0 : 1
            Behavior on rise { enabled: win.picking && !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveSpring } }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 36 - rise * 28 }
            width: row.implicitWidth + 16; height: 52
            Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: win.under = Qt.rect(0, 0, 0, 0) }
            Row {
                id: row
                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 4
                Choice { icon: "photo_camera"; label: "Picture"; on: Capture.mode === "photo"; onClicked: Capture.mode = "photo" }
                Choice { icon: "draw"; label: "Mark up"; on: Capture.mode === "edit"; onClicked: Capture.mode = "edit" }
                Choice { icon: "videocam"; label: "Record"; on: Capture.mode === "video"; onClicked: Capture.mode = "video" }
                Choice { icon: "document_scanner"; label: "Copy text"; on: Capture.mode === "text"; onClicked: Capture.mode = "text" }
                Choice { icon: "swipe_down"; label: "Scrolling"; on: Capture.mode === "scroll"; onClicked: Capture.mode = "scroll" }
                Rectangle { width: 1; height: 24; color: Theme.border; anchors.verticalCenter: parent.verticalCenter }
                Choice {
                    visible: Capture.mode === "video"
                    readonly property var kinds: ({ off: ["volume_off", "No sound"], computer: ["volume_up", "Computer sound"], mic: ["mic", "Microphone"] })
                    icon: kinds[Capture.sound][0]; label: kinds[Capture.sound][1]; labelled: true
                    onClicked: { const l = Object.keys(kinds); Persist.data.recordSound = l[(l.indexOf(Capture.sound) + 1) % l.length]; }
                }
                Choice {
                    visible: ["photo", "video"].includes(Capture.mode)
                    icon: "timer"; labelled: true
                    label: (Capture.mode === "video" ? Math.max(3, Capture.delay) : Capture.delay) + " s"
                    onClicked: Persist.data.captureDelay = Capture.delay === 0 ? 3 : Capture.delay === 3 ? 10 : 0
                }
                Choice { icon: "fullscreen"; label: "Whole screen"; labelled: true; onClicked: win.everything() }
            }
        }
    }

    Item {
        id: keys
        focus: true
        property bool space: false
        Keys.onPressed: e => {
            const modes = ["photo", "edit", "video", "text", "scroll"], back = e.key === Qt.Key_Backtab;
            if (e.key === Qt.Key_Escape) Capture.close();
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.everything();
            else if (e.key === Qt.Key_Space) space = true;
            else if (e.key === Qt.Key_Tab || back) Capture.mode = modes[(modes.indexOf(Capture.mode) + (back ? 4 : 1)) % 5];
            else return;
            e.accepted = true;
        }
        Keys.onReleased: e => { if (e.key === Qt.Key_Space && !e.isAutoRepeat) space = false; }
    }

    // ── the countdown, in the middle of what's coming ──
    Item {
        visible: win.counting
        x: Capture.area.x - win.screen.x; y: Capture.area.y - win.screen.y
        width: Capture.area.width; height: Capture.area.height
        Rectangle { anchors.fill: parent; anchors.margins: -2; color: "transparent"; border.width: 2; border.color: Theme.accent }
        Rectangle {
            id: disc
            anchors.centerIn: parent
            width: Math.max(56, Math.min(120, parent.height * 0.6)); height: width; radius: width / 2
            color: Theme.withAlpha(Theme.scrim, 0.7)
            Text {
                anchors.centerIn: parent
                text: Capture.count
                color: Theme.onMedia; font.family: Theme.fontUi; font.pixelSize: disc.width * 0.5
                font.variableAxes: ({ "wght": 600, "ROND": 100 })
                onTextChanged: if (!Theme.reducedMotion) beat.restart()
                ParallelAnimation {
                    id: beat
                    NumberAnimation { target: disc; property: "scale"; from: 1.18; to: 1; duration: 420; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveSpring }
                    NumberAnimation { target: disc; property: "opacity"; from: 0.5; to: 1; duration: 180 }
                }
            }
        }
    }

    component Choice: HoverTarget {
        id: c
        property string icon
        property string label
        property bool on: false
        property bool labelled: on
        width: cRow.width + (labelled ? 24 : 12); height: 36
        Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        clip: true
        Accessible.role: Accessible.Button; Accessible.name: label
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.accent; opacity: c.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } } }
        Row {
            id: cRow
            anchors.centerIn: parent
            width: c.labelled ? implicitWidth : 24
            spacing: 6
            LIcon { width: 24; horizontalAlignment: Text.AlignHCenter; icon: c.icon; size: 20; color: c.on ? Theme.accentInk : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
            LText { visible: c.labelled; role: "bodyStrong"; text: c.label; color: c.on ? Theme.accentInk : Theme.text; anchors.verticalCenter: parent.verticalCenter }
        }
    }
}

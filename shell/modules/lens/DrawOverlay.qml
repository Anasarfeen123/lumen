// Ink: draw on the screen (Ctrl+Super+D), over everything — for presenting,
// explaining something on a call, or marking up before a screenshot.
//   P pen · H highlighter · I line · A arrow · R box · O circle · T text
//   E eraser (or right-drag with any tool) · F pointer (a trail that fades)
//   hold still at the end of a stroke: it becomes the line, circle or box you
//   meant · Shift: straight, square, round
//   1–5 colours · [ ] thinner/thicker · Ctrl+Z / Ctrl+Shift+Z · C clear
//   W board (dark, light, off) · L spotlight (scroll sizes it) · Z zoom
//   S screenshot with the ink · K keep the ink and go back to your apps · Esc done
// The ink is never saved unless you press S. Ctrl+Z on a fresh screen brings
// back what you drew last.
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services
import "ink.js" as Ink

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool showing: DrawState.open && (Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? ""))
    readonly property bool staying: DrawState.kept && strokes.length > 0
    property real fade: showing || staying ? 1 : 0
    Behavior on fade { NumberAnimation { duration: Theme.reducedMotion ? 0 : (win.showing ? 120 : 420) } }

    visible: showing || fade > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-draw"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: showing ? board : null }

    readonly property var colors: [Theme.accent, "#ff5c5c", "#ffd84d", "#5ce08a", board_ === "light" ? "#1c1f24" : "#ffffff"]
    readonly property int colorIndex: Math.max(0, Math.min(4, Persist.data.inkColour ?? 0))
    readonly property real width_: Persist.data.inkWidth ?? 5
    readonly property color ink: colors[colorIndex]
    property var strokes: []            // [{ id, kind: line | mark | text, paths, color, width, text, x, y }]
    property var past: []               // what strokes was before each change
    property var ahead: []              // …and after, once undone
    property int nextId: 1
    property var current: null          // the stroke under the pen
    property var from: null             // where it began
    property bool guessed: false        // held still: it's a shape now
    property bool wiping: false
    property var trail: []              // the pointer tool: [{ x, y, t }]
    property string tool: "pen"
    property string board_: ""          // "" | "dark" | "light"
    property real spotR: 140
    property point pointer: Qt.point(width / 2, height / 2)
    property bool zoomed: false
    property string hint: ""
    readonly property bool shapes: ["line", "arrow", "box", "oval"].includes(tool)
    readonly property bool draws: shapes || tool === "pen" || tool === "mark"
    function setZoom(on) { zoomed = on; Hypr.set("{ cursor = { zoom_factor = " + (on ? 2 : 1) + " } }"); }
    onShowingChanged: {
        if (showing) {
            if (!DrawState.kept) { if (strokes.length) change([]); board_ = ""; }
            DrawState.kept = false;
            tool = "pen"; trail = [];
            Qt.callLater(() => keys.forceActiveFocus());
        } else {
            words.leave(true); current = null;
            if (zoomed) setZoom(false);
        }
    }

    // ── changes, each with a way back ──
    function change(next) { past = past.concat([strokes]).slice(-60); ahead = []; strokes = next; }
    function add(stroke) { stroke.id = nextId++; change(strokes.concat([stroke])); }
    function undo() { if (!past.length) return; ahead = ahead.concat([strokes]); strokes = past[past.length - 1]; past = past.slice(0, -1); }
    function redo() { if (!ahead.length) return; past = past.concat([strokes]); strokes = ahead[ahead.length - 1]; ahead = ahead.slice(0, -1); }
    function wipe(x, y) {
        const left = strokes.filter(s => s.kind === "text" ? !(x > s.x - 8 && x < s.x + s.w + 8 && y > s.y - 6 && y < s.y + s.h + 6)
                                                           : !Ink.touches(s.paths, x, y, s.width / 2 + 9));
        if (left.length === strokes.length) return;
        if (wiping) strokes = left; else { change(left); wiping = true; }      // one drag, one undo
    }
    function begin(x, y) {
        from = { x, y }; guessed = false;
        const mark = tool === "mark";
        current = { kind: mark ? "mark" : "line", paths: [[[x, y]]], color: ink, width: mark ? width_ * 3 + 8 : width_ };
    }
    function move(x, y, straight) {
        const c = current;
        if (shapes) { current = Object.assign({}, c, { paths: Ink.shape(tool, from, { x, y }, c.width, straight) }); return; }
        if (guessed) return;
        if (straight) { current = Object.assign({}, c, { paths: Ink.shape("line", from, { x, y }, c.width, true) }); return; }
        const p = c.paths[0], l = p[p.length - 1];
        if (Math.hypot(x - l[0], y - l[1]) < 2) return;
        p.push([x, y]);
        current = Object.assign({}, c);
        settle.restart();
    }
    function end() {
        settle.stop();
        const c = current;
        current = null;
        if (!c) return;
        const p = c.paths[0];
        if (shapes && Math.hypot(p[p.length - 1][0] - p[0][0], p[p.length - 1][1] - p[0][1]) < 4 && tool !== "box" && tool !== "oval") return;
        if (!shapes && !guessed) c.paths = [Ink.smooth(p)];
        if (p.length === 1) c.paths = [[p[0], [p[0][0] + 0.1, p[0][1]]]];        // a dot
        add(c);
    }
    // The pen held still at the end of a stroke
    Timer {
        id: settle
        interval: 520
        onTriggered: {
            if (!win.current || win.tool !== "pen") return;
            const g = Ink.guess(win.current.paths[0]);
            if (!g) return;
            win.guessed = true;
            win.current = Object.assign({}, win.current, { paths: Ink.shape(g.tool, g.a, g.b, win.current.width, false) });
        }
    }
    function points(paths) { return paths.map(l => l.map(p => Qt.point(p[0], p[1]))); }

    component InkLine: Shape {
        property var stroke: null
        preferredRendererType: Shape.CurveRenderer
        // the highlighter is see-through as a whole, not where it crosses itself
        opacity: stroke?.kind === "mark" ? 0.42 : 1
        layer.enabled: stroke?.kind === "mark"
        ShapePath {
            strokeColor: stroke?.color ?? "transparent"
            strokeWidth: stroke?.width ?? 1
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathMultiline { paths: stroke ? win.points(stroke.paths) : [] }
        }
    }

    Item {
        id: board
        anchors.fill: parent
        opacity: win.fade
        // a whisper of a tint, so it's clear the screen is in drawing mode
        Rectangle { anchors.fill: parent; color: Theme.withAlpha(Theme.bg, 0.06); visible: win.showing && win.board_ === "" && win.tool !== "spotlight" }
        Rectangle { anchors.fill: parent; visible: win.board_ !== ""; color: win.board_ === "light" ? "#f7f7f5" : "#14171b" }
        // spotlight: a ring so thick it covers the screen, leaving a soft-edged hole round the pointer
        Item {
            anchors.fill: parent
            visible: win.tool === "spotlight"
            readonly property real b: Math.hypot(win.width, win.height)
            Rectangle {
                x: win.pointer.x - width / 2; y: win.pointer.y - height / 2
                width: 2 * (win.spotR + parent.b); height: width; radius: width / 2
                color: "transparent"
                border.width: parent.b; border.color: Theme.withAlpha("#000000", 0.62)
                Behavior on width { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            }
            Rectangle {
                x: win.pointer.x - width / 2; y: win.pointer.y - height / 2
                width: 2 * win.spotR + 2; height: width; radius: width / 2
                color: "transparent"; border.width: 2; border.color: Theme.withAlpha(win.colors[win.colorIndex], 0.7)
                Behavior on width { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            }
        }

        // The ink that's down: drawn once, and again only when it changes
        Item {
            anchors.fill: parent
            layer.enabled: win.strokes.length > 0
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#000000"; shadowBlur: 0.3; shadowOpacity: 0.35; shadowVerticalOffset: 1; shadowHorizontalOffset: 0 }
            Repeater {
                model: ScriptModel { values: win.strokes; objectProp: "id" }
                Item {
                    id: placed
                    required property var modelData
                    anchors.fill: parent
                    InkLine { anchors.fill: parent; visible: placed.modelData.kind !== "text"; stroke: visible ? placed.modelData : null }
                    Text {
                        visible: placed.modelData.kind === "text"
                        x: placed.modelData.x ?? 0; y: placed.modelData.y ?? 0
                        text: placed.modelData.text ?? ""; textFormat: Text.PlainText
                        color: placed.modelData.color; font.family: Theme.fontUi; font.weight: Font.DemiBold; font.pixelSize: placed.modelData.size ?? 24
                    }
                }
            }
        }
        InkLine { anchors.fill: parent; visible: !!win.current; stroke: win.current }

        // The pointer: a bright trail that goes by itself
        Shape {
            anchors.fill: parent
            visible: win.trail.length > 1
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeColor: Theme.withAlpha("#ff3b3b", 0.35); strokeWidth: 14; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                        PathPolyline { path: win.trail.map(p => Qt.point(p.x, p.y)) } }
            ShapePath { strokeColor: "#ff5a5a"; strokeWidth: 5; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                        PathPolyline { path: win.trail.map(p => Qt.point(p.x, p.y)) } }
        }
        Rectangle { visible: win.showing && win.tool === "laser"; x: win.pointer.x - 6; y: win.pointer.y - 6; width: 12; height: 12; radius: 6; color: "#ff5a5a"; border.width: 2; border.color: "#ffd0d0" }
        FrameAnimation {
            running: win.trail.length > 0
            onTriggered: { const t = Date.now() - 650; if (win.trail[0].t < t) win.trail = win.trail.filter(p => p.t >= t); }
        }
        // Where the eraser reaches
        Rectangle { visible: win.showing && win.tool === "eraser"; x: win.pointer.x - 11; y: win.pointer.y - 11; width: 22; height: 22; radius: 11; color: "transparent"; border.width: 2; border.color: Theme.withAlpha(Theme.text, 0.8) }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: win.tool === "text" ? Qt.IBeamCursor : win.draws ? Qt.CrossCursor : Qt.BlankCursor
            hoverEnabled: true
            onWheel: w => { if (win.tool === "spotlight") win.spotR = Math.max(50, Math.min(500, win.spotR + (w.angleDelta.y > 0 ? 20 : -20))); }
            onPressed: m => {
                words.leave(true);
                win.wiping = false;
                if (m.button === Qt.RightButton || win.tool === "eraser") { win.wipe(m.x, m.y); return; }
                if (win.tool === "text") { words.at(m.x, m.y); return; }
                if (win.draws) win.begin(m.x, m.y);
            }
            onPositionChanged: m => {
                win.pointer = Qt.point(m.x, m.y);
                if (win.tool === "laser") { win.trail = win.trail.concat([{ x: m.x, y: m.y, t: Date.now() }]); return; }
                if ((m.buttons & Qt.RightButton) || (m.buttons && win.tool === "eraser")) { win.wipe(m.x, m.y); return; }
                if (win.current) win.move(m.x, m.y, (m.modifiers & Qt.ShiftModifier) !== 0);
            }
            onReleased: { win.wiping = false; win.end(); }
        }

        // Typing on the screen
        TextInput {
            id: words
            visible: false
            color: win.ink
            font.family: Theme.fontUi; font.weight: Font.DemiBold; font.pixelSize: Math.round(14 + win.width_ * 2.4)
            function at(x_, y_) { x = x_; y = y_ - height / 2; text = ""; visible = true; forceActiveFocus(); }
            function leave(keep) {
                if (!visible) return;
                if (keep && text.trim()) win.add({ kind: "text", text: text, x: x, y: y, w: contentWidth, h: height, size: font.pixelSize, color: String(win.ink) });
                visible = false; text = "";
                keys.forceActiveFocus();
            }
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) leave(true);
                else if (e.key === Qt.Key_Escape) leave(false);
                else return;
                e.accepted = true;
            }
            Rectangle { z: -1; x: -8; y: -4; width: Math.max(60, parent.contentWidth + 20); height: parent.height + 8; radius: Theme.radius.sm
                        color: Theme.withAlpha(Theme.bg, 0.35); border.width: 1; border.color: Theme.withAlpha(win.ink, 0.6) }
        }

        // What the button under the pointer does, and its key
        LText {
            visible: win.showing && win.hint !== "" && !DrawState.snapping
            anchors { horizontalCenter: parent.horizontalCenter; bottom: bar.top; bottomMargin: 10 }
            role: "caption"; text: win.hint; color: Theme.text
            Rectangle { z: -1; anchors { fill: parent; margins: -7; leftMargin: -12; rightMargin: -12 } radius: height / 2; color: Theme.withAlpha(Theme.bg, 0.9); border.width: 1; border.color: Theme.border }
        }
        // the palette, bottom centre
        Rectangle {
            id: bar
            visible: win.showing && !DrawState.snapping
            opacity: win.current ? 0.35 : 1             // out of the way while you draw
            Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 28 }
            width: barRow.implicitWidth + 24; height: 48; radius: height / 2
            color: Theme.withAlpha(Theme.bg, 0.92)
            border.width: 1; border.color: Theme.border
            Row {
                id: barRow
                anchors.centerIn: parent
                spacing: 4
                Tool { icon: "ink_pen"; tip: "Pen · P"; on: win.tool === "pen"; onClicked: win.tool = "pen" }
                Tool { icon: "ink_highlighter"; tip: "Highlighter · H"; on: win.tool === "mark"; onClicked: win.tool = "mark" }
                Tool { icon: "north_east"; tip: "Arrow · A"; on: win.tool === "arrow"; onClicked: win.tool = "arrow" }
                Tool { icon: win.tool === "oval" ? "circle" : win.tool === "line" ? "horizontal_rule" : "rectangle"; tip: "Box, circle, line · R O I"
                       on: ["box", "oval", "line"].includes(win.tool); onClicked: win.tool = win.tool === "box" ? "oval" : win.tool === "oval" ? "line" : "box" }
                Tool { icon: "title"; tip: "Text · T"; on: win.tool === "text"; onClicked: win.tool = "text" }
                Tool { icon: "ink_eraser"; tip: "Eraser · E, or right-drag"; on: win.tool === "eraser"; onClicked: win.tool = "eraser" }
                Tool { icon: "stylus_laser_pointer"; tip: "Pointer · F"; on: win.tool === "laser"; onClicked: win.tool = "laser" }
                Split {}
                Repeater {
                    model: win.colors.length
                    Item {
                        required property int index
                        width: 28; height: 30
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            anchors.centerIn: parent
                            width: 20; height: 20; radius: height / 2
                            color: win.colors[index]
                            border.width: win.colorIndex === index ? 3 : 1
                            border.color: win.colorIndex === index ? Theme.text : Theme.border
                            scale: win.colorIndex === index ? 1.15 : 1
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Persist.data.inkColour = index }
                    }
                }
                Tool { icon: "line_weight"; label: Math.round(win.width_) + ""; tip: "Size · [ ]"; onClicked: Persist.data.inkWidth = win.width_ >= 14 ? 3 : win.width_ + 3 }
                Split {}
                Tool { icon: "undo"; tip: "Undo · Ctrl+Z"; dim: !win.past.length; onClicked: win.undo() }
                Tool { icon: "redo"; tip: "Redo · Ctrl+Shift+Z"; dim: !win.ahead.length; onClicked: win.redo() }
                Tool { icon: "delete_sweep"; tip: "Clear · C"; dim: !win.strokes.length; onClicked: win.change([]) }
                Split {}
                Tool { icon: "edit_square"; tip: "Board: dark, light, off · W"; on: win.board_ !== ""; onClicked: win.nextBoard() }
                Tool { icon: "flashlight_on"; tip: "Spotlight · L"; on: win.tool === "spotlight"; onClicked: win.tool = win.tool === "spotlight" ? "pen" : "spotlight" }
                Tool { icon: "zoom_in"; tip: "Zoom · Z"; on: win.zoomed; onClicked: win.setZoom(!win.zoomed) }
                Split {}
                Tool { icon: "screenshot_monitor"; tip: "Save a picture · S"; onClicked: DrawState.snap(win.monitor?.name ?? "") }
                Tool { icon: "keep"; tip: "Keep the ink, use your apps · K"; dim: !win.strokes.length; onClicked: win.keep() }
                Tool { icon: "check"; tip: "Done · Esc"; onClicked: DrawState.done() }
            }
        }
    }
    function nextBoard() { board_ = board_ === "" ? "dark" : board_ === "dark" ? "light" : ""; }
    function keep() {
        if (!strokes.length) return;
        DrawState.keep();
        Island.system("keep", "Your ink stays", "Ctrl+Super+D to go on drawing, then Esc to clear it");
    }

    Item {
        id: keys
        focus: true
        readonly property var picks: ({ [Qt.Key_P]: "pen", [Qt.Key_H]: "mark", [Qt.Key_I]: "line", [Qt.Key_A]: "arrow", [Qt.Key_R]: "box", [Qt.Key_O]: "oval",
                                        [Qt.Key_T]: "text", [Qt.Key_E]: "eraser", [Qt.Key_F]: "laser" })
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier;
            if (e.key === Qt.Key_Escape) DrawState.done();
            else if (ctrl && (e.key === Qt.Key_Y || (e.key === Qt.Key_Z && (e.modifiers & Qt.ShiftModifier)))) win.redo();
            else if (ctrl && e.key === Qt.Key_Z) win.undo();
            else if (ctrl) return;
            else if (picks[e.key]) win.tool = picks[e.key];
            else if (e.key === Qt.Key_C) win.change([]);
            else if (e.key === Qt.Key_L) win.tool = win.tool === "spotlight" ? "pen" : "spotlight";
            else if (e.key === Qt.Key_Z) win.setZoom(!win.zoomed);
            else if (e.key === Qt.Key_W) win.nextBoard();
            else if (e.key === Qt.Key_K) win.keep();
            else if (e.key === Qt.Key_S) DrawState.snap(win.monitor?.name ?? "");
            else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_5) Persist.data.inkColour = e.key - Qt.Key_1;
            else if (e.key === Qt.Key_BracketLeft) Persist.data.inkWidth = Math.max(2, win.width_ - 2);
            else if (e.key === Qt.Key_BracketRight) Persist.data.inkWidth = Math.min(24, win.width_ + 2);
            else return;
            e.accepted = true;
        }
    }

    component Split: Item { width: 9; height: 22; anchors.verticalCenter: parent.verticalCenter
                            Rectangle { x: 4; width: 1; height: parent.height; color: Theme.border } }
    component Tool: HoverTarget {
        id: tl
        property string icon
        property string label: ""
        property bool on: false
        property bool dim: false
        property string tip: ""
        opacity: dim ? 0.4 : 1
        Accessible.role: Accessible.Button; Accessible.name: tip
        HoverHandler { onHoveredChanged: win.hint = hovered ? tl.tip : win.hint === tl.tip ? "" : win.hint }
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; visible: tl.on; color: Theme.withAlpha(Theme.accent, 0.2) }
        width: label ? tlRow.implicitWidth + 14 : 30; height: 30
        anchors.verticalCenter: parent.verticalCenter
        Row { id: tlRow; anchors.centerIn: parent; spacing: 3
              LIcon { icon: tl.icon; size: 18; color: tl.on ? Theme.accent : Theme.text; anchors.verticalCenter: parent.verticalCenter }
              LText { visible: tl.label !== ""; role: "caption"; text: tl.label; anchors.verticalCenter: parent.verticalCenter } }
    }
}

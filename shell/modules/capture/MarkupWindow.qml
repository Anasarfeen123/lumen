// Marking up a screenshot (services/Markup.qml): pen, marker, arrow, box, text, numbered
// steps, hide (coarse blocks) and crop. Everything is kept in picture pixels, so the copy
// has the picture's full size whatever it's shown at.
//   P M A B T N H C tools · 1–5 colours · [ ] thickness · Ctrl+Z / Ctrl+Shift+Z · Enter saves · Esc leaves
import QtQuick
import QtQuick.Shapes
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
    readonly property bool showing: Markup.active && (Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? ""))
    property real fade: showing ? 1 : 0
    Behavior on fade { NumberAnimation { duration: Theme.reducedMotion ? 0 : win.showing ? Theme.motion.large : Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: win.showing ? Theme.curveEmphasized : Theme.curveAccelerate } }
    visible: showing || fade > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-markup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ink for pictures, like the drawing overlay's: the same in every theme
    readonly property var colours: ["#ff4d4d", "#ffd84d", "#5ce08a", "#4da3ff", "#ffffff"]
    property int colourIndex: 0
    readonly property string colour: colours[colourIndex]       // text: a colour kept in a mark would follow the property
    property string tool: "arrow"
    property int weight: 1                      // 0–2
    property var marks: []                      // { kind, colour, size, points, text, n }
    property var undone: []
    property var draft: null
    property rect frame: Qt.rect(0, 0, picture.sourceSize.width, picture.sourceSize.height)     // the crop
    property string note: ""
    property bool leaving: false                // Esc was pressed once with marks on the page
    readonly property bool touched: marks.length > 0 || frame.width !== picture.sourceSize.width || frame.height !== picture.sourceSize.height

    onShowingChanged: {
        if (!showing) return;
        marks = []; undone = []; draft = null; note = ""; leaving = false; tool = "arrow"; words.visible = false;
        frame = Qt.binding(() => Qt.rect(0, 0, picture.sourceSize.width, picture.sourceSize.height));
        Qt.callLater(() => keys.forceActiveFocus());
    }

    function add(m) { marks = marks.concat([m]); undone = []; leaving = false; note = ""; }
    function undo() { if (marks.length) { undone = undone.concat([marks[marks.length - 1]]); const m = marks[marks.length - 1]; marks = marks.slice(0, -1); if (m.kind === "crop") frame = m.before; } }
    function redo() { if (undone.length) { const m = undone[undone.length - 1]; undone = undone.slice(0, -1); marks = marks.concat([m]); if (m.kind === "crop") frame = m.after; } }
    function leave() {
        if (words.visible) { words.visible = false; keys.forceActiveFocus(); return; }
        if (touched && !leaving) { leaving = true; note = "Press Esc again to throw this away"; return; }
        Markup.close();
    }
    function save() {
        words.commit();
        if (!touched) { Markup.saved(Markup.path); return; }
        const file = Markup.target();
        const started = page.grabToImage(result => {
            if (result.saveToFile(file)) Markup.saved(file);
            else win.note = "The picture could not be saved";
        }, Qt.size(page.width, page.height));
        if (!started) note = "This picture is too large to save whole: crop it first";
    }

    Rectangle { anchors.fill: parent; color: Theme.scrim; opacity: 0.82 * win.fade }

    Item {
        id: desk
        anchors { fill: parent; topMargin: 56; bottomMargin: 116; leftMargin: 56; rightMargin: 56 }
        opacity: win.fade
        readonly property real fit: Math.min(1 / Math.max(0.01, ratio), width / Math.max(1, page.width), height / Math.max(1, page.height))
        readonly property real ratio: win.screen?.devicePixelRatio ?? 1

        Item {
            id: page
            width: Math.max(1, win.frame.width); height: Math.max(1, win.frame.height)
            anchors.centerIn: parent
            clip: true
            scale: desk.fit * (0.96 + 0.04 * win.fade)
            Behavior on scale { enabled: win.fade === 1 && !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            Item {
                id: sheet
                x: -win.frame.x; y: -win.frame.y
                width: picture.sourceSize.width; height: picture.sourceSize.height
                Image { id: picture; anchors.fill: parent; source: Markup.active ? "file://" + Markup.path.split("/").map(encodeURIComponent).join("/") : ""; cache: false; smooth: true; mipmap: true
                        onStatusChanged: if (status === Image.Error) win.note = "This picture can't be opened" }
                Repeater { model: win.marks.concat(win.draft && win.draft.kind !== "crop" ? [win.draft] : []); Mark { required property var modelData; mark: modelData } }
            }
        }

        // the crop being drawn, over the page so it never ends up in it
        Rectangle {
            readonly property var r: win.draft?.kind === "crop" ? win.span(win.draft) : null
            visible: r !== null
            x: hand.x + ((r?.x ?? 0) - win.frame.x) * desk.fit; y: hand.y + ((r?.y ?? 0) - win.frame.y) * desk.fit
            width: (r?.width ?? 0) * desk.fit; height: (r?.height ?? 0) * desk.fit
            color: Theme.withAlpha(Theme.onMedia, 0.12); border.width: 2; border.color: Theme.accent
        }

        MouseArea {
            id: hand
            anchors.centerIn: parent
            width: page.width * desk.fit; height: page.height * desk.fit
            enabled: win.showing
            cursorShape: win.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
            function at(m) { return Qt.point(Math.max(0, Math.min(page.width, m.x / desk.fit)) + win.frame.x, Math.max(0, Math.min(page.height, m.y / desk.fit)) + win.frame.y); }
            onPressed: m => {
                words.commit();
                const p = at(m), size = win.thick();
                if (win.tool === "text") { words.begin(p, m); return; }
                if (win.tool === "step") { win.add({ kind: "step", colour: win.colour, size, points: [p], n: win.marks.filter(k => k.kind === "step").length + 1 }); return; }
                win.draft = { kind: win.tool, colour: win.colour, size, points: [p, p] };
            }
            onPositionChanged: m => {
                if (!win.draft) return;
                const p = at(m), free = win.draft.kind === "pen" || win.draft.kind === "marker", list = win.draft.points;
                if (free && Math.hypot(p.x - list[list.length - 1].x, p.y - list[list.length - 1].y) < 2 / desk.fit) return;
                win.draft = Object.assign({}, win.draft, { points: free ? list.concat([p]) : [list[0], p] });
            }
            onReleased: {
                const d = win.draft; win.draft = null;
                if (!d) return;
                const r = win.span(d);
                if (d.kind !== "pen" && d.kind !== "marker" && Math.max(r.width, r.height) < 6 / desk.fit) return;      // a slip
                if (d.kind === "crop") {
                    if (r.width < 8 || r.height < 8) return;
                    const before = win.frame, after = Qt.rect(Math.round(r.x), Math.round(r.y), Math.round(r.width), Math.round(r.height));
                    win.add({ kind: "crop", before, after, points: [] }); win.frame = after; win.tool = "arrow";
                } else win.add(d);
            }
        }

        // typing straight onto the picture
        TextInput {
            id: words
            property point spot
            visible: false
            function begin(p, m) { spot = p; text = ""; x = hand.x + m.x; y = hand.y + m.y - height / 2; visible = true; forceActiveFocus(); }
            function commit() {
                if (!visible) return;
                visible = false; keys.forceActiveFocus();
                if (text.trim()) win.add({ kind: "text", colour: win.colour, size: win.thick(), points: [Qt.point(spot.x, spot.y)], text: text.trim() });
            }
            color: win.colour; font.family: Theme.fontUi; font.weight: Font.Bold; font.pixelSize: win.thick() * 5.5 * desk.fit
            Keys.onReturnPressed: commit()
            Keys.onEnterPressed: commit()
            Keys.onEscapePressed: win.leave()
        }
    }

    function thick() { return [3, 5, 9][weight] / Math.max(0.01, desk.fit); }
    function span(m) {
        const a = m.points[0], b = m.points[m.points.length - 1];
        return Qt.rect(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(a.x - b.x), Math.abs(a.y - b.y));
    }
    // black or white, whichever reads on an ink
    function inkOn(name) { const c = Qt.color(name); return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b > 0.55 ? Theme.scrim : Theme.onMedia; }

    component Mark: Item {
        id: k
        property var mark
        readonly property var r: mark.points.length > 1 ? win.span(mark) : Qt.rect(0, 0, 0, 0)
        readonly property point a: mark.points[0] ?? Qt.point(0, 0)
        readonly property point b: mark.points[mark.points.length - 1] ?? Qt.point(0, 0)
        anchors.fill: parent
        Loader {
            anchors.fill: parent
            sourceComponent: ({ pen: line, marker: line, arrow: arrow, box: box, hide: hide, step: step, text: letters })[k.mark.kind] ?? null
        }
        Component {
            id: line
            Shape {
                preferredRendererType: Shape.CurveRenderer
                opacity: k.mark.kind === "marker" ? 0.42 : 1
                ShapePath {
                    strokeColor: k.mark.colour; strokeWidth: k.mark.size * (k.mark.kind === "marker" ? 4.5 : 1)
                    fillColor: "transparent"; capStyle: k.mark.kind === "marker" ? ShapePath.FlatCap : ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                    PathPolyline { path: k.mark.points }
                }
            }
        }
        Component {
            id: arrow
            Shape {
                id: ar
                readonly property real turn: Math.atan2(k.b.y - k.a.y, k.b.x - k.a.x)
                readonly property real head: Math.min(k.mark.size * 4.5, Math.hypot(k.b.x - k.a.x, k.b.y - k.a.y) * 0.6)
                function off(angle, by) { return Qt.point(k.b.x - Math.cos(turn + angle) * by, k.b.y - Math.sin(turn + angle) * by); }
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: k.mark.colour; strokeWidth: k.mark.size; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathPolyline { path: [k.a, ar.off(0, ar.head * 0.7)] }
                }
                ShapePath {
                    strokeColor: k.mark.colour; strokeWidth: k.mark.size * 0.5; fillColor: k.mark.colour; joinStyle: ShapePath.RoundJoin
                    PathPolyline { path: [k.b, ar.off(0.48, ar.head), ar.off(-0.48, ar.head), k.b] }
                }
            }
        }
        Component { id: box; Item { Rectangle { x: k.r.x; y: k.r.y; width: k.r.width; height: k.r.height; radius: k.mark.size; color: "transparent"; border.width: k.mark.size; border.color: k.mark.colour } } }
        Component {
            id: hide
            Item {
                // one sample for each big block, so what was there can't be read back
                ShaderEffectSource {
                    readonly property real block: Math.max(14, Math.min(picture.sourceSize.width, picture.sourceSize.height) / 40)
                    x: k.r.x; y: k.r.y; width: k.r.width; height: k.r.height
                    sourceItem: picture; sourceRect: k.r; smooth: false
                    textureSize: Qt.size(Math.max(1, Math.round(k.r.width / block)), Math.max(1, Math.round(k.r.height / block)))
                }
            }
        }
        Component {
            id: step
            Item {
                Rectangle {
                    width: k.mark.size * 7; height: width; radius: width / 2; x: k.a.x - width / 2; y: k.a.y - height / 2
                    color: k.mark.colour
                    Text { anchors.centerIn: parent; text: k.mark.n ?? ""; color: win.inkOn(k.mark.colour); font.family: Theme.fontUi; font.weight: Font.Bold; font.pixelSize: parent.width * 0.56 }
                }
            }
        }
        Component {
            id: letters
            Item {
                Text { x: k.a.x; y: k.a.y - height / 2; text: k.mark.text ?? ""; textFormat: Text.PlainText; color: k.mark.colour; font.family: Theme.fontUi; font.weight: Font.Bold; font.pixelSize: k.mark.size * 5.5 }
            }
        }
    }

    readonly property var tools: [
        { id: "arrow", icon: "north_east", name: "Arrow", key: Qt.Key_A }, { id: "box", icon: "rectangle", name: "Box", key: Qt.Key_B },
        { id: "pen", icon: "draw", name: "Pen", key: Qt.Key_P }, { id: "marker", icon: "ink_highlighter", name: "Marker", key: Qt.Key_M },
        { id: "text", icon: "title", name: "Text", key: Qt.Key_T }, { id: "step", icon: "counter_1", name: "Numbered steps", key: Qt.Key_N },
        { id: "hide", icon: "blur_on", name: "Hide", key: Qt.Key_H }, { id: "crop", icon: "crop", name: "Crop", key: Qt.Key_C }]

    LText {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: bar.top; bottomMargin: 10 }
        visible: win.note !== ""; text: win.note; role: "bodyStrong"; color: Theme.onMedia; opacity: win.fade
    }
    GlassSurface {
        id: bar
        level: "panel"; radius: height / 2
        opacity: win.fade
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 32 - (1 - win.fade) * 24 }
        width: row.implicitWidth + 16; height: 52
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: win.tools
                Tool { required property var modelData; icon: modelData.icon; label: modelData.name; on: win.tool === modelData.id; onClicked: { words.commit(); win.tool = modelData.id; } }
            }
            Gap {}
            Repeater {
                model: win.colours.length
                HoverTarget {
                    id: dot
                    required property int index
                    width: 30; height: 36
                    Accessible.role: Accessible.Button; Accessible.name: "Colour " + (index + 1)
                    onClicked: win.colourIndex = index
                    hoverFeedback: false
                    Rectangle {
                        anchors.centerIn: parent
                        width: win.colourIndex === dot.index ? 22 : 16; height: width; radius: width / 2
                        Behavior on width { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
                        color: win.colours[dot.index]; border.width: win.colourIndex === dot.index ? 2 : 1; border.color: win.colourIndex === dot.index ? Theme.text : Theme.borderStrong
                    }
                }
            }
            Tool { icon: "line_weight"; label: "Thickness"; onClicked: win.weight = (win.weight + 1) % 3
                   Rectangle { anchors { bottom: parent.bottom; bottomMargin: 3; horizontalCenter: parent.horizontalCenter } width: 6 + win.weight * 6; height: 2; radius: 1; color: Theme.accent
                               Behavior on width { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } } } }
            Gap {}
            Tool { icon: "undo"; label: "Undo"; enabled: win.marks.length > 0; onClicked: win.undo() }
            Tool { icon: "redo"; label: "Redo"; enabled: win.undone.length > 0; onClicked: win.redo() }
            Tool { icon: "close"; label: "Close"; onClicked: win.leave() }
            HoverTarget {
                width: doneRow.implicitWidth + 28; height: 36
                Accessible.role: Accessible.Button; Accessible.name: "Save and copy"
                onClicked: win.save()
                Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.accent }
                Row { id: doneRow; anchors.centerIn: parent; spacing: 6
                      LIcon { icon: "check"; size: 18; color: Theme.accentInk; anchors.verticalCenter: parent.verticalCenter }
                      LText { role: "bodyStrong"; text: "Save and copy"; color: Theme.accentInk; anchors.verticalCenter: parent.verticalCenter } }
            }
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
            if (e.key === Qt.Key_Escape) win.leave();
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || (ctrl && (e.key === Qt.Key_S || e.key === Qt.Key_C))) win.save();
            else if (ctrl && e.key === Qt.Key_Z) shift ? win.redo() : win.undo();
            else if (ctrl && e.key === Qt.Key_Y) win.redo();
            else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_5) win.colourIndex = e.key - Qt.Key_1;
            else if (e.key === Qt.Key_BracketLeft) win.weight = Math.max(0, win.weight - 1);
            else if (e.key === Qt.Key_BracketRight) win.weight = Math.min(2, win.weight + 1);
            else { const t = win.tools.find(t => t.key === e.key); if (!t || ctrl) return; win.tool = t.id; }
            e.accepted = true;
        }
    }

    component Gap: Item { width: 13; height: 36; Rectangle { anchors.centerIn: parent; width: 1; height: 24; color: Theme.border } }
    component Tool: HoverTarget {
        id: tl
        property string icon
        property string label
        property bool on: false
        width: 36; height: 36
        opacity: enabled ? 1 : 0.35
        Accessible.role: Accessible.Button; Accessible.name: label
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.accent; opacity: tl.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } } }
        LIcon { anchors.centerIn: parent; icon: tl.icon; size: 20; color: tl.on ? Theme.accentInk : Theme.text }
    }
}

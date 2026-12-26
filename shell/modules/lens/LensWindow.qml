// Circle to search (services/Lens.qml): the frozen screen under a soft dim.
// Draw round something (a glowing stroke follows the pointer), click a window
// to take all of it, or drag a box. The circled part lifts out of the dim and
// a sheet rises from the bottom: ask Halo about it, or copy, translate,
// search, Google Lens, save, send to your phone.
//   Esc closes · right-click (or Redo) draws again · Enter asks
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Controls.Basic as QQC
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import "../ai/markdown.js" as Md

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool showing: Lens.open && (monitor?.name ?? screen?.name ?? "") === Lens.screen

    // Leaving: the frozen screen fades into the live one and the sheet drops away
    property real fade: showing ? 1 : 0
    Behavior on fade { NumberAnimation { duration: Theme.reducedMotion ? 0 : (win.showing ? 90 : 240); easing.type: Easing.OutCubic } }
    Binding { target: win.contentItem; property: "opacity"; value: win.fade }
    visible: showing || fade > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-lens"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // frozen-image pixels per window point (HiDPI / scaled monitors)
    readonly property real px: shot.sourceSize.width > 0 ? shot.sourceSize.width / width : 1
    readonly property real py: shot.sourceSize.height > 0 ? shot.sourceSize.height / height : 1
    property var points: []
    // the stroke, smoothed (two rounds of Chaikin's corner cutting) so it flows
    readonly property var smooth: {
        let p = points;
        for (let k = 0; k < 2 && p.length > 2; k++) {
            const q = [p[0]];
            for (let i = 0; i < p.length - 1; i++) {
                const a = p[i], b = p[i + 1];
                q.push(Qt.point(0.75 * a.x + 0.25 * b.x, 0.75 * a.y + 0.25 * b.y), Qt.point(0.25 * a.x + 0.75 * b.x, 0.25 * a.y + 0.75 * b.y));
            }
            q.push(p[p.length - 1]);
            p = q;
        }
        return p;
    }
    // Selection actions belong to the window: all drawing and sheet handlers
    // call win.pickBox(), win.redo() and win.windowAt().
    function windowAt(x, y) {
        const ox = win.screen?.x ?? 0, oy = win.screen?.y ?? 0, ws = monitor?.activeWorkspace?.id;
        const hit = Hyprland.toplevels.values.map(t => t.lastIpcObject ?? {})
            .filter(o => o.workspace?.id === ws && o.at && o.size)
            .sort((a, b) => (b.floating === true) - (a.floating === true))
            .find(o => x >= o.at[0] - ox && x < o.at[0] - ox + o.size[0] && y >= o.at[1] - oy && y < o.at[1] - oy + o.size[1]);
        return hit ? Qt.rect(hit.at[0] - ox, hit.at[1] - oy, hit.size[0], hit.size[1]) : Qt.rect(0, 0, win.width, win.height);
    }
    function go(text) { if (!Lens.ready || Lens.busy) return; if (Ai.configured) Lens.ask(text); else Lens.webSearch(text); }
    function pickBox() { const r = win.box; Lens.pick(Qt.rect(r.x * win.px, r.y * win.py, r.width * win.px, r.height * win.py)); }
    property bool adjusting: false        // dragging a corner or the selection itself
    function redo() { points = []; box = Qt.rect(0, 0, 0, 0); question.text = ""; Lens.reset(); keys.forceActiveFocus(); }

    property bool drawing: false
    property rect box: Qt.rect(0, 0, 0, 0)      // the selection, in window points
    readonly property bool hasBox: box.width > 0

    onShowingChanged: {
        points = []; drawing = false; box = Qt.rect(0, 0, 0, 0); question.text = "";
        if (showing) { Hyprland.refreshToplevels(); enter.restart(); Qt.callLater(() => keys.forceActiveFocus()); }
    }

    // Behind the frozen screen as it settles back: a deep backdrop
    Rectangle { anchors.fill: parent; color: Theme.scrim; opacity: win.lift }

    // The frozen screen settles back a touch into a rounded card while you
    // circle (like a phone's circle to search), and springs back when done.
    // Everything that works in screen points lives inside it, unscaled.
    property real lift: showing ? 1 : 0
    Behavior on lift { NumberAnimation { duration: Theme.reducedMotion ? 0 : (win.showing ? Theme.motion.large : Theme.motion.normal); easing.type: Easing.Bezier; easing.bezierCurve: win.showing ? Theme.curveEmphasized : Theme.curveAccelerate } }
    // the card's rounded corners (a mask: a clipping rectangle won't stay see-through)
    Item {
        id: stageMask
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Rectangle { anchors.fill: parent; radius: stage.radius; color: Theme.onMedia }
    }
    Item {
        id: stage
        anchors.fill: parent
        readonly property real radius: Theme.radius.island * win.lift
        scale: 1 - 0.032 * win.lift
        layer.enabled: win.lift > 0.001
        layer.effect: MultiEffect { maskEnabled: true; maskSource: stageMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }

    Image {
        id: shot
        anchors.fill: parent
        source: Lens.shot ? "file://" + Lens.shot : ""
        fillMode: Image.Stretch
        cache: false
        asynchronous: false
        smooth: true
    }

    // ── the dim, with the circled part left bright ──
    readonly property color dim: Qt.rgba(0, 0, 0, win.hasBox ? 0.5 : 0.28)
    Item {
        anchors.fill: parent
        opacity: dimIn.value
        QtObject { id: dimIn; property real value: 0 }
        Rectangle { x: 0; y: 0; width: parent.width; height: win.hasBox ? win.box.y : parent.height; color: stage.dim }
        Rectangle { visible: win.hasBox; x: 0; y: win.box.y; width: win.box.x; height: win.box.height; color: stage.dim }
        Rectangle { visible: win.hasBox; x: win.box.x + win.box.width; y: win.box.y; width: parent.width - x; height: win.box.height; color: stage.dim }
        Rectangle { visible: win.hasBox; x: 0; y: win.box.y + win.box.height; width: parent.width; height: parent.height - y; color: stage.dim }
        Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
    }
    // Arriving: a glowing rim and one shimmer across the screen
    Rectangle {
        id: rim
        anchors.fill: parent
        color: "transparent"
        border.width: 3
        border.color: Theme.accent
        radius: stage.radius
        opacity: 0
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Theme.accent; shadowBlur: 1; shadowOpacity: 0.9; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
    }
    Rectangle {
        id: shimmer
        width: parent.width * 0.35; height: parent.height
        x: -width
        opacity: 0.0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.withAlpha(Theme.accent, 0.16) }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    SequentialAnimation {
        id: enter
        ScriptAction { script: { dimIn.value = 0; rim.opacity = 0; shimmer.x = -shimmer.width; } }
        ParallelAnimation {
            NumberAnimation { target: dimIn; property: "value"; to: 1; duration: Theme.reducedMotion ? 0 : 260 }
            SequentialAnimation {
                NumberAnimation { target: rim; property: "opacity"; to: 0.85; duration: Theme.reducedMotion ? 0 : 200 }
                NumberAnimation { target: rim; property: "opacity"; to: 0.35; duration: Theme.reducedMotion ? 0 : 900; easing.type: Easing.OutCubic }
            }
            SequentialAnimation {
                PropertyAction { target: shimmer; property: "opacity"; value: Theme.reducedMotion ? 0 : 1 }
                NumberAnimation { target: shimmer; property: "x"; to: win.width; duration: Theme.reducedMotion ? 0 : 900; easing.type: Easing.InOutCubic }
                PropertyAction { target: shimmer; property: "opacity"; value: 0 }
            }
        }
    }

    // A hint until you draw
    Rectangle {
        visible: !win.hasBox && !win.drawing
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 48 }
        width: hintRow.implicitWidth + 32; height: 40; radius: height / 2
        color: Theme.withAlpha(Theme.bg, 0.82)
        border.width: 1; border.color: Theme.border
        Row {
            id: hintRow
            anchors.centerIn: parent
            spacing: 10
            LText { text: "Circle anything, or click a window"; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // ── drawing ──
    MouseArea {
        id: drawArea
        // The picture is shown a little smaller than the screen: a stroke may start or end in
        // the margin round it, and counts from the edge
        readonly property int reach: 80
        function at(m) { return Qt.point(Math.max(0, Math.min(win.width, m.x - reach)), Math.max(0, Math.min(win.height, m.y - reach))); }
        anchors { fill: parent; margins: -reach }
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.CrossCursor
        enabled: !sheetHover.hovered && !Lens.busy
        property point start
        onPressed: m => {
            if (m.button === Qt.RightButton) { win.redo(); return; }
            start = at(m);
            win.points = [start];
            win.drawing = true;
            win.box = Qt.rect(0, 0, 0, 0);
            Lens.reset();
        }
        onPositionChanged: m => {
            if (!win.drawing) return;
            const p = win.points, l = p[p.length - 1], q = at(m);
            if (Math.hypot(q.x - l.x, q.y - l.y) < 3) return;
            // a new list each time: assigning the same (pushed-to) array isn't seen as a
            // change, so the stroke never redrew while you drew
            win.points = p.concat([q]);
        }
        onReleased: m => {
            if (!win.drawing) return;
            win.drawing = false;
            const p = win.points;
            const xs = p.map(q => q.x), ys = p.map(q => q.y);
            let r = Qt.rect(Math.min(...xs), Math.min(...ys), Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys));
            if (r.width < 8 && r.height < 8) r = win.windowAt(at(m).x, at(m).y);      // a click: the window under it
            else r = Qt.rect(r.x - 10, r.y - 10, r.width + 20, r.height + 20);
            // keep it on screen, at least 24 px
            const x = Math.max(0, r.x), y = Math.max(0, r.y);
            r = Qt.rect(x, y, Math.max(24, Math.min(win.width - x, r.x + r.width - x)), Math.max(24, Math.min(win.height - y, r.y + r.height - y)));
            win.box = r;
            fadeStroke.restart();
            win.pickBox();
            Qt.callLater(() => question.forceActiveFocus());
        }
    }
    // A piece picked from outside (lens IPC) shows the same way
    Connections {
        target: Lens
        function onSelChanged() { if (win.showing && !win.hasBox && Lens.picked) win.box = Qt.rect(Lens.sel.x / win.px, Lens.sel.y / win.py, Lens.sel.width / win.px, Lens.sel.height / win.py); }
    }
    // dev sessions only (LUMEN_DEV): trace a circle, as if drawn, to check the stroke
    IpcHandler {
        target: "lensDev"
        enabled: win.showing && Quickshell.env("LUMEN_DEV") === "1"
        function circle(): void {
            if (Quickshell.env("LUMEN_DEV") !== "1" || !win.showing) return;
            const pts = [];
            for (let a = 0; a <= 2 * Math.PI * 1.08; a += 0.08) pts.push(Qt.point(win.width / 2 + 260 * Math.cos(a), win.height / 2 + 170 * Math.sin(a)));
            win.drawing = true; win.points = pts;
        }
    }
    // The stroke: a glowing line that follows the pointer, fading once you let go
    Shape {
        id: stroke
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: true
        layer.samples: 4
        visible: false            // drawn through the flowing gradient below
        ShapePath {
            strokeColor: Theme.onMedia
            strokeWidth: 7
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: win.smooth }
        }
    }
    // the stroke's colour: the accent, lighter and warmer, flowing along as you draw
    Item {
        id: strokeInk
        anchors.fill: parent
        opacity: 1
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Theme.accent; shadowBlur: 0.9; shadowOpacity: 1; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
        Item {
            id: inkColour
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Rectangle {
                width: parent.width * 2; height: parent.height
                x: -parent.width * inkColour.flow
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.00; color: Theme.accent }
                    GradientStop { position: 0.17; color: Qt.lighter(Theme.accent, 1.45) }
                    GradientStop { position: 0.33; color: Qt.tint(Theme.accent, "#66ffd27a") }
                    GradientStop { position: 0.50; color: Theme.accent }
                    GradientStop { position: 0.67; color: Qt.lighter(Theme.accent, 1.45) }
                    GradientStop { position: 0.83; color: Qt.tint(Theme.accent, "#66ffd27a") }
                    GradientStop { position: 1.00; color: Theme.accent }
                }
            }
            property real flow: 0
            NumberAnimation on flow { running: win.showing && !Theme.reducedMotion; from: 0; to: 1; duration: 2600; loops: Animation.Infinite }
        }
        MultiEffect { anchors.fill: parent; source: inkColour; maskEnabled: true; maskSource: stroke; maskThresholdMin: 0.3; maskSpreadAtMin: 0.4 }
    }
    SequentialAnimation {
        id: fadeStroke
        NumberAnimation { target: strokeInk; property: "opacity"; to: 0; duration: Theme.reducedMotion ? 0 : 420; easing.type: Easing.OutCubic }
        ScriptAction { script: { win.points = []; strokeInk.opacity = 1; } }
    }

    // The circled part: a glowing frame with corner brackets
    Item {
        id: frame
        visible: win.hasBox
        x: win.box.x; y: win.box.y; width: win.box.width; height: win.box.height
        Behavior on x { enabled: !Theme.reducedMotion && !win.adjusting; SpringAnimation { spring: 4; damping: 0.4 } }
        Behavior on y { enabled: !Theme.reducedMotion && !win.adjusting; SpringAnimation { spring: 4; damping: 0.4 } }
        Behavior on width { enabled: !Theme.reducedMotion && !win.adjusting; SpringAnimation { spring: 4; damping: 0.4 } }
        Behavior on height { enabled: !Theme.reducedMotion && !win.adjusting; SpringAnimation { spring: 4; damping: 0.4 } }
        // the circled piece, lifted a little off the screen with a soft shadow
        property real pop: 0
        onVisibleChanged: if (visible) { pop = 0; popIn.restart(); }
        NumberAnimation { id: popIn; target: frame; property: "pop"; from: 0; to: 1; duration: Theme.reducedMotion ? 0 : Theme.motion.large; easing.type: Easing.OutCubic }
        Item {
            anchors.fill: parent
            scale: 1 + 0.018 * frame.pop
            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Theme.scrim; shadowBlur: 1; shadowOpacity: 0.55 * frame.pop; shadowVerticalOffset: 10 * frame.pop; shadowHorizontalOffset: 0 }
            ClippingRectangle {
                anchors.fill: parent
                radius: Theme.radius.md
                color: "transparent"
                ShaderEffectSource {
                    anchors.fill: parent
                    sourceItem: shot
                    sourceRect: Qt.rect(frame.x, frame.y, frame.width, frame.height)
                    live: true
                }
                Rectangle { anchors.fill: parent; radius: Theme.radius.md; color: "transparent"; border.width: 1; border.color: Theme.withAlpha(Theme.onMedia, 0.25) }
            }
        }
        // adjust it, as on a phone: drag inside to move · drag a corner to resize
        MouseArea {
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            enabled: !win.drawing && !Lens.busy
            property point from
            property rect start
            onPressed: m => { from = mapToItem(stage, m.x, m.y); start = win.box; win.adjusting = true; }
            onPositionChanged: m => {
                if (!pressed) return;
                const p = mapToItem(stage, m.x, m.y);
                win.box = Qt.rect(Math.max(0, Math.min(stage.width - start.width, start.x + p.x - from.x)),
                                  Math.max(0, Math.min(stage.height - start.height, start.y + p.y - from.y)), start.width, start.height);
            }
            onReleased: { win.adjusting = false; if (win.box !== start) win.pickBox(); }
        }
        Repeater {
            model: 4
            MouseArea {
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index >= 2
                width: 34; height: 34
                x: atRight ? frame.width - 17 : -17
                y: atBottom ? frame.height - 17 : -17
                z: 5
                cursorShape: (atRight !== atBottom) ? Qt.SizeBDiagCursor : Qt.SizeFDiagCursor
                enabled: !Lens.busy
                preventStealing: true
                property rect start
                onPressed: { start = win.box; win.adjusting = true; }
                onPositionChanged: m => {
                    if (!pressed) return;
                    const p = mapToItem(stage, m.x, m.y);
                    let l = start.x, t = start.y, r = start.x + start.width, b = start.y + start.height;
                    if (atRight) r = Math.max(l + 24, Math.min(stage.width, p.x)); else l = Math.min(r - 24, Math.max(0, p.x));
                    if (atBottom) b = Math.max(t + 24, Math.min(stage.height, p.y)); else t = Math.min(b - 24, Math.max(0, p.y));
                    win.box = Qt.rect(l, t, r - l, b - t);
                }
                onReleased: { win.adjusting = false; win.pickBox(); }
            }
        }
        // accent corner brackets that spring into place
        Repeater {
            model: 4
            Item {
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index >= 2
                readonly property real arm: Math.min(26, Math.min(frame.width, frame.height) / 3)
                readonly property real out: 7 + 10 * (1 - frame.pop)
                width: arm; height: arm
                x: atRight ? frame.width - arm + out : -out
                y: atBottom ? frame.height - arm + out : -out
                opacity: frame.pop
                layer.enabled: true
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Theme.accent; shadowBlur: 0.6; shadowOpacity: 0.9; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
                Rectangle { width: parent.width; height: 4; radius: 2; color: Theme.accent; y: parent.atBottom ? parent.height - 4 : 0 }
                Rectangle { width: 4; height: parent.height; radius: 2; color: Theme.accent; x: parent.atRight ? parent.width - 4 : 0 }
            }
        }
        // reading the text: a light sweeping down the piece
        Rectangle {
            visible: Lens.reading && !Theme.reducedMotion
            width: parent.width; height: Math.min(60, parent.height / 2)
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Theme.withAlpha(Theme.accent, 0.25) }
            }
            NumberAnimation on y { running: Lens.reading; from: -60; to: frame.height; duration: 1100; loops: Animation.Infinite }
            clip: true
        }
    }

    }   // stage

    // ── the sheet ──
    GlassSurface {
        id: sheet
        // The sheet owns its whole input area; blank space must not start a
        // new selection on the frozen screen underneath it.
        MouseArea { anchors.fill: parent }
        HoverHandler { id: sheetHover }
        level: "panel"
        readonly property bool up: win.hasBox && !win.drawing && win.showing
        opacity: up ? 1 : 0
        scale: up ? 1 : 0.94
        Behavior on opacity { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.normal } }
        Behavior on scale { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        transformOrigin: Item.Bottom
        width: Math.min(720, win.width - 48)
        height: sheetCol.implicitHeight + Theme.space.s4 * 2 + 6
        anchors.horizontalCenter: parent.horizontalCenter
        y: up ? win.height - height - 28 : win.height + 20
        Behavior on y { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        Behavior on height { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        radius: Theme.radius.lg

        // a grab handle, as on a phone's sheet
        Rectangle { anchors { top: parent.top; topMargin: 7; horizontalCenter: parent.horizontalCenter } width: 36; height: 4; radius: 2; color: Theme.withAlpha(Theme.text, 0.22) }

        Column {
            id: sheetCol
            x: Theme.space.s4; y: Theme.space.s4 + 6
            width: parent.width - Theme.space.s4 * 2
            spacing: Theme.space.s3

            Row {
                width: parent.width
                spacing: Theme.space.s3
                ClippingRectangle {
                    id: thumb
                    readonly property real aspect: win.box.width / Math.max(1, win.box.height)
                    width: Math.min(120, 64 * aspect); height: Math.max(24, Math.min(64, 120 / aspect))
                    anchors.verticalCenter: parent.verticalCenter
                    radius: Theme.radius.sm
                    color: Theme.withAlpha(Theme.text, 0.06)
                    Image { anchors.fill: parent; source: Lens.cropReady ? "file://" + Lens.cropReady : ""; fillMode: Image.PreserveAspectFit; cache: false; asynchronous: true }
                }
                Column {
                    width: parent.width - thumb.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    LText { role: "caption"; color: Theme.textMuted
                            text: Lens.cropping ? "Preparing the selection…" : Lens.reading ? "Reading the text…" : Lens.text ? (n => n + (n === 1 ? " word" : " words") + " found")(Lens.text.split(/\s+/).filter(w => w).length) : Lens.codes.length ? "QR code" : "No text in it" }
                    // all of it: scroll, and select the part you want
                    Flickable {
                        width: parent.width
                        height: Math.min(contentHeight, 108)
                        visible: contentHeight > 0
                        contentHeight: Lens.text !== "" ? words.contentHeight : 0
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: words
                        visible: Lens.text !== ""
                        width: parent.width
                        readOnly: true; selectByMouse: true
                        wrapMode: Text.Wrap
                        text: Lens.tidy
                        color: Theme.text
                        selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                        font.family: Theme.fontUi; font.pixelSize: Theme.size.body
                    }
                    }
                }
            }

            LText {
                width: parent.width
                visible: Lens.message !== "" || Lens.busy || Lens.translating
                text: Lens.busy ? "Working…" : Lens.translating ? "Translating…" : Lens.message
                color: Lens.busy || Lens.translating ? Theme.textSecondary : Theme.warning
                wrapMode: Text.Wrap; lineHeight: 1.45; textFormat: Text.PlainText
            }

            // the translation, when there's no model to ask (Google Translate)
            TextEdit {
                visible: Lens.translation !== ""
                width: parent.width
                readOnly: true; selectByMouse: true; wrapMode: Text.Wrap
                text: Lens.translation
                color: Theme.text; selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                font.family: Theme.fontUi; font.pixelSize: Theme.size.heading
            }

            // Ask Halo; without a model the same field searches the web
            Rectangle {
                width: parent.width; height: 44; radius: height / 2
                color: Theme.withAlpha(Theme.text, 0.05)
                border.width: 1; border.color: question.activeFocus ? Theme.withAlpha(Theme.accent, 0.6) : Theme.border
                LIcon { id: askOrb; x: 14; anchors.verticalCenter: parent.verticalCenter; icon: Ai.configured ? "auto_awesome" : "travel_explore"; size: 18; color: Theme.textSecondary }
                QQC.TextField {
                    id: question
                    anchors { left: askOrb.right; leftMargin: 10; right: askBtn.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    background: null
                    color: Theme.text
                    placeholderText: Ai.configured ? "Ask " + Halo.name + " about this" : Lens.text ? "Search the web for this" : "Search the web"
                    placeholderTextColor: Theme.textMuted
                    font.family: Theme.fontUi; font.pixelSize: Theme.size.body
                    selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                    onAccepted: win.go(text)
                    Keys.onEscapePressed: Lens.close()
                }
                HoverTarget {
                    id: askBtn
                    enabled: Lens.ready && !Lens.busy
                    opacity: enabled ? 1 : 0.4
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    width: 32; height: 32
                    onClicked: win.go(question.text)
                    Rectangle { anchors.fill: parent; radius: height / 2; color: Theme.accent; z: -1 }
                    LIcon { anchors.centerIn: parent; icon: "arrow_upward"; size: 18; fill: 1; color: Theme.accentInk }
                }
            }

            // Halo's answer, right here
            Rectangle {
                id: answerBox
                visible: Lens.asked
                width: parent.width
                height: visible ? Math.min(answer.implicitHeight + Theme.space.s3 * 2, win.height * 0.4) : 0
                radius: Theme.radius.md
                color: Theme.withAlpha(Theme.surfaceElevated, 0.8)
                border.width: 1; border.color: Theme.border
                readonly property string txt: Ai.busy ? Ai.streamText : (Ai.messages.length ? (Ai.messages[Ai.messages.length - 1].text ?? "") : "")
                Flickable {
                    anchors { fill: parent; margins: Theme.space.s3 }
                    contentHeight: answer.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Text {
                        id: answer
                        width: parent.width
                        wrapMode: Text.Wrap
                        textFormat: Text.RichText
                        color: Theme.text
                        font.family: Theme.fontUi; font.pixelSize: Theme.size.body
                        text: answerBox.txt ? Md.toHtml(answerBox.txt, { accent: Theme.accent.toString(), muted: Theme.textMuted.toString(), mono: Theme.fontMono,
                                                                               codeBg: Theme.surfaceHover.toString(), blockBg: Theme.surface.toString() })
                              : (Ai.error ? '<span style="color:' + Theme.error + '">' + Ai.error + '</span>' : (Ai.phase === "reading" || Ai.phase === "" ? "Looking…" : "Thinking…"))
                        onLinkActivated: link => Qt.openUrlExternally(link)
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: 6
                move: Transition { enabled: !Theme.reducedMotion; NumberAnimation { properties: "x,y"; duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveSurface } }
                add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.motion.normal } }
                Chip { visible: Lens.asked && !Ai.busy && Ai.messages.length > 0; primary: true; icon: "open_in_full"; text: "Continue in " + Halo.name; onClicked: { Lens.close(); Ai.show(); } }
                Chip { visible: Lens.link !== ""; enabled: !Lens.busy; primary: !Lens.asked; icon: "open_in_new"; text: "Open " + Lens.link.replace(/^https?:\/\/(www\.)?/i, "").replace(/\/.*$/, "").slice(0, 28); onClicked: Lens.openLink() }
                Chip { visible: Lens.codes.length > 0 && Lens.link === ""; enabled: !Lens.busy; primary: true; icon: "qr_code_2"; text: "Copy the code's text"; onClicked: Lens.copy(Lens.codes[0]) }
                Chip { visible: Lens.email !== ""; enabled: !Lens.busy; icon: "mail"; text: "Write to " + Lens.email.slice(0, 28); onClicked: Lens.writeEmail() }
                Chip { visible: Lens.translation !== ""; enabled: !Lens.busy; primary: true; icon: "content_copy"; text: "Copy translation"; onClicked: Lens.copy(Lens.translation) }
                Chip { visible: Lens.text !== ""; enabled: Lens.ready && !Lens.busy; primary: !Lens.asked && Lens.link === "" && Lens.translation === ""; icon: "content_copy"; text: words.selectedText ? "Copy selection" : "Copy text"; onClicked: words.selectedText ? Lens.copy(words.selectedText) : Lens.copyText() }
                Chip { visible: Lens.text !== "" && Lens.translation === "" && !/^\S+$/.test(Lens.text.trim()); enabled: Lens.ready && !Lens.busy && !Lens.translating; icon: "translate"; text: "Translate"; onClicked: Lens.translate() }
                Chip { visible: Lens.text !== "" && Ai.configured; enabled: !Lens.busy; icon: "travel_explore"; text: "Search the web"; onClicked: Lens.webSearch("") }
                Chip { enabled: Lens.ready && !Lens.busy; icon: "image_search"; text: "Google Lens"; onClicked: Lens.google() }
                Chip { enabled: Lens.ready && !Lens.busy; compact: true; icon: "image"; text: "Copy picture"; onClicked: Lens.copyImage() }
                Chip { enabled: Lens.ready && !Lens.busy; compact: true; icon: "save"; text: "Save picture"; onClicked: Lens.save() }
                Chip { visible: Link.connected; enabled: Lens.ready && !Lens.busy; compact: true; icon: "smartphone"; text: "Send to phone"; onClicked: Lens.toPhone() }
            }
        }
    }

    component Chip: HoverTarget {
        id: chip
        property string icon
        property string text
        property bool primary: false
        property bool compact: false        // just the picture (the name is for screen readers)
        width: compact ? height : chipRow.implicitWidth + Theme.space.s3 * 2; height: Theme.space.s8
        opacity: enabled ? 1 : 0.45
        activeFocusOnTab: enabled
        Accessible.role: Accessible.Button
        Accessible.name: chip.text
        Keys.onReturnPressed: clicked(null)
        Keys.onSpacePressed: clicked(null)
        Rectangle {
            anchors.fill: parent; radius: height / 2; z: -1
            color: chip.primary ? Theme.withAlpha(Theme.accent, 0.2) : Theme.withAlpha(Theme.text, chip.containsMouse ? 0.1 : 0.06)
            border.width: 1; border.color: chip.primary ? Theme.withAlpha(Theme.accent, 0.45) : Theme.border
        }
        Row { id: chipRow; anchors.centerIn: parent; spacing: 6
              LIcon { icon: chip.icon; size: 15; color: chip.primary ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
              LText { visible: !chip.compact; role: "barCaption"; text: chip.text; color: chip.primary ? Theme.accent : Theme.text; anchors.verticalCenter: parent.verticalCenter } }
    }

    // Keyboard: Esc closes (or steps back from a selection), Enter asks
    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { if (win.hasBox && !Lens.asked) win.redo(); else Lens.close(); e.accepted = true; }
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && Lens.ready && !Lens.busy) { win.go(""); e.accepted = true; }
            else if (e.key === Qt.Key_C && (e.modifiers & Qt.ControlModifier)) { if ((e.modifiers & Qt.ShiftModifier) || !Lens.text) Lens.copyImage(); else Lens.copyText(); e.accepted = true; }
        }
    }
}

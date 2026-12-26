// The Dynamic Island — one per monitor, rendering what services/Island.qml
// decides, on the screen it decides (Island.screen); the others show the clock.
//
// Morph (DESIGN.md §8.3): the glass body springs to the new size while the
// content fades out → swaps → fades in once the shape is mostly there, so
// text never squashes. Only the island's own size animates.
//
// Pointer:  hover ≥300 ms → peek   ·   click → pin / act   ·   leave → collapse (250 ms)
//           scroll → volume · Ctrl+scroll → brightness
//           Shift+scroll or sideways scroll → the "Now" timeline (then plain scroll scrubs)
// Keyboard: Super+M pins (focus grabbed) · Space play/pause · ←/→ prev/next (timeline: scrub) · Esc close
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services
import "content"

PanelWindow {
    id: win

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    // Single monitor: always the focused one (Hyprland sends no focus events).
    readonly property bool isFocused: Quickshell.screens.length <= 1
                                      || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? "")
    readonly property bool fullscreenBelow: monitor?.activeWorkspace?.hasFullscreen ?? false
    // Mirrors the bar: when windows are open the pills merge into one bar and
    // the idle island becomes a flat clock inside it (no glass on glass).
    readonly property bool merged: (monitor?.activeWorkspace?.toplevels?.values?.length ?? 0) > 0
    // The island hands its glass to the bar the instant merging starts (the
    // bar begins at the island's exact shape), and takes it back only after
    // the bar has finished gliding home — so there is never a gap or a double.
    property bool mergedLook: merged
    onMergedChanged: {
        if (merged) { mergeRelease.stop(); mergedLook = true; }
        else mergeRelease.restart();
    }
    // (just before the bar finishes gliding home at 380 ms: the two overlap for a moment instead of
    // leaving a frame where neither has its glass)
    Timer { id: mergeRelease; interval: Theme.reducedMotion ? 0 : Math.max(0, Theme.motion.normal * Theme.motion.exitRatio - Theme.motion.micro / 4); onTriggered: win.mergedLook = false }
    // The overview's search field has taken the island's place
    readonly property bool handedOff: Overview.handoff && isFocused

    // The island in charge. The others rest, or (Settings: every screen) show the same card
    readonly property bool owner: Quickshell.screens.length <= 1 || Island.screen === (monitor?.name ?? "")
    readonly property bool mirrors: Island.everywhere && Island.kind !== "idle" && !Island.pinned && !Island.hovered && !Island.timelineOpen
    // Local hover intent: only the island in charge feeds the controller.
    property bool hoverIntent: false
    readonly property string variant: owner || mirrors ? Island.variant : (hoverIntent ? "idlePeek" : "idle")
    readonly property bool expanded: ["mediaExpanded", "notification", "critical"].includes(variant)

    // Over fullscreen apps, stay invisible unless something is actually happening.
    readonly property bool hidden: (fullscreenBelow && ["idle", "idlePeek", "recording"].includes(variant)) || Lens.open

    anchors.top: true
    color: "transparent"
    implicitWidth: Theme.island.expandedWidth + 2 * Theme.space.s8
    // Tall enough for the tallest view (lyrics, the timeline) plus its shadow
    implicitHeight: Theme.edgeGap + Math.max(Theme.island.mediaHeight, body.targetH) + Theme.space.s8 + Theme.space.s4
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-island"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (Island.pinned && owner) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: Region { item: win.hidden || win.handedOff ? emptyMask : body }
    Item { id: emptyMask; width: 0; height: 0 }

    // Unpin rules (a Hyprland focus grab proved unreliable here):
    //   Esc · click the island again · focus moves to a window · the
    //   pointer leaving it
    // An open island mustn't sit in your way:
    //  · opened by a click (pinned): closes 0.7 s after the pointer leaves it
    //  · a card it shows by itself (Halo, a notification, a message…): clicking
    //    into a window puts it away, once it has been up a second
    Connections {
        target: Hyprland
        enabled: win.owner
        function onActiveToplevelChanged() {
            if (Island.pinned) { Island.unpin(); return; }
            if (Island.active && Island.expanded && !Island.pointerInside && ["halo", "notification", "message", "device", "screenshot", "system", "context"].includes(Island.kind)
                && Date.now() - Island.activeSince > 1000) Island.dismiss();
        }
    }
    // (only once the pointer has been on it: opened with Super+M it stays until
    // Esc, a click elsewhere or a window taking focus)
    property bool visited: false
    Connections {
        target: Island
        function onPinnedChanged() { win.visited = Island.pointerInside; }
        function onPointerInsideChanged() { if (Island.pointerInside) win.visited = true; }
    }
    Timer {
        interval: 700
        running: Island.pinned && win.visited && win.owner && !Island.pointerInside && !Island.timelineOpen
        onTriggered: Island.unpin()
    }

    // ── Content swap sequencing ──
    property string shown: variant
    property var shownData: Island.info
    onVariantChanged: {
        if (variant === shown) return;
        if (Reload.early) { shown = variant; shownData = Island.info; return; }      // after a reload: no blink
        swap.restart();
    }
    Connections {
        target: Island
        // Same variant, new data (e.g. volume burst): update in place, no animation.
        function onInfoChanged() { if (win.variant === win.shown) win.shownData = Island.info; }
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: loader; property: "opacity"; to: 0; duration: Theme.reducedMotion ? 0 : Theme.motion.micro / 2 }
        ScriptAction { script: { win.shown = win.variant; win.shownData = Island.info; } }
        PauseAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.micro }
        NumberAnimation { target: loader; property: "opacity"; to: 1; duration: Theme.reducedMotion ? 100 : Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard }
    }

    function componentFor(v) {
        return ({
            idle: idleC, idlePeek: peekC, osd: osdC, workspace: wsC, system: sysC,
            screenshot: shotC, recording: recC, mediaCompact: mediaCompactC,
            mediaExpanded: mediaExpandedC, notification: notifC, critical: critC, timer: timerC, progress: progressC, context: contextC, device: deviceC, timeline: timelineC, message: messageC, halo: haloC
        })[v] ?? idleC;
    }

    Component { id: idleC; Idle {} }
    Component { id: peekC; IdlePeek {} }
    Component { id: osdC; Osd { info: win.shownData } }
    Component { id: wsC; Workspace { info: win.shownData } }
    Component { id: sysC; System { info: win.shownData } }
    Component { id: shotC; Screenshot { info: win.shownData } }
    Component { id: recC; Recording {} }
    Component { id: mediaCompactC; MediaCompact {} }
    Component { id: mediaExpandedC; MediaExpanded {} }
    Component { id: notifC; Notification { info: win.shownData } }
    Component { id: critC; Critical {} }
    Component { id: timerC; TimerView {} }
    Component { id: progressC; Progress { info: win.shownData } }
    Component { id: contextC; ContextView {} }
    Component { id: deviceC; Device { info: win.shownData } }
    Component { id: messageC; Message { info: win.shownData } }
    Component { id: timelineC; Timeline {} }
    Component { id: haloC; HaloCard { info: win.shownData } }

    // ── The body ──
    GlassSurface {
        id: body

        readonly property bool bodyExpanded: ["mediaExpanded", "notification", "critical", "screenshot", "context", "device", "timeline", "message", "halo"].includes(win.shown)
        readonly property int padX: bodyExpanded ? Theme.space.s4 : Theme.space.s4
        readonly property int padY: bodyExpanded ? Theme.space.s4 : 0
        readonly property real targetW: bodyExpanded
            // cards that say so (fits) are as wide as their content; the rest are full width
            ? (loader.item?.fits ? Math.max(260, Math.min(Theme.island.expandedWidth, Math.ceil(loader.item.implicitWidth) + 2 * padX)) : Theme.island.expandedWidth)
            : Math.min(win.shown === "idlePeek" ? Theme.island.expandedWidth : Theme.island.maxCompactWidth,      // the peek may use the expanded width
                       Math.max(Theme.island.idleMinWidth, (loader.item?.implicitWidth ?? 0) + 2 * padX))
        readonly property real targetH: bodyExpanded
            ? (loader.item?.implicitHeight ?? 0) + 2 * padY
            : Theme.island.height

        level: bodyExpanded ? "panel" : "chrome"
        flat: win.mergedLook && win.shown === "idle"
        radius: Math.min(height / 2, Theme.radius.island)
        anchors.horizontalCenter: parent.horizontalCenter
        transformOrigin: Item.Top
        y: Theme.edgeGap
        visible: !win.handedOff
        width: targetW
        height: targetH
        opacity: win.hidden ? 0 : 1
        scale: !Theme.reducedMotion && mouse.pressed ? 0.985 : 1
        transform: Scale { origin.x: body.width / 2; origin.y: body.height / 2; xScale: 1 - 0.1 * Reload.press; yScale: xScale }

        Behavior on width {
            enabled: !Theme.reducedMotion
            SpringAnimation { spring: Theme.motion.springStrength; damping: Theme.motion.springDamping; epsilon: 0.25 }
        }
        Behavior on height {
            enabled: !Theme.reducedMotion
            SpringAnimation { spring: Theme.motion.springStrength; damping: Theme.motion.springDamping; epsilon: 0.25 }
        }
        Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
        Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }

        // Hover is tracked by a passive handler: it keeps seeing the pointer
        // while it is over buttons inside the content.
        HoverHandler {
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: {
                if (win.owner) Island.pointerInside = hovered;
                if (hovered) { leaveTimer.stop(); enterTimer.restart(); timelineLeave.stop(); }
                else { enterTimer.stop(); leaveTimer.restart(); if (Island.timelineOpen) timelineLeave.restart(); }
            }
        }

        // Click layer sits UNDER the content so buttons inside win.
        MouseArea {
            id: mouse
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            onClicked: m => win.activate(m.button)
            // Scroll does ONE thing, chosen in Settings → Bar & Island:
            //   timeline (default)  scrub the Now timeline (the last hour)
            //   volume              volume; a sideways scroll opens the timeline
            // (while the timeline is open, any scroll scrubs it).
            // Modifier keys can't be used here: the island never
            // has keyboard focus, so Wayland doesn't tell it about Shift/Ctrl.
            // Touchpads send small deltas: they add up to one step per notch's
            // worth (120).
            property real acc: 0
            onWheel: w => {
                const sideways = Math.abs(w.angleDelta.x) > Math.abs(w.angleDelta.y);
                const d = sideways ? w.angleDelta.x : w.angleDelta.y;
                if ((Persist.data.islandScroll ?? "timeline") === "volume" && !Island.timelineOpen && !sideways) {
                    Audio.nudge(d > 0 ? 0.05 : -0.05);
                    return;
                }
                if (!win.owner) return;
                acc += d;
                if (Math.abs(acc) < 120) return;
                const steps = acc > 0 ? -1 : 1;          // up / left = back in time
                acc = 0;
                Island.scrub(steps);
            }
        }

        MediaGlow {
            anchors.fill: parent
            radius: body.radius
            active: win.shown === "mediaExpanded" && !win.hidden
        }

        Loader {
            id: loader
            anchors.centerIn: parent
            // Expanded content is laid out at its final width while the glass
            // catches up; glyphs never squeeze during the spring.
            width: item ? (body.bodyExpanded ? body.targetW - 2 * body.padX : item.implicitWidth) : 0
            height: item?.implicitHeight ?? 0
            sourceComponent: win.componentFor(win.shown)
        }

        focus: true
        Keys.onPressed: event => {
            if (Island.timelineOpen && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
                Island.scrub(event.key === Qt.Key_Left ? -1 : 1); event.accepted = true; return;
            }
            if (event.key === Qt.Key_Escape) Island.unpin();
            else if (event.key === Qt.Key_Space) Media.toggle();
            else if (event.key === Qt.Key_Right) Media.next();
            else if (event.key === Qt.Key_Left) Media.previous();
            else return;
            event.accepted = true;
        }
    }

    // Publish the focused island's shape for the overview morph
    Binding { when: win.isFocused; target: Island; property: "shapeWidth"; value: body.width }
    Binding { when: win.isFocused; target: Island; property: "shapeY"; value: body.y }

    // Opened by a click (pinned) or the timeline: a click anywhere else closes it,
    // as the sidebar does — an open island mustn't sit in your way
    // (a moment after it opens: the island has to hold the keyboard first, or
    // Hyprland drops the grab at once)
    readonly property bool wantsGrab: win.owner && (Island.pinned || Island.timelineOpen)
    property bool grabbing: false
    onWantsGrabChanged: { if (wantsGrab) grabSoon.restart(); else { grabSoon.stop(); grabbing = false; } }
    Timer { id: grabSoon; interval: 200; onTriggered: win.grabbing = win.wantsGrab }
    HyprlandFocusGrab {
        active: win.grabbing
        windows: [win]
        onCleared: { win.grabbing = false; Island.unpin(); Island.hovered = false; win.hoverIntent = false; }
    }

    // Hover intent — ignore the pointer passing over on its way somewhere else
    Timer { id: enterTimer; interval: 300; onTriggered: { win.hoverIntent = true; if (win.owner || Island.claim(win.monitor?.name ?? "")) Island.hovered = true; } }
    // Moving away closes the timeline (a moment's grace to come back)
    Timer { id: timelineLeave; interval: 900; onTriggered: if (Island.timelineOpen) Island.closeTimeline() }
    Timer { id: leaveTimer; interval: 250; onTriggered: { win.hoverIntent = false; if (win.owner) Island.hovered = false; } }

    function activate(button) {
        if (button === Qt.MiddleButton) { Media.toggle(); return; }
        if (button === Qt.RightButton && win.shown === "timer") { Countdown.stop(); return; }
        if (button === Qt.RightButton && win.shown === "recording") { Quickshell.execDetached([Theme.lumenRoot + "/scripts/screen-record.sh", "pause"]); return; }
        if (button === Qt.RightButton) {
            // Resting island → the tray drawer; otherwise dismiss what it shows
            if (["idle", "idlePeek"].includes(win.shown)) TrayState.toggle(win.screen?.name ?? "");
            else Island.dismiss();
            return;
        }
        switch (win.shown) {
        case "timer":
            Countdown.toggle();
            break;
        case "recording":
            Quickshell.execDetached([Theme.lumenRoot + "/scripts/screen-record.sh", "stop"]);
            break;
        case "screenshot":
            if (Island.info.path) Island.info.video ? DesktopTools.inspectScreenshot(Island.info.path) : Markup.open(Island.info.path);
            Island.dismiss();
            break;
        case "system":
            if (Island.info.path) Quickshell.execDetached(["xdg-open", Island.info.path]);
            Island.dismiss();
            break;
        case "notification":
            Island.info.activate?.();
            Island.dismiss();
            break;
        default:
            Island.togglePinned();
        }
    }
}

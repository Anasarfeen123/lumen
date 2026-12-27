// Wallpaper, drawn by the shell so changes cross-fade instead of cutting.
// Source of truth: ~/.local/state/lumen/wallpaper (one path), written by
// scripts/wallpaper.sh — the picker, keybinds and CLI all go through it.
//
// Two image layers: the new picture loads invisibly on top, and only once it
// has fully decoded does it open over the old one; then the layers swap
// roles. A slow decode never shows a blank frame.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.services

PanelWindow {
    id: win

    anchors { top: true; bottom: true; left: true; right: true }
    color: Theme.bg
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-wallpaper"
    WlrLayershell.layer: WlrLayer.Background
    mask: Region {}

    property string path: ""
    property bool frontIsA: true
    property bool carryOn: Reload.again      // the first picture is on screen already: no blank frame, no fade

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/lumen/wallpaper"
        watchChanges: true
        blockLoading: win.carryOn
        onFileChanged: reload()
        onLoaded: {
            const p = text().trim();
            if (p !== "" && p !== win.path) win.path = p;
        }
    }

    onPathChanged: {
        const back = frontIsA ? b : a;
        back.opacity = 0;
        back.source = path ? "file://" + path : "";
    }

    // Dimmed, blurred, and drifting a little with the workspaces, if you like (Settings → Wallpaper)
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property real blurred: Persist.data.wallpaperBlur ?? 0
    readonly property bool drifts: (Persist.data.wallpaperDrift ?? false) && !Theme.reducedMotion && !GameMode.on
    readonly property int spot: ((Math.max(1, monitor?.activeWorkspace?.id ?? 1) - 1) % 10)

    component Layer: Image {
        required property bool isA
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(win.screen.width * win.screen.devicePixelRatio, win.screen.height * win.screen.devicePixelRatio)
        asynchronous: !win.carryOn
        cache: false
        smooth: true
        opacity: 0
        // A new picture opens as a growing circle with a soft edge, settling from slightly
        // closer. The mask exists only while that runs; the first picture just fades in.
        property real grown: 1
        readonly property bool opening: grown < 1
        scale: 1 + (1 - grown) * 0.06
        layer.enabled: opening
        layer.effect: MultiEffect { maskEnabled: true; maskSource: hole; maskThresholdMin: 0.5; maskSpreadAtMin: 0.35 }
        NumberAnimation on grown { id: grow; running: false; from: 0; to: 1; duration: 900; easing.type: Easing.InOutCubic }
        Behavior on opacity { id: fades; NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }
        onStatusChanged: {
            const isBack = win.frontIsA ? !isA : isA;
            if (status === Image.Ready && isBack) {
                const over = (win.frontIsA ? a : b).status === Image.Ready && !Theme.reducedMotion;
                if (win.carryOn) { win.carryOn = false; fades.enabled = false; opacity = 1; fades.enabled = true; }
                else if (over) { fades.enabled = false; opacity = 1; fades.enabled = true; grow.restart(); }
                else opacity = 1;
                z = 1;
                (win.frontIsA ? a : b).z = 0;
                win.frontIsA = !win.frontIsA;
                release.restart();
            }
        }
    }

    Item {
        id: hole
        anchors.fill: parent
        visible: false
        layer.enabled: a.opening || b.opening
        Rectangle {
            readonly property real reach: Math.hypot(win.width, win.height) * 1.1
            anchors.centerIn: parent
            width: reach * Math.min(a.grown, b.grown); height: width; radius: width / 2
        }
    }
    Item {
        id: picture
        width: parent.width; height: parent.height
        scale: win.blurred > 0 ? 1.06 : win.drifts ? 1.04 : 1       // so no edge ever shows
        x: win.drifts ? (4.5 - win.spot) / 4.5 * win.width * 0.018 : 0
        Behavior on x { enabled: !win.carryOn; NumberAnimation { duration: 620; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        layer.enabled: win.blurred > 0
        layer.effect: MultiEffect { blurEnabled: true; blur: win.blurred; blurMax: 64; autoPaddingEnabled: false }
        Layer { id: a; isA: true }
        Layer { id: b; isA: false }
        // a moving one, over its own first frame
        Loader {
            id: film
            anchors.fill: parent
            z: 2
            active: Wallpapers.video !== ""
            source: active ? "VideoLayer.qml" : ""
            opacity: item?.seen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.large } }
            Binding { target: film.item; property: "path"; value: Wallpapers.video; when: film.item !== null }
            Binding { target: film.item; property: "moving"; value: win.watched; when: film.item !== null }
        }
        // one of Lumen's own that can move, over the picture it starts from
        Loader {
            id: alive
            anchors.fill: parent
            z: 2
            active: Wallpapers.live !== ""
            source: active ? "LiveLayer.qml" : ""
            opacity: item?.seen ? 1 : 0
            Behavior on opacity { enabled: alive.item?.seen ?? false; NumberAnimation { duration: Theme.motion.large } }
            Binding { target: alive.item; property: "name"; value: Wallpapers.live; when: alive.item !== null }
            Binding { target: alive.item; property: "source"; value: win.frontIsA ? a : b; when: alive.item !== null }
            Binding { target: alive.item; property: "moving"; value: win.watched && !win.covered; when: alive.item !== null }
        }
    }
    // tiled windows leave only the gaps between them to see it through
    readonly property bool covered: (monitor?.activeWorkspace?.toplevels?.values ?? []).some(t => t.lastIpcObject?.floating === false)
    // is anyone looking? Not under a fullscreen window, a game, the lock screen, or on battery unless you say so
    readonly property bool watched: !Lock.locked && !GameMode.on && !LowPower.saving && !(monitor?.activeWorkspace?.hasFullscreen ?? false) && !Theme.reducedMotion
                                    && (Battery.pluggedIn || !Battery.available || (Persist.data.wallpaperOnBattery ?? false))

    // After a reload: a soft ring of light leaves the island and crosses the screen once
    Shape {
        anchors.fill: parent
        z: 9
        visible: Reload.wave < 1
        opacity: Math.min(1, Reload.wave * 8) * (1 - Reload.wave)
        ShapePath {
            strokeWidth: -1
            PathRectangle { width: win.width; height: win.height }
            fillGradient: RadialGradient {
                centerX: win.width / 2; centerY: Theme.edgeGap + Theme.barHeight / 2
                focalX: centerX; focalY: centerY
                centerRadius: Math.max(1, Math.hypot(win.width / 2, win.height) * (0.05 + 1.1 * Reload.wave))
                GradientStop { position: 0.62; color: Theme.withAlpha(Theme.accent, 0) }
                GradientStop { position: 0.9; color: Theme.withAlpha(Theme.accent, 0.38) }
                GradientStop { position: 0.94; color: Theme.withAlpha(Theme.onMedia, 0.34) }
                GradientStop { position: 1; color: Theme.withAlpha(Theme.accent, 0) }
            }
        }
    }

    // Focus profiles dim the wallpaper a little, so windows come forward
    Rectangle {
        anchors.fill: parent
        color: "black"
        z: 10                                   // above both picture layers (they swap z 0/1)
        opacity: Math.max(Focus.dimWallpaper ? 0.32 : 0, Persist.data.wallpaperDim ?? 0)
        Behavior on opacity { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.large * 2 } }
    }

    // Free the old picture after the fade (a 4K image is ~30 MB decoded)
    Timer {
        id: release
        interval: 1000
        onTriggered: {
            const old = win.frontIsA ? b : a;
            old.opacity = 0;
            old.source = "";
        }
    }
}

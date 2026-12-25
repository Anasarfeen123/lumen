// Wallpaper, drawn by the shell so changes cross-fade instead of cutting.
// Source of truth: ~/.local/state/lumen/wallpaper (one path), written by
// scripts/wallpaper.sh — the picker, keybinds and CLI all go through it.
//
// Two image layers: the new picture loads invisibly on top, and only once it
// has fully decoded does it open over the old one; then the layers swap
// roles. A slow decode never shows a blank frame.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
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

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/lumen/wallpaper"
        watchChanges: true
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

    component Layer: Image {
        required property bool isA
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(win.width * win.screen.devicePixelRatio, win.height * win.screen.devicePixelRatio)
        asynchronous: true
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
                if (over) { fades.enabled = false; opacity = 1; fades.enabled = true; grow.restart(); }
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
    Layer { id: a; isA: true }
    Layer { id: b; isA: false }

    // Focus profiles dim the wallpaper a little, so windows come forward
    Rectangle {
        anchors.fill: parent
        color: "black"
        z: 10                                   // above both picture layers (they swap z 0/1)
        opacity: Focus.dimWallpaper ? 0.32 : 0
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

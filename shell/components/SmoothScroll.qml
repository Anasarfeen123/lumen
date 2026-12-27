// Scrolling that keeps up with your hand. Put one inside a Flickable or list:
//   touchpad   moves further than the fingers did, and glides on when they lift
//              off (Wayland never sends that glide; Qt just stops dead)
//   wheel      each notch adds to one smooth move, so quick turns go far
// Sliders and pickers under the pointer still get the wheel first.
import QtQuick
import qs.theme

WheelHandler {
    id: root
    property Flickable view: null
    property real gain: 1.7             // page pixels per touchpad pixel
    property real notch: 130            // page pixels per wheel click
    property real speed: 0              // px/s, while gliding
    property real goal: 0               // where the wheel is taking it
    property string mode: ""            // "" | "glide" | "wheel"
    property double last: 0

    target: null
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    readonly property real top: view ? view.originY : 0
    readonly property real end: view ? Math.max(top, top + view.contentHeight + view.topMargin + view.bottomMargin - view.height) : 0
    function clamp(y) { return Math.max(top, Math.min(end, y)); }
    function halt() { mode = ""; speed = 0; }

    onWheel: e => {
        if (!view || !view.interactive || end <= top) { e.accepted = false; return; }
        const now = Date.now(), px = e.pixelDelta.y, dt = Math.max(4, Math.min(80, now - last)) / 1000;
        if (px !== 0) {
            const by = -px * gain;
            // the hand's speed, evened out; a pause or a turn starts it over
            speed = now - last > 90 || by * speed < 0 ? by / Math.max(dt, 0.012) : speed * 0.6 + (by / dt) * 0.4;
            mode = "";
            view.contentY = clamp(view.contentY + by);
            lift.restart();
        } else if (e.angleDelta.y !== 0) {
            const step = -e.angleDelta.y / 120 * notch;
            goal = clamp((mode === "wheel" && (goal - view.contentY) * step > 0 ? goal : view.contentY) + step);
            if (Theme.reducedMotion) view.contentY = goal; else mode = "wheel";
        }
        last = now;
        e.accepted = true;
    }

    // No event for a moment: the fingers are off
    property Timer lift: Timer {
        interval: 32
        onTriggered: {
            root.speed = Math.max(-5200, Math.min(5200, root.speed));
            if (Math.abs(root.speed) > 90 && !Theme.reducedMotion) root.mode = "glide"; else root.halt();
        }
    }
    property FrameAnimation run: FrameAnimation {
        running: root.mode !== ""
        onTriggered: {
            const v = root.view, dt = Math.min(0.05, frameTime);
            if (!v || v.dragging) { root.halt(); return; }
            if (root.mode === "glide") {
                const y = root.clamp(v.contentY + root.speed * dt);
                root.speed *= Math.exp(-dt * 3.6);
                if (y === v.contentY || Math.abs(root.speed) < 25) root.halt();
                v.contentY = y;
            } else {
                const left = root.goal - v.contentY;
                if (Math.abs(left) < 0.7) { v.contentY = root.goal; root.halt(); }
                else v.contentY += left * (1 - Math.exp(-dt * 17));
            }
        }
    }
}

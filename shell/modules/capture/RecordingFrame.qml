// A thin frame round the area being recorded. It sits just outside, so it isn't in the video.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property rect area: Capture.recorded
    readonly property bool showing: Island.recording && Capture.recordingWanted && area.width > 0
                                    && area.x + area.width / 2 >= screen.x && area.x + area.width / 2 < screen.x + screen.width
                                    && area.y + area.height / 2 >= screen.y && area.y + area.height / 2 < screen.y + screen.height
    visible: showing
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-recording"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region {}
    Rectangle {
        x: win.area.x - win.screen.x - 5; y: win.area.y - win.screen.y - 5
        width: win.area.width + 10; height: win.area.height + 10
        radius: 5; color: "transparent"
        border.width: 2; border.color: Island.recordingPaused ? Theme.textMuted : Theme.error
        Behavior on border.color { ColorAnimation { duration: Theme.motion.normal } }
    }
}

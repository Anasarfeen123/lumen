// Workspaces on this monitor that are in use, the current one, and one empty
// "New" tile to drop windows onto.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme
import qs.services

Row {
    id: root
    required property var monitor           // HyprlandMonitor
    required property real maxWidth
    property int selectedIndex: -1
    signal done()

    spacing: Theme.space.s4

    readonly property int activeId: monitor?.activeWorkspace?.id ?? 1
    readonly property var ids: {
        const s = new Set(Hyprland.workspaces.values
            .filter(w => w.id > 0 && w.monitor?.name === monitor?.name && (w.toplevels?.values?.length ?? 0) > 0)
            .map(w => w.id));
        s.add(activeId);
        const list = [...s].sort((a, b) => a - b);
        // a "New" tile — unless you're already on an empty one (two identical
        // empty previews side by side)
        if (activeEmpty) return list;
        let next = 1;
        while (s.has(next)) next++;
        if (next <= 10) list.push(next);
        return list;
    }
    readonly property bool activeEmpty: (monitor?.activeWorkspace?.toplevels?.values?.length ?? 0) === 0
    readonly property int newId: activeEmpty ? -1 : ids[ids.length - 1]
    // few workspaces: larger previews you can actually read; many: they share the width
    readonly property real tileWidth: Math.min(ids.length <= 3 ? 440 : ids.length <= 5 ? 340 : 300, (maxWidth - spacing * (ids.length - 1)) / Math.max(1, ids.length))

    // Opening: the previews rise into place one after another. A workspace that fills up or empties
    // while it's open makes room rather than jumping.
    property real unfold: 1
    onVisibleChanged: if (visible && !Theme.reducedMotion) unroll.restart()
    NumberAnimation { id: unroll; target: root; property: "unfold"; from: 0; to: 1; duration: Math.round(Theme.motion.large * 1.4); easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveSpring }
    move: Transition { enabled: !Theme.reducedMotion && root.unfold === 1; NumberAnimation { property: "x"; duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }

    function step(d) {
        if (selectedIndex < 0) selectedIndex = ids.indexOf(activeId);
        selectedIndex = Math.max(0, Math.min(ids.length - 1, selectedIndex + d));
    }
    function activateSelected() {
        if (selectedIndex < 0) return false;
        Hypr.workspace(ids[selectedIndex]);
        return true;
    }

    // Current wallpaper, shown behind each miniature
    FileView {
        id: wp
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lumen/wallpaper"
    }

    Repeater {
        model: root.ids
        delegate: WorkspaceTile {
            required property int modelData
            required property int index
            transform: Translate { y: (1 - root.unfold) * (14 + index * 14) }
            wsId: modelData
            monitor: root.monitor
            tileWidth: root.tileWidth
            wallpaper: wp.loaded ? wp.text().trim() : ""
            current: modelData === root.activeId
            selected: index === root.selectedIndex
            isNew: modelData === root.newId && !(Hyprland.workspaces.values.some(w => w.id === modelData && (w.toplevels?.values?.length ?? 0) > 0)) && modelData !== root.activeId
            onDone: root.done()
        }
    }
}

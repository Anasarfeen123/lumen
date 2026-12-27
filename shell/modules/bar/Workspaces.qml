// Workspace indicator: one accent capsule for the active workspace that glides
// between slots (motion-large, emphasized) — DESIGN.md §7.
//   empty: faint dot · occupied: its main app's icon (a dot with "Icons" off,
//   Settings → Bar & Island) · active: the accent capsule, softly glowing
// Click a slot to switch; right-click for its menu (what is open there, moving
// windows in and out); scroll anywhere on the pill to step through.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

GlassSurface {
    id: root
    required property var screen
    property var peek: null             // hover an occupied dot → Peek its windows
    property var barWindow: null

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property int activeId: monitor?.activeWorkspace?.id ?? 1
    readonly property var workspaces: Hyprland.workspaces.values.filter(
        ws => ws.id > 0 && ws.monitor?.name === monitor?.name)
    readonly property var occupied: {
        const set = {};
        for (const ws of workspaces)
            if ((ws.toplevels?.values?.length ?? 0) > 0) set[ws.id] = true;
        return set;
    }
    // The ones in use and one empty after them to go to; never fewer than three.
    readonly property int highest: Math.max(activeId, ...Object.keys(occupied).map(Number))
    readonly property int count: Math.max(3, activeId, Math.min(10, highest + (occupied[highest] ? 1 : 0)))

    readonly property bool icons: Persist.data.workspaceIcons ?? true
    readonly property int slot: icons ? 28 : 22           // slot pitch
    // the app that best stands for a workspace: the window you're in, else its first
    function appOf(wsId) {
        const ws = workspaces.find(w => w.id === wsId);
        const all = ws?.toplevels?.values ?? [], cur = Hyprland.activeToplevel;
        const t = all.includes(cur) ? cur : all[0];
        const cls = t?.lastIpcObject?.class ?? t?.wayland?.appId ?? "";
        return cls ? Apps.entryFor(cls) : null;
    }
    readonly property int pad: Theme.space.s3

    implicitWidth: pad * 2 + count * slot
    implicitHeight: Theme.barHeight
    Behavior on implicitWidth { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }

    // Active capsule — sits under the dots and travels to the active slot.
    // Its two edges move at different speeds: the leading edge darts ahead
    // (motion-normal), the trailing edge follows (motion-large), so the capsule
    // stretches toward where you're going and settles back — motion that says
    // "you moved right/left", not just "something changed" (DESIGN.md §7).
    Rectangle {
        id: capsule
        readonly property int index: root.activeId - 1
        readonly property real baseWidth: root.slot + 8
        property bool movingRight: true
        property real edgeL: 0
        property real edgeR: 0

        function targetLeft(i) { return root.pad + i * root.slot + (root.slot - baseWidth) / 2; }
        function place(animated) {
            leftAnim.enabled = rightAnim.enabled = animated && !Theme.reducedMotion;
            // Compute from the target, never read edgeL back: it is animated,
            // so reading it mid-flight returns the old position.
            const l = targetLeft(index);
            edgeL = l;
            edgeR = l + baseWidth;
        }
        property int previous: -1
        onIndexChanged: {
            movingRight = index > previous;
            previous = index;
            place(true);
        }
        Component.onCompleted: { previous = index; place(false); }

        x: edgeL
        width: edgeR - edgeL
        height: root.icons && root.occupied[root.activeId] ? 22 : 10
        radius: height / 2
        color: root.icons && root.occupied[root.activeId] ? Theme.withAlpha(Theme.accent, 0.32) : Theme.accent
        border.width: root.icons && root.occupied[root.activeId] ? 1 : 0
        border.color: Theme.withAlpha(Theme.accent, 0.7)
        y: (root.height - height) / 2
        Behavior on height { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        layer.enabled: !Theme.reducedMotion
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Theme.accent; shadowBlur: 0.6; shadowOpacity: 0.25; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }
        visible: root.activeId >= 1 && root.activeId <= root.count

        Behavior on edgeL {
            id: leftAnim
            NumberAnimation {
                duration: capsule.movingRight ? Theme.motion.large : Theme.motion.normal
                easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized
            }
        }
        Behavior on edgeR {
            id: rightAnim
            NumberAnimation {
                duration: capsule.movingRight ? Theme.motion.normal : Theme.motion.large
                easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized
            }
        }
    }

    Row {
        x: root.pad
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            model: root.count
            delegate: MouseArea {
                id: cell
                required property int index
                readonly property int wsId: index + 1
                readonly property bool isActive: wsId === root.activeId
                readonly property bool isOccupied: root.occupied[wsId] === true

                width: root.slot
                height: Theme.barHeight
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                // Right-click: this workspace's menu · middle-click: send the
                // window you're in to this workspace (you stay where you are)
                onClicked: m => {
                    if (m.button === Qt.RightButton) { root.peek?.leave(); menu.openFor(wsId, mapToItem(root.barWindow.contentItem, 0, 0).x); }
                    else if (m.button === Qt.MiddleButton) {
                        const a = Hyprland.activeToplevel?.lastIpcObject?.address;
                        if (a && wsId !== root.activeId) { Hypr.moveToWorkspace(a, wsId, false); Island.system("move_item", "Moved to workspace " + wsId, Hyprland.activeToplevel?.title ?? ""); }
                    } else Hypr.workspace(wsId);
                }
                onContainsMouseChanged: {
                    if (!root.peek) return;
                    const ws = root.workspaces.find(w => w.id === wsId);
                    const list = ws?.toplevels?.values ?? [];
                    if (containsMouse && list.length && !isActive && !menu.shown)
                        root.peek.peek(list, "Workspace " + wsId, mapToItem(root.barWindow.contentItem, width / 2, 0).x);
                    else root.peek.leave();
                }

                // a window there is asking for you
                readonly property bool calling: !isActive && (root.workspaces.find(w => w.id === wsId)?.urgent ?? false)
                Rectangle {
                    visible: cell.calling
                    anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: 8; verticalCenter: parent.verticalCenter; verticalCenterOffset: -8 }
                    width: 7; height: 7; radius: height / 2; z: 1
                    color: Theme.warning
                    SequentialAnimation on scale {
                        running: cell.calling && !Theme.reducedMotion; loops: 4; alwaysRunToEnd: true
                        NumberAnimation { to: 1.4; duration: 260; easing.type: Easing.OutQuad } NumberAnimation { to: 1; duration: 420; easing.type: Easing.InOutQuad }
                    }
                }
                readonly property var entry: root.icons && cell.isOccupied ? root.appOf(cell.wsId) : null
                IconImage {
                    anchors.centerIn: parent
                    visible: !!cell.entry
                    implicitSize: cell.isActive ? 16 : cell.containsMouse ? 17 : 14
                    source: cell.entry ? Apps.iconFor(cell.entry) : ""
                    opacity: cell.isActive || cell.containsMouse ? 1 : 0.62
                    asynchronous: false
                    scale: cell.pressed ? 0.86 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
                    Behavior on implicitSize { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                    Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                }
                Rectangle {
                    anchors.centerIn: parent
                    visible: !cell.entry
                    property real d: cell.isActive ? 0 : cell.containsMouse ? 9 : cell.isOccupied ? 7 : 5
                    width: d
                    height: d
                    radius: d / 2
                    color: cell.isOccupied || cell.containsMouse ? Theme.textSecondary : Theme.textMuted
                    opacity: cell.isOccupied || cell.containsMouse ? 1 : 0.55
                    Behavior on d { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                    Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                }
            }
        }
    }

    // ── A workspace's menu ──
    LumenPopup {
        id: menu
        property int ws: 1
        readonly property bool here: ws === root.activeId
        readonly property var there: windowsOn(ws)
        readonly property var mine: Hyprland.activeToplevel?.lastIpcObject ?? null
        returnFocus: root
        motionOrigin: Item.TopLeft
        anchor.window: root.barWindow
        anchor.rect.y: Theme.edgeGap + Theme.barHeight + Theme.space.s2 - margin
        contentWidth: 300
        contentHeight: list.implicitHeight + Theme.space.s2 * 2
        function openFor(id, x) {
            if (shown && ws === id) { close(); return; }
            ws = id;
            anchor.rect.x = Math.max(Theme.edgeGap, x) - margin;
            open();
        }
        function act(fn) { fn(); close(); }
        function windowsOn(id) { return (root.workspaces.find(w => w.id === id)?.toplevels?.values ?? []).map(t => t.lastIpcObject).filter(w => w?.address); }
        function send(list_, to) { for (const w of list_) Hypr.moveToWorkspace(w.address, to, false); }

        Column {
            id: list
            x: Theme.space.s2; y: Theme.space.s2
            width: parent.width - Theme.space.s2 * 2
            LText { leftPadding: Theme.space.s2; topPadding: Theme.space.s1; bottomPadding: Theme.space.s2; role: "caption"; color: Theme.textMuted
                    text: "Workspace " + menu.ws + (menu.there.length ? "" : " · empty") }
            Repeater {
                model: menu.there.slice(0, 8)
                MenuRow {
                    required property var modelData
                    readonly property var app: Apps.entryFor(modelData.class ?? "")
                    image: app ? Apps.iconFor(app) : Quickshell.iconPath("application-x-executable")
                    label: modelData.title || app?.name || modelData.class
                    checked: menu.mine?.address === modelData.address
                    action: "close"
                    onClicked: menu.act(() => Hypr.focusWindow(modelData.address))
                    onActed: Hypr.closeWindow(modelData.address)
                }
            }
            Rectangle { visible: menu.there.length > 0; width: parent.width; height: 1; color: Theme.border }
            MenuRow { visible: !menu.here && !!menu.mine?.address; icon: "move_item"; label: "Send this window there"; keys: "Middle-click"
                      onClicked: menu.act(() => menu.send([menu.mine], menu.ws)) }
            MenuRow { visible: !menu.here && menu.there.length > 0; icon: "download"; label: "Bring its windows here"
                      onClicked: menu.act(() => menu.send(menu.there, root.activeId)) }
            MenuRow { visible: !menu.here && menu.windowsOn(root.activeId).length > 0; icon: "swap_horiz"; label: menu.there.length ? "Swap with this one" : "Move everything there"
                      onClicked: menu.act(() => { const a = menu.windowsOn(root.activeId), b = menu.there.slice(), to = menu.ws, from = root.activeId; menu.send(a, to); menu.send(b, from); }) }
            MenuRow { visible: menu.here; icon: "add"; label: "Open an app here"; onClicked: menu.act(() => Overview.show()) }
            MenuRow { visible: menu.there.length > 1; icon: "close"; danger: true; label: "Close all " + menu.there.length + " windows"
                      onClicked: menu.act(() => menu.there.slice().forEach(w => Hypr.closeWindow(w.address))) }
        }
    }

    ScrollSteps { id: wsSteps; onStep: dir => Hypr.workspace(dir > 0 ? "r-1" : "r+1") }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => wsSteps.feed(event.angleDelta.y)
    }
}

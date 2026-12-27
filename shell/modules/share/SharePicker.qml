// What to share, when an app asks (services/ShareScreen.qml): a screen, one workspace, one window or
// an area. Arrows choose · Tab the next kind · Enter or a double click shares · Esc says no.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool showing: ShareScreen.open && (Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? ""))
    visible: panel.retained
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-share"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property var ask: ({})                   // kept while it fades out
    property string kind: "screen"
    property int index: 0
    property bool keep: false
    readonly property var kinds: [{ id: "screen", label: "Screen" }]
        .concat((ask.workspaces ?? []).length ? [{ id: "workspace", label: "Workspace" }] : [])
        .concat((ask.windows ?? []).length ? [{ id: "window", label: "Window" }] : [])
        .concat(ask.area ? [{ id: "area", label: "Area" }] : [])
    onShowingChanged: if (showing) start()
    Component.onCompleted: if (showing) start()
    function start() {
        Hyprland.refreshToplevels();
        ask = ShareScreen.ask; keep = ask.remember === true; pick("screen");
        Qt.callLater(() => panel.forceActiveFocus());
    }
    function pick(k) { kind = k; index = 0; flick.contentY = 0; }

    // Lumen's overlay workspaces by what they are
    function placeName(n) {
        const own = { "special:term": "Terminal", "special:music": "Music", "special:whatsapp": "WhatsApp", "special:scratch": "Scratchpad", "special:minimized": "Tucked away" };
        return own[n] ?? (/^\d+$/.test(n) ? "Workspace " + n : n.replace(/^special:/, ""));
    }
    function on(name) { return Hyprland.toplevels.values.filter(t => t.workspace?.name === name && !(t.lastIpcObject?.hidden ?? false)); }
    function monitorOf(name) { return Hyprland.monitors.values.find(m => m.name === name) ?? monitor; }
    readonly property var cards: {
        if (kind === "screen")
            return (ask.screens ?? []).map(s => ({ what: "screen:" + s.name, title: s.name === "eDP-1" ? "Laptop screen" : s.name, detail: s.width + " × " + s.height,
                                                   place: monitorOf(s.name)?.activeWorkspace?.name ?? "", monitor: monitorOf(s.name) }));
        if (kind === "workspace")
            return (ask.workspaces ?? []).map(w => {
                const apps = on(w.name).map(t => Apps.entryFor(t.lastIpcObject?.class ?? "")?.name ?? t.title).filter((a, i, all) => a && all.indexOf(a) === i);
                return { what: "workspace-id:" + w.id, title: placeName(w.name), detail: apps.length ? apps.join(", ") : "Empty", place: w.name, monitor: monitorOf(w.screens[0] ?? "") };
            }).sort((a, b) => (Number(a.place) || 99) - (Number(b.place) || 99));
        if (kind === "window")
            return (ask.windows ?? []).map(w => {
                const t = Hyprland.toplevels.values.find(t => t.address === w.address) ?? null;
                return { what: "window:" + w.id, title: w.title || w.cls, detail: Apps.entryFor(w.cls)?.name ?? w.cls, cls: w.cls, window: t };
            });
        return [];
    }
    readonly property bool ready: kind === "area" || cards.length > 0
    function share() { if (ready) ShareScreen.choose(kind === "area" ? "area" : cards[index].what, keep); }

    Rectangle {
        anchors.fill: parent
        color: Theme.withAlpha(Theme.scrim, 0.4)
        opacity: win.showing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
        MouseArea { anchors.fill: parent; onClicked: ShareScreen.cancel() }
    }

    MotionSurface {
        id: panel
        shown: win.showing
        level: "panel"
        radius: Theme.radius.lg
        anchors.centerIn: parent
        width: Math.min(win.width - 48, 868)
        // as many rows as the fullest kind has, up to two: it doesn't jump between kinds
        readonly property int rows: Math.min(2, Math.ceil(Math.max(1, (win.ask.screens ?? []).length, (win.ask.workspaces ?? []).length, (win.ask.windows ?? []).length) / cols))
        height: Math.min(win.height - 120, 184 + rows * (flick.cardH + Theme.space.s3))
        motionOrigin: Item.Center
        focus: win.showing
        MouseArea { anchors.fill: parent }

        readonly property int cols: 3
        Keys.onPressed: e => {
            const n = win.cards.length, step = { [Qt.Key_Right]: 1, [Qt.Key_Left]: -1, [Qt.Key_Down]: cols, [Qt.Key_Up]: -cols }[e.key];
            if (e.key === Qt.Key_Escape) ShareScreen.cancel();
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.share();
            else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                const at = win.kinds.findIndex(k => k.id === win.kind), all = win.kinds.length;
                win.pick(win.kinds[(at + (e.key === Qt.Key_Tab ? 1 : all - 1)) % all].id);
            }
            else if (step && win.index + step >= 0 && win.index + step < n) { win.index += step; flick.reveal(); }
            else return;
            e.accepted = true;
        }

        LText { id: head; x: Theme.space.s5; y: Theme.space.s5; role: "title"; text: "Share your screen" }
        SectionTabs { id: tabs; x: Theme.space.s5 - Theme.space.s3; anchors { top: head.bottom; topMargin: Theme.space.s2 } tabs: win.kinds; current: win.kind; onPicked: id => { win.pick(id); panel.forceActiveFocus(); } }

        Flickable {
            id: flick
            anchors { left: parent.left; right: parent.right; top: tabs.bottom; bottom: foot.top; leftMargin: Theme.space.s5; rightMargin: Theme.space.s5; topMargin: Theme.space.s3; bottomMargin: Theme.space.s3 }
            contentHeight: grid.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            readonly property real cardW: (width - Theme.space.s3 * (panel.cols - 1)) / panel.cols
            readonly property real cardH: Math.round(cardW * 0.5625) + 48
            function reveal() {
                const y = Math.floor(win.index / panel.cols) * (cardH + Theme.space.s3);
                contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), y < contentY ? y : Math.max(contentY, y + cardH - height)));
            }
            Grid {
                id: grid
                columns: panel.cols
                spacing: Theme.space.s3
                Repeater {
                    model: win.cards
                    HoverTarget {
                        id: card
                        required property var modelData
                        required property int index
                        readonly property bool on: win.index === index
                        width: flick.cardW; height: flick.cardH
                        radius: Theme.radius.md
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: modelData.title
                        onClicked: { win.index = index; panel.forceActiveFocus(); }
                        onDoubleClicked: { win.index = index; win.share(); }

                        ClippingRectangle {
                            id: pane
                            width: parent.width; height: parent.height - 48
                            radius: Theme.radius.md
                            color: Theme.surfaceElevated
                            readonly property real per: card.modelData.monitor ? width / (card.modelData.monitor.width / card.modelData.monitor.scale) : 1
                            Image {
                                anchors.fill: parent
                                visible: win.kind !== "window"
                                source: visible && Wallpapers.current ? "file://" + Wallpapers.current : ""
                                sourceSize: Qt.size(pane.width, pane.height)
                                fillMode: Image.PreserveAspectCrop; asynchronous: true; opacity: 0.55
                            }
                            // a workspace: its windows where they are
                            Repeater {
                                model: win.kind === "window" ? [] : win.on(card.modelData.place).slice().sort((a, b) => (a.lastIpcObject?.floating ? 1 : 0) - (b.lastIpcObject?.floating ? 1 : 0))
                                ClippingRectangle {
                                    id: small
                                    required property var modelData
                                    readonly property var ipc: modelData.lastIpcObject ?? ({})
                                    x: ((ipc.at?.[0] ?? 0) - (card.modelData.monitor?.x ?? 0)) * pane.per
                                    y: ((ipc.at?.[1] ?? 0) - (card.modelData.monitor?.y ?? 0)) * pane.per
                                    width: Math.max(8, (ipc.size?.[0] ?? 0) * pane.per); height: Math.max(8, (ipc.size?.[1] ?? 0) * pane.per)
                                    radius: Theme.radius.xs; color: Theme.surface
                                    Still { of: small.modelData }
                                }
                            }
                            Still { visible: win.kind === "window"; of: win.kind === "window" ? card.modelData.window : null }
                        }
                        Rectangle { anchors.fill: pane; radius: pane.radius; color: "transparent"; border.width: card.on ? 2 : 1; border.color: card.on ? Theme.accent : Theme.border }
                        Row {
                            anchors { left: parent.left; right: parent.right; top: pane.bottom; leftMargin: Theme.space.s2; rightMargin: Theme.space.s2 }
                            height: 48; spacing: Theme.space.s2
                            IconImage {
                                id: icon
                                visible: win.kind === "window"
                                implicitSize: 20; anchors.verticalCenter: parent.verticalCenter
                                source: { const e = visible ? Apps.entryFor(card.modelData.cls) : null; return e ? Apps.iconFor(e) : ""; }
                            }
                            Column {
                                width: parent.width - (icon.visible ? icon.width + parent.spacing : 0); anchors.verticalCenter: parent.verticalCenter
                                LText { width: parent.width; elide: Text.ElideRight; role: card.on ? "bodyStrong" : "body"; text: card.modelData.title }
                                LText { width: parent.width; elide: Text.ElideRight; role: "caption"; color: Theme.textMuted; text: card.modelData.detail }
                            }
                        }
                    }
                }
            }
        }
        Column {
            visible: win.kind === "area"
            anchors.centerIn: flick
            spacing: Theme.space.s2
            LIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: "crop_free"; size: 40; color: Theme.textMuted }
            LText { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textSecondary; text: "Drag over the part to share next" }
        }

        Item {
            id: foot
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.space.s5 }
            height: 36
            Row {
                anchors.verticalCenter: parent.verticalCenter; spacing: Theme.space.s3
                LSwitch { id: again; anchors.verticalCenter: parent.verticalCenter; checked: win.keep; onToggled: win.keep = !win.keep; Accessible.name: "Don't ask this app again" }
                LText { anchors.verticalCenter: parent.verticalCenter; color: Theme.textSecondary; text: "Don't ask this app again" }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: Theme.space.s2
                Pill { label: "Cancel"; onClicked: ShareScreen.cancel() }
                Pill { label: win.kind === "area" ? "Choose the area" : "Share"; primary: true; enabled: win.ready; onClicked: win.share() }
            }
        }
    }

    // One frame of a window; an app that is locked shows its lock instead
    component Still: Item {
        id: still
        property var of: null
        readonly property bool shut: !!of && AppLock.shut(of)
        anchors.fill: parent
        ScreencopyView { anchors.centerIn: parent; captureSource: win.showing && still.visible && still.of && !still.shut ? still.of.wayland : null; live: false; constraintSize: Qt.size(still.width, still.height) }
        LIcon { visible: still.shut; anchors.centerIn: parent; icon: "lock"; size: 20; color: Theme.textMuted }
    }
    component Pill: HoverTarget {
        id: pill
        property string label: ""
        property bool primary: false
        width: words.implicitWidth + Theme.space.s4 * 2; height: 36
        opacity: enabled ? 1 : 0.5
        activeFocusOnTab: false
        Accessible.role: Accessible.Button
        Accessible.name: label
        Rectangle { anchors.fill: parent; radius: height / 2; color: pill.primary ? Theme.accent : "transparent"; border.width: pill.primary ? 0 : 1; border.color: Theme.border }
        LText { id: words; anchors.centerIn: parent; role: pill.primary ? "bodyStrong" : "body"; color: pill.primary ? Theme.accentInk : Theme.text; text: pill.label }
    }
}

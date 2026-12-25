// The focused app in the bar — its icon and name (and the window title),
// like a menu bar. Click it, or press Super+Alt+Enter, for a frosted menu of
// window actions. Esc or clicking elsewhere closes it.
//
// Visible only while the bar is merged (windows are open) and only on the
// monitor that owns the focused window.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    required property var barWindow
    required property var monitor
    property bool shown: false
    property bool named: false          // name only: its icon is in the window strip beside it

    readonly property var focused: Hyprland.activeToplevel
    readonly property var ipc: focused?.lastIpcObject ?? ({})
    readonly property bool onThisMonitor: (focused?.monitor?.name ?? "") === (monitor?.name ?? "")
    // A new window has no class for a moment; looking up "" matches some random app
    readonly property string cls: ipc.class || focused?.wayland?.appId || ""
    // Lumen's own apps (Settings, Notes, Monitor) are Quickshell windows: name them from their title
    readonly property bool lumenApp: cls === "org.quickshell"
    readonly property string lumenName: { const t = ipc.title || focused?.title || ""; return /^Lumen /.test(t) ? t : / — Notes$/.test(t) ? "Lumen Notes" : "Lumen"; }
    readonly property var entry: lumenApp || cls === "" ? null : DesktopEntries.heuristicLookup(cls)
    readonly property string appName: lumenApp ? lumenName : (entry?.name || cls)
    readonly property string address: ipc.address ?? (focused ? "0x" + focused.address : "")
    readonly property bool active: shown && onThisMonitor && appName !== ""

    // It fades (and drifts a few pixels) rather than collapsing: a shrinking width
    // squeezed and clipped the name ("kitty" → "W") as the bar closed
    implicitWidth: appName !== "" ? row.implicitWidth + Theme.space.s3 * 2 : 0
    implicitHeight: Theme.barHeight
    opacity: active ? 1 : 0
    visible: opacity > 0
    clip: true
    transform: Translate { x: root.active ? 0 : -6; Behavior on x { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } } }
    Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }

    HoverTarget {
        id: button
        anchors { fill: parent; topMargin: 4; bottomMargin: 4 }
        radius: Theme.radius.sm
        highlighted: menu.shown
        onClicked: menu.shown ? menu.close() : menu.open()
        // scroll: this app's volume
        ScrollSteps { id: appVolume; onStep: dir => Audio.nudgeApp(Audio.groupFor(root.cls, root.appName, root.ipc.pid), dir * 0.05, root.appName) }
        onWheel: w => appVolume.feed(w.angleDelta.y)

        Row {
            id: row
            anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
            spacing: Theme.space.s2
            IconImage {
                visible: !root.lumenApp && !root.named
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 18
                source: root.entry ? Apps.iconFor(root.entry) : Quickshell.iconPath("application-x-executable")
            }
            LumenLogo { visible: root.lumenApp && !root.named; size: 18; anchors.verticalCenter: parent.verticalCenter }
            LText {
                id: appLabel
                role: "bar"
                anchors.verticalCenter: parent.verticalCenter
                text: root.appName
                color: Theme.text
                width: Math.min(appMetrics.advanceWidth, 144)
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
            TextMetrics { id: appMetrics; font: appLabel.font; text: appLabel.text }
            TextMetrics { id: titleMetrics; font: windowTitle.font; text: windowTitle.text }
            // the window title: tucked away, sliding out while you hover (the bar
            // stays calm; the menu shows it too)
            LText {
                id: windowTitle
                anchors.verticalCenter: parent.verticalCenter
                visible: width > 1 && text !== "" && text !== root.appName
                width: button.containsMouse || menu.shown ? Math.min(titleMetrics.advanceWidth, 160) : 0
                opacity: width > 20 ? 1 : 0
                clip: true
                Behavior on width { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                elide: Text.ElideRight
                role: "body"
                color: Theme.textMuted
                text: root.ipc.title ?? ""
            }
            LIcon {
                anchors.verticalCenter: parent.verticalCenter
                opacity: button.containsMouse || menu.shown ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                icon: "expand_more"
                size: 16
                color: Theme.textMuted
                rotation: menu.shown ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
            }
        }
    }

    Connections {
        target: AppMenuState
        function onToggleRequested() { if (root.active) { menu.shown ? menu.close() : menu.open(); } }
    }

    // ── The menu ──
    LumenPopup {
        returnFocus: button
        motionOrigin: Item.TopLeft
        id: menu
        anchor.window: root.barWindow
        anchor.rect.x: root.mapToItem(root.barWindow.contentItem, 0, 0).x - margin
        anchor.rect.y: Theme.edgeGap + Theme.barHeight + Theme.space.s2 - margin
        contentWidth: 300
        contentHeight: body.implicitHeight + Theme.space.s2 * 2

        function act(fn) { fn(); close(); }

        Item {
            anchors.fill: parent

            Column {
                id: body
                x: Theme.space.s2; y: Theme.space.s2
                width: parent.width - Theme.space.s2 * 2

                // Header: which window this is about
                Item {
                    width: parent.width
                    height: 52
                    IconImage {
                        id: bigIcon
                        anchors { left: parent.left; leftMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                        implicitSize: 32
                        opacity: root.lumenApp ? 0 : 1
                        source: root.entry ? Apps.iconFor(root.entry) : Quickshell.iconPath("application-x-executable")
                    }
                    LumenLogo { visible: root.lumenApp; size: 32; anchors.centerIn: bigIcon }
                    Column {
                        anchors { left: bigIcon.right; leftMargin: Theme.space.s3; right: parent.right; verticalCenter: parent.verticalCenter }
                        LText { width: parent.width; role: "heading"; text: root.appName; elide: Text.ElideRight }
                        LText { width: parent.width; role: "caption"; color: Theme.textMuted; text: root.ipc.title ?? ""; elide: Text.ElideRight }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.border }

                component Item_: HoverTarget {
                    id: it
                    property string icon: ""
                    property string label: ""
                    property string keys: ""
                    property bool checked: false
                    property bool danger: false
                    width: body.width
                    height: 34
                    radius: Theme.radius.sm
                    LIcon { id: ic; anchors { left: parent.left; leftMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                            icon: it.checked ? "check" : it.icon; size: 18; color: it.danger ? Theme.error : it.checked ? Theme.accent : Theme.textSecondary }
                    LText { anchors { left: ic.right; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                            text: it.label; color: it.danger ? Theme.error : Theme.text }
                    LText { anchors { right: parent.right; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                            role: "caption"; color: Theme.textMuted; text: it.keys }
                }

                Item_ {
                    visible: !!root.entry
                    icon: "open_in_new"; label: "New window"
                    onClicked: { Apps.launch(root.entry); menu.close(); }
                }
                Item_ { icon: "picture_in_picture"; label: "Float"; keys: "Super+Alt+Space"; checked: root.ipc.floating === true
                        onClicked: menu.act(() => Hypr.toggleFloat(root.address)) }
                Item_ { icon: "fit_screen"; label: "Maximise"; keys: "Super+D"; checked: root.ipc.fullscreen === 1
                        onClicked: menu.act(() => Hypr.fullscreen("maximized")) }
                Item_ { icon: "fullscreen"; label: "Fullscreen"; keys: "Super+F"; checked: root.ipc.fullscreen === 2
                        onClicked: menu.act(() => Hypr.fullscreen("fullscreen")) }
                Item_ { icon: "push_pin"; label: "Keep on all workspaces"; keys: "Super+P"; checked: root.ipc.pinned === true
                        onClicked: menu.act(() => Hypr.pin(root.address)) }

                // Move to workspace
                Item {
                    width: parent.width
                    height: 40
                    LText { anchors { left: parent.left; leftMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                            role: "caption"; color: Theme.textMuted; text: "Move to" }
                    Row {
                        anchors { right: parent.right; rightMargin: Theme.space.s1; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Repeater {
                            model: [1, 2, 3, 4, 5]
                            delegate: HoverTarget {
                                required property int modelData
                                readonly property bool here: (root.ipc.workspace?.id ?? 0) === modelData
                                width: 30; height: 28
                                radius: Theme.radius.sm
                                highlighted: here
                                onClicked: menu.act(() => Hypr.moveToWorkspace(root.address, modelData, false))
                                LText { anchors.centerIn: parent; role: "bodyStrong"; text: modelData; color: parent.here ? Theme.accent : Theme.text }
                            }
                        }
                        HoverTarget {
                            width: 30; height: 28
                            radius: Theme.radius.sm
                            onClicked: menu.act(() => Hypr.moveToWorkspace(root.address, "special:scratch", false))
                            LIcon { anchors.centerIn: parent; icon: "inventory_2"; size: 16 }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.border }
                Item_ { icon: "screenshot_monitor"; label: "Screenshot this window"; keys: "Alt+PrtSc"
                        onClicked: { menu.close(); Quickshell.execDetached(["sh", "-c", "sleep 0.25; exec \"$1\" window", "sh", Theme.lumenRoot + "/scripts/screenshot.sh"]); } }
                Item_ { icon: "close"; label: "Close"; keys: "Super+Q"
                        onClicked: menu.act(() => Hypr.closeWindow(root.address)) }
                Item_ { icon: "dangerous"; label: "Force quit"; danger: true
                        onClicked: menu.act(() => Hypr.killWindow(root.address)) }
            }
        }
    }
}

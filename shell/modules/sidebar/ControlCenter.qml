// Control centre (DESIGN.md §13): the top of the right sidebar.
//   header   date · battery summary · settings · power
//   tiles    Wi-Fi · Bluetooth · Do Not Disturb · Night light · Mic · Power mode · VPN (if configured)
//   sliders  volume (→ output picker) · brightness
//   system   CPU · memory · temperature · GPU — sampled only while open
// A tile's round icon switches the radio; the rest of the tile swaps the
// tiles for a detail list (networks, devices, outputs); Esc or back returns.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import qs.modules.widgets

Item {
    id: root

    property bool motionActive: Sidebar.open
    property string detail: ""          // "" | wifi | bluetooth | output
    implicitHeight: header.height + Theme.space.s4 + body.height

    function focusFirstToggle() { toggles.focusFirst(); }
    // First arrow / Tab after opening: start at the first toggle
    Keys.onPressed: event => {
        if ([Qt.Key_Down, Qt.Key_Up, Qt.Key_Left, Qt.Key_Right, Qt.Key_Tab].includes(event.key) && root.detail === "") {
            toggles.focusFirst(); event.accepted = true;
        }
    }
    Keys.onEscapePressed: event => {
        if (detail !== "") { detail = ""; event.accepted = true; }
        else event.accepted = false;
    }

    // Scanning only while the panel is on screen: a Bluetooth discovery left
    // running (the sidebar closed on the Bluetooth panel) keeps the radio
    // searching, and Bluetooth headphones drop out.
    function rescan() {
        Network.scanning = Sidebar.open && detail === "wifi";
        Bluetooth.scanning = Sidebar.open && detail === "bluetooth";
    }
    onDetailChanged: rescan()
    Connections {
        target: Sidebar
        function onOpenChanged() {
            if (Sidebar.open) { Vpn.refresh(); Warp.refresh(); }
            root.rescan();
        }
    }
    Connections {
        target: Sidebar
        function onDetailRequested(name) { root.detail = name; }
    }
    Connections {
        target: Network
        function onConnectFailed(ssid) { Island.system("wifi_off", "Couldn't join " + ssid, "Check the password and try again", "error"); }
    }
    Connections {
        target: Bluetooth
        function onPairFailed(name) { Island.system("bluetooth_disabled", "Couldn't pair " + name, "Put it in pairing mode, or pair it in Settings", "error"); }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // Run a command once the sidebar has finished sliding away, so tools like
    // screenshots and the colour picker never capture it
    property var pendingCmd: null
    function later(cmd) { pendingCmd = cmd; laterTimer.restart(); }
    Timer { id: laterTimer; interval: Theme.motion.large + 60; onTriggered: if (root.pendingCmd) Quickshell.execDetached(root.pendingCmd) }

    // ── Header: you, the day, the battery ───────────────────────────────────
    // what Halo calls you (Settings → Halo → Names; your first name otherwise), not the login name
    readonly property string userName: Halo.you || (Quickshell.env("USER") ?? "")
    readonly property int hour: clock.date.getHours()
    readonly property string greeting: hour < 5 ? "Up late" : hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
    // pick up a new picture: clear and set the source again (a "?v=" suffix on a
    // local file made Qt look for a file of that name and show nothing)
    readonly property string faceUrl: "file://" + Quickshell.env("HOME") + "/.face"
    // only when there is one (no picture: your initial, without a warning in the log)
    onVisibleChanged: if (visible) faceCheck.running = true
    Process {
        id: faceCheck
        running: true
        command: ["test", "-f", Quickshell.env("HOME") + "/.face"]
        onExited: code => { face.source = ""; if (code === 0) face.source = root.faceUrl; }
    }

    Item {
        id: header
        width: parent.width
        height: 60

        Item {
            id: avatar
            width: 44; height: 44
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: Theme.withAlpha(Theme.accent, 0.85)
                visible: face.status !== Image.Ready
                LText { anchors.centerIn: parent; role: "heading"; color: Theme.onAccent; text: root.userName.charAt(0).toUpperCase() }
            }
            ClippingRectangle {
                anchors.fill: parent; radius: width / 2
                color: "transparent"
                visible: face.status === Image.Ready
                Image {
                    id: face
                    anchors.fill: parent
                    source: ""
                    cache: false
                    sourceSize: Qt.size(88, 88)
                    fillMode: Image.PreserveAspectCrop
                }
            }
            // Accent ring
            Rectangle { anchors.fill: parent; anchors.margins: -2; radius: width / 2; color: "transparent"; border.width: 1.5; border.color: Theme.withAlpha(Theme.accent, 0.55) }
        }

        Column {
            anchors { left: avatar.right; leftMargin: Theme.space.s3; right: headerButtons.left; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
            spacing: Theme.space.s1
            LText { width: parent.width; elide: Text.ElideRight; role: "panelHeading"; text: root.greeting + ", " + root.userName }
            LText {
                width: parent.width
                elide: Text.ElideRight
                role: "panelCaption"
                color: Theme.textSecondary
                text: {
                    let t = Qt.formatDate(clock.date, "dddd, d MMMM");
                    if (!Battery.available) return t;
                    const pct = Math.round(Battery.percentage * 100) + "%";
                    if (Battery.charging) return t + ` · ${pct} charging`;
                    if (Battery.pluggedIn) return t + ` · ${pct}`;
                    return t + ` · ${pct}` + (Battery.timeToEmpty > 0 ? `, ${Battery.formatDuration(Battery.timeToEmpty)} left` : "");
                }
            }
        }

        Row {
            id: headerButtons
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: Theme.space.s1
            IconButton {
                icon: "settings"
                onActivated: { Sidebar.hide(); SettingsState.launch(""); }
            }
            IconButton {
                icon: "power_settings_new"
                onActivated: { Sidebar.hide(); Session.menuOpen = true; }
            }
        }
    }

    // ── Body: tiles/sliders/system, or a detail list ───────────────────────
    Item {
        id: body
        anchors { top: header.bottom; topMargin: Theme.space.s4; left: parent.left; right: parent.right }
        height: bodyMotion.presentedKey === "" ? main.implicitHeight : detailLoader.implicitHeight
        clip: true
        PageTransition {
            id: bodyMotion
            key: root.detail
            active: root.motionActive
            direction: key === "" ? -1 : 1
        }

        Column {
            id: main
            width: parent.width
            spacing: Theme.space.s3
            opacity: bodyMotion.reveal
            visible: bodyMotion.presentedKey === ""
            enabled: root.detail === ""
            x: bodyMotion.offset

            // Connectivity: wide tiles (they open detail lists)
            Row {
                id: tiles
                width: parent.width
                spacing: Theme.space.s2
                readonly property real tileWidth: Bluetooth.available ? (width - spacing) / 2 : width

                QuickTile {
                    id: wifiTile
                    width: tiles.tileWidth
                    Keys.onDownPressed: toggles.focusFirst()
                    icon: Network.icon === "lan" ? (Network.wifiEnabled ? "wifi" : "wifi_off") : Network.icon
                    label: "Wi-Fi"
                    sublabel: !Network.wifiEnabled ? (Network.wired ? "Off · Ethernet in use" : "Off")
                            : Network.connecting ? "Connecting…"
                            : Network.connected ? Network.ssid
                            : Network.wired ? "Ethernet in use" : "Not connected"
                    active: Network.wifiEnabled
                    busy: Network.connecting
                    hasDetail: true
                    onToggled: Network.setWifiEnabled(!Network.wifiEnabled)
                    onDetailRequested: root.detail = "wifi"
                }
                QuickTile {
                    id: btTile
                    width: tiles.tileWidth
                    visible: Bluetooth.available
                    Keys.onDownPressed: toggles.focusFirst()
                    icon: Bluetooth.icon
                    label: "Bluetooth"
                    sublabel: !Bluetooth.enabled ? "Off"
                            : Bluetooth.pairing ? "Pairing…"
                            : Bluetooth.connectedDevices.length > 1 ? Bluetooth.connectedDevices.length + " devices"
                            : Bluetooth.hasConnection ? (Bluetooth.primary?.name ?? "Connected")
                                + (Bluetooth.primary?.batteryAvailable ? " · " + Math.round(Bluetooth.primary.battery * 100) + "%" : "")
                            : "No devices connected"
                    active: Bluetooth.enabled
                    busy: Bluetooth.pairing !== null
                    hasDetail: true
                    onToggled: Bluetooth.setEnabled(!Bluetooth.enabled)
                    onDetailRequested: root.detail = "bluetooth"
                }
            }

            // the sections, in your order (Settings → Bar & Island → Sidebar), placed one under another
            Item {
                id: secs
                width: main.width
                readonly property var order: { const o = Persist.data.sidebarOrder ?? []; return o.concat(["quick", "sound", "tools", "computer", "widgets"].filter(x => !o.includes(x))); }
                readonly property var items: ({ quick: sec_quick, sound: sec_sound, tools: sec_tools, computer: sec_computer, widgets: sec_widgets })
                function yOf(id) { let y = 0; for (const k of order) { if (k === id) return y; const it = items[k]; if (it && it.visible) y += it.height + main.spacing; } return y; }
                height: { let h = 0; for (const k of order) { const it = items[k]; if (it && it.visible) h += it.height + main.spacing; } return Math.max(0, h - main.spacing); }
                Column {
                    id: sec_quick
                    width: main.width
                    y: secs.yOf("quick")
                    spacing: Theme.space.s3
                    visible: !(Persist.data.sidebarHidden ?? []).includes("quick")
                    // Quick settings: one calm grid of round toggles (they fill with the accent when on)
                    SectionLabel { text: "Quick settings" }
                    Grid {
                        id: toggles
                        width: parent.width
                        columns: 4
                        rowSpacing: Theme.space.s3
                        columnSpacing: (width - 4 * 76) / 3

                        // Arrow keys between toggles (RoundToggle calls this)
                        function moveFocus(item, dx, dy) {
                            const vis = children.filter(c => c.visible && c.activeFocusOnTab);
                            const i = vis.indexOf(item);
                            const n = i + dx + dy * columns;
                            if (n >= 0 && n < vis.length) vis[n].forceActiveFocus();
                            else if (n < 0) wifiTile.forceActiveFocus();
                        }
                        function focusFirst() { const v = children.filter(c => c.visible && c.activeFocusOnTab); if (v.length) v[0].forceActiveFocus(); }

                        RoundToggle {
                            // Opens the list of Focus modes (Work, Game, Sleep …)
                            icon: Focus.mode !== "off" ? Focus.current.icon : (Notifications.dnd ? "do_not_disturb_on" : "do_not_disturb_off")
                            label: Focus.mode !== "off" ? Focus.current.label : "Focus"
                            active: Focus.mode !== "off" || Notifications.dnd
                            onToggled: root.detail = "focus"
                        }
                        RoundToggle {
                            icon: "coffee"
                            label: !Caffeine.on ? "Caffeine" : Caffeine.until > 0 ? Caffeine.remainingText : "Awake"
                            active: Caffeine.on
                            hasMore: true                         // right-click / hold: durations and the lid
                            onToggled: Caffeine.toggle()
                            onMore: root.detail = "caffeine"
                        }
                        RoundToggle {
                            icon: "nightlight"
                            label: "Night light"
                            active: NightLight.enabled
                            onToggled: NightLight.toggle()
                        }
                        RoundToggle {
                            icon: Audio.micMuted ? "mic_off" : "mic"
                            label: Audio.micMuted ? "Mic off" : "Mic"
                            active: !Audio.micMuted
                            onToggled: Audio.toggleMicMute()
                        }
                        RoundToggle {
                            icon: "flight"
                            label: "Airplane"
                            active: Airplane.on
                            onToggled: Airplane.toggle()
                        }
                        RoundToggle {
                            icon: Power.icon
                            label: Power.saver ? "Saver" : Power.label
                            active: Power.profile !== PowerProfile.Balanced   // saver or performance = "on"
                            onToggled: Power.cycle()
                        }
                        RoundToggle {
                            icon: "sports_esports"
                            label: "Game mode"
                            active: GameMode.on
                            onToggled: GameMode.toggle()
                        }
                        RoundToggle {
                            icon: Theme.dark ? "dark_mode" : "light_mode"
                            label: Theme.dark ? "Dark" : "Light"
                            active: Theme.dark
                            onToggled: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "theme", Theme.dark ? "light" : "dark"])
                        }
                        RoundToggle {
                            visible: KbdLight.available
                            icon: "keyboard"
                            label: KbdLight.level === 0 ? "Backlight off" : "Backlight " + KbdLight.level + "/" + KbdLight.max     // "Keys 3/3" didn't say what it was
                            active: KbdLight.level > 0
                            onToggled: KbdLight.cycle()
                        }
                        RoundToggle {
                            visible: Warp.available
                            icon: "cloud"
                            label: "WARP"
                            active: Warp.connected
                            busy: Warp.busy
                            onToggled: Warp.toggle()
                        }
                        RoundToggle {
                            visible: Vpn.available
                            icon: Vpn.active ? "vpn_lock" : "vpn_key"
                            label: "VPN"
                            active: Vpn.active
                            onToggled: Vpn.toggle()
                        }
                        RoundToggle {
                            icon: glassOn ? "blur_on" : "blur_off"
                            label: "Glass"
                            readonly property bool glassOn: Theme.tokens.transparency ?? true
                            active: glassOn
                            onToggled: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "transparency", "toggle"])
                        }
                    }

                }
                Column {
                    id: sec_sound
                    width: main.width
                    y: secs.yOf("sound")
                    spacing: Theme.space.s3
                    visible: !(Persist.data.sidebarHidden ?? []).includes("sound")
                    // Sound & light
                    SectionLabel { text: "Sound & light" }
                    Column {
                        width: parent.width
                        spacing: Theme.space.s2

                        Row {
                            width: parent.width
                            spacing: Theme.space.s2
                            LSlider {
                                id: volSlider
                                accessibleLabel: "Output volume"
                                width: parent.width - outputButton.width - parent.spacing
                                icon: Audio.muted ? "volume_off" : Audio.volume < 0.34 ? "volume_mute" : Audio.volume < 0.67 ? "volume_down" : "volume_up"
                                value: Audio.volume
                                dimmed: Audio.muted
                                onMoved: v => Audio.nudge(v - Audio.volume)
                                valueText: Audio.muted ? "Muted" : Math.round(Audio.volume * 100) + "%"
                            }
                            IconButton {
                                id: outputButton
                                icon: Audio.apps.length > 0 ? "tune" : "speaker_group"
                                onActivated: root.detail = "output"
                            }
                        }
                        LSlider {
                            visible: Brightness.available
                            accessibleLabel: "Screen brightness"
                            width: parent.width - outputButton.width - parent.spacing
                            icon: "brightness_6"
                            value: Brightness.value
                            onMoved: v => Brightness.set(v)
                            valueText: Math.round(Brightness.value * 100) + "%"
                        }
                    }

                }
                Column {
                    id: sec_tools
                    width: main.width
                    y: secs.yOf("tools")
                    spacing: Theme.space.s3
                    visible: !(Persist.data.sidebarHidden ?? []).includes("tools")
                    // Tools: one tap, and the sidebar steps aside for them. The
                    // everyday five show; the rest wait behind "More".
                    Item {
                        width: parent.width
                        height: toolsLabel.implicitHeight
                        SectionLabel { id: toolsLabel; text: "Tools" }
                        HoverTarget {
                            id: moreTools
                            readonly property bool open: Persist.data.sidebarMoreTools ?? false
                            anchors { right: parent.right; bottom: parent.bottom }
                            width: moreRow.implicitWidth + Theme.space.s3; height: 24
                            radius: Theme.radius.sm
                            Accessible.name: open ? "Fewer tools" : "More tools"
                            onClicked: Persist.data.sidebarMoreTools = !open
                            Row {
                                id: moreRow
                                anchors.centerIn: parent
                                spacing: 2
                                LText { role: "panelCaption"; color: Theme.textSecondary; text: moreTools.open ? "Fewer" : "More"; anchors.verticalCenter: parent.verticalCenter }
                                LIcon { icon: "expand_more"; size: 16; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter
                                        rotation: moreTools.open ? 180 : 0
                                        Behavior on rotation { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.OutCubic } } }
                            }
                        }
                    }
                    Grid {
                        id: tools
                        width: parent.width
                        columns: 5
                        rowSpacing: Theme.space.s2
                        columnSpacing: Theme.space.s2
                        readonly property real cell: (width - columnSpacing * (columns - 1)) / columns
                        readonly property string ipc: Theme.lumenRoot + "/bin/lumen-shell-ipc"
                        readonly property string scripts: Theme.lumenRoot + "/scripts"
                        Tool { icon: "screenshot_region"; label: "Screenshot"; run: [tools.scripts + "/screenshot.sh", "region"] }
                        Tool { icon: Island.recording ? "stop_circle" : "screen_record"; label: Island.recording ? "Stop" : "Record"; on: Island.recording
                               run: [tools.scripts + "/screen-record.sh", Island.recording ? "stop" : "toggle", "region"] }
                        Tool { icon: "document_scanner"; label: "Copy text"; run: [tools.scripts + "/screen-text.sh"] }
                        Tool { icon: "gesture"; label: "Circle"; run: [tools.ipc, "lens", "start"] }
                        Tool { icon: "colorize"; label: "Colour"; run: [tools.ipc, "tools", "colour"] }
                        // behind "More" (a running PiP stays in view, so it can be turned off)
                        Tool { more: true; icon: "swipe_down"; label: "Long shot"; run: [tools.scripts + "/screenshot.sh", "scroll"] }
                        Tool { more: true; icon: "draw"; label: "Draw"; run: [tools.ipc, "draw", "toggle"] }
                        Tool { more: !Pip.active; icon: "picture_in_picture"; label: "PiP"; on: Pip.active; run: [tools.ipc, "pip", "toggle"] }
                        Tool { more: true; icon: "wallpaper"; label: "Wallpaper"; run: [tools.ipc, "wallpapers", "toggle"] }
                        Tool { more: true; icon: "lock"; label: "Lock"; run: [tools.ipc, "lock", "lock"] }
                        Tool { more: true; icon: "folder_open"; label: "Folders"; run: [tools.ipc, "tools", "open", "folders"] }
                        Tool { more: true; icon: "screenshot_monitor"; label: "Captures"; run: [tools.ipc, "tools", "open", "screenshots"] }
                        Tool { more: true; icon: "swap_horiz"; label: "File queue"; run: [tools.ipc, "tools", "open", "operations"] }
                        Tool { more: true; icon: "hard_drive"; label: "Storage"; run: [tools.ipc, "tools", "open", "storage"] }
                        Tool { more: true; icon: "video_call"; label: "Meeting"; run: [tools.ipc, "tools", "open", "meeting"] }
                    }

                }
                Column {
                    id: sec_computer
                    width: main.width
                    y: secs.yOf("computer")
                    spacing: Theme.space.s3
                    visible: !(Persist.data.sidebarHidden ?? []).includes("computer")
                    // This computer: your phone, what's playing, how it's doing
                    SectionLabel { text: "This computer" }
                    PhoneCard { width: parent.width }

                    NowPlayingCard { width: parent.width; visible: Media.present }

                    SystemStats { width: parent.width }
                }
                // your own widgets (services/Widgets.qml), the ones turned on
                Column {
                    id: sec_widgets
                    width: main.width
                    y: secs.yOf("widgets")
                    spacing: Theme.space.s3
                    visible: Widgets.cards.length > 0 && !(Persist.data.sidebarHidden ?? []).includes("widgets")
                    SectionLabel { text: "Your widgets" }
                    Repeater {
                        model: Widgets.cards
                        WidgetHost { required property var modelData; widget: modelData; width: parent.width; live: Sidebar.open }
                    }
                }
            }
        }

        Loader {
            id: detailLoader
            width: parent.width
            active: bodyMotion.presentedKey !== ""
            opacity: bodyMotion.reveal
            x: bodyMotion.offset
            enabled: root.detail === bodyMotion.presentedKey
            sourceComponent: bodyMotion.presentedKey === "wifi" ? wifiDetail
                           : bodyMotion.presentedKey === "bluetooth" ? btDetail
                           : bodyMotion.presentedKey === "output" ? outputDetail
                           : bodyMotion.presentedKey === "focus" ? focusDetail
                           : bodyMotion.presentedKey === "caffeine" ? caffeineDetail : null
            onLoaded: item.forceActiveFocus()
        }
    }

    // quiet: the sections are signposts, not headlines
    component SectionLabel: LText {
        leftPadding: Theme.space.s1
        topPadding: Theme.space.s2
        role: "bodyStrong"; color: Theme.textSecondary
    }
    // a tool: icon over a short label on a soft tile; it lifts on hover
    component Tool: HoverTarget {
        id: tl
        property string icon
        property string label
        property bool on: false
        property var run: []
        property bool more: false       // shown only after "More"
        visible: !more || moreTools.open
        width: tools.cell; height: 60
        radius: Theme.radius.md
        onClicked: { Sidebar.hide(); root.later(run); }
        Rectangle {
            anchors.fill: parent; radius: Theme.radius.md; z: -1
            color: tl.on ? Theme.withAlpha(Theme.accent, 0.2) : Theme.withAlpha(Theme.surfaceElevated, tl.containsMouse ? 1 : 0.7)
            border.width: 1; border.color: tl.on ? Theme.withAlpha(Theme.accent, 0.5) : Theme.border
            Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
        }
        Column {
            anchors.centerIn: parent
            spacing: 3
            LIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: tl.icon; size: 20; fill: tl.on ? 1 : 0
                    color: tl.on ? Theme.accent : Theme.text
                    scale: tl.containsMouse ? 1.1 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.OutBack } } }
            LText { anchors.horizontalCenter: parent.horizontalCenter; role: "panelCaption"
                    color: tl.on ? Theme.accent : Theme.textSecondary; text: tl.label }
        }
    }

    Component { id: wifiDetail; WifiDetail { onBack: root.detail = "" } }
    Component { id: btDetail; BluetoothDetail { onBack: root.detail = "" } }
    Component { id: outputDetail; OutputDetail { onBack: root.detail = "" } }
    Component { id: focusDetail; FocusDetail { onBack: root.detail = "" } }
    Component { id: caffeineDetail; CaffeineDetail { onBack: root.detail = "" } }
}

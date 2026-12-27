// Control centre (DESIGN.md §26): the Controls tab of the right sidebar.
//   tiles    Wi-Fi · Bluetooth · your phone, once one is linked
//   toggles  up to four, yours to choose (services/QuickToggles.qml)
//   sliders  volume (→ output picker) · brightness
//   music    only while something is playing or paused
//   foot     battery · settings · power
// Everything else lives in the launcher. Spacing does the grouping: no
// section titles, and a card only where the whole card can be pressed.
// A tile's round icon switches the radio; the rest of the tile swaps the
// tiles for a detail list (networks, devices, outputs); Esc or back returns.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services
import qs.modules.widgets

Item {
    id: root

    property bool motionActive: Sidebar.open
    property string detail: ""          // "" | wifi | bluetooth | phone | output | focus | caffeine
    implicitHeight: body.height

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
            if (Sidebar.open) { Link.refresh(); Vpn.refresh(); Warp.refresh(); }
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
    property real unfold: 1             // MotionSurface.unfold of the panel it sits in
    component Rise: Translate { property real step: 0; y: (1 - root.unfold) * (10 + step * 12) }

    Connections {
        target: Bluetooth
        function onPairFailed(name) { Island.system("bluetooth_disabled", "Couldn't pair " + name, "Put it in pairing mode, or pair it in Settings", "error"); }
    }

    // ── The controls, or a detail list ─────────────────────────────────────
    Item {
        id: body
        anchors { top: parent.top; left: parent.left; right: parent.right }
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
            spacing: Theme.space.s5
            opacity: bodyMotion.reveal
            visible: bodyMotion.presentedKey === ""
            enabled: root.detail === ""
            x: bodyMotion.offset

            // Connectivity: wide tiles (they open detail lists)
            Column {
                width: parent.width
                spacing: Theme.space.s2
                Row {
                    id: tiles
                    transform: Rise { step: 0 }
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
                                : "Not connected"
                        active: Bluetooth.enabled
                        busy: Bluetooth.pairing !== null
                        hasDetail: true
                        onToggled: Bluetooth.setEnabled(!Bluetooth.enabled)
                        onDetailRequested: root.detail = "bluetooth"
                    }
                }

                QuickTile {
                    id: phoneTile
                    visible: !!Link.phone
                    width: parent.width
                    transform: Rise { step: 0.5 }
                    Keys.onDownPressed: toggles.focusFirst()
                    icon: Link.connected ? "smartphone" : "mobile_off"
                    label: Link.phone?.name ?? ""
                    sublabel: !Link.connected ? "Not here now"
                            : [Link.phone.battery >= 0 ? Link.phone.battery + "%" + (Link.phone.charging ? ", charging" : "") : "", Link.viaLabel(Link.phone.via)].filter(x => x).join(" · ")
                    active: Link.connected
                    hasDetail: true
                    onToggled: root.detail = "phone"
                    onDetailRequested: root.detail = "phone"
                }
            }

            Grid {
                id: toggles
                width: parent.width
                visible: shownIds.length > 0
                readonly property var shownIds: QuickToggles.chosen.filter(id => QuickToggles.isAvailable(id))
                columns: Math.max(1, shownIds.length)

                // Arrow keys between toggles (RoundToggle calls this)
                function moveFocus(item, dx, dy) {
                    const vis = children.filter(c => c.visible && c.activeFocusOnTab);
                    if (dy > 0) { volSlider.forceActiveFocus(); return; }
                    const n = vis.indexOf(item) + dx;
                    if (dy < 0 || n < 0) wifiTile.forceActiveFocus();
                    else if (n < vis.length) vis[n].forceActiveFocus();
                }
                function focusFirst() {
                    const v = children.filter(c => c.visible && c.activeFocusOnTab);
                    (v.length ? v[0] : volSlider).forceActiveFocus();
                }

                Repeater {
                    model: toggles.shownIds
                    RoundToggle {
                        id: round
                        required property string modelData
                        required property int index
                        transform: Rise { step: 1 + round.index * 0.5 }
                        readonly property var def: QuickToggles.all[modelData]
                        width: toggles.width / toggles.columns
                        icon: def.icon()
                        label: def.label()
                        active: def.active()
                        busy: def.busy ? def.busy() : false
                        hasMore: !!def.more
                        onToggled: { if (def.opens) root.detail = def.opens; else def.run(); }
                        onMore: root.detail = def.more
                    }
                }
            }

            Column {
                width: parent.width
                spacing: Theme.space.s3
                transform: Rise { step: 3 }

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
                        Accessible.name: "Sound output"
                        onActivated: root.detail = "output"
                    }
                }
                LSlider {
                    visible: Brightness.available
                    accessibleLabel: "Screen brightness"
                    width: volSlider.width
                    icon: "brightness_6"
                    value: Brightness.value
                    onMoved: v => Brightness.set(v)
                    valueText: Math.round(Brightness.value * 100) + "%"
                }
            }

            NowPlayingCard { width: parent.width; visible: Media.present; transform: Rise { step: 4 } }

            // your own widgets (services/Widgets.qml), the ones turned on
            Repeater {
                model: Widgets.cards
                WidgetHost { required property var modelData; widget: modelData; width: main.width; live: Sidebar.open; transform: Rise { step: 4 } }
            }

            Item {
                width: parent.width
                height: 32
                transform: Rise { step: 5 }
                LText {
                    anchors { left: parent.left; right: footButtons.left; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight
                    role: "panelCaption"
                    color: Theme.textSecondary
                    visible: Battery.available
                    text: {
                        const pct = Math.round(Battery.percentage * 100) + "%";
                        if (Battery.charging) return pct + ", charging";
                        if (Battery.pluggedIn) return pct + ", plugged in";
                        return Battery.timeToEmpty > 0 ? `${pct}, ${Battery.formatDuration(Battery.timeToEmpty)} left` : pct;
                    }
                }
                Row {
                    id: footButtons
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: Theme.space.s1
                    IconButton {
                        icon: "settings"
                        Accessible.name: "Settings"
                        onActivated: { Sidebar.hide(); SettingsState.launch(""); }
                    }
                    IconButton {
                        icon: "power_settings_new"
                        Accessible.name: "Power menu"
                        onActivated: { Sidebar.hide(); Session.menuOpen = true; }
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
                           : bodyMotion.presentedKey === "phone" ? phoneDetail
                           : bodyMotion.presentedKey === "output" ? outputDetail
                           : bodyMotion.presentedKey === "focus" ? focusDetail
                           : bodyMotion.presentedKey === "caffeine" ? caffeineDetail : null
            onLoaded: item.forceActiveFocus()
        }
    }

    Component { id: wifiDetail; WifiDetail { onBack: root.detail = "" } }
    Component { id: btDetail; BluetoothDetail { onBack: root.detail = "" } }
    Component { id: phoneDetail; PhoneDetail { onBack: root.detail = "" } }
    Component { id: outputDetail; OutputDetail { onBack: root.detail = "" } }
    Component { id: focusDetail; FocusDetail { onBack: root.detail = "" } }
    Component { id: caffeineDetail; CaffeineDetail { onBack: root.detail = "" } }
}

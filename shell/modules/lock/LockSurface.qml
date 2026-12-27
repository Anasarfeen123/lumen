// Lumen lock screen — one per monitor.
//
//            Friday, 25 September
//                  23:42                    (hero clock)
//                26° Clear
//          [ now playing            ]
//          [ timer · class · waiting ]      only what's live, one column
//
//                   ( A )
//                  Alex
//            [ •••••••         → ]
//
// The wallpaper stays sharp and gently dimmed; every card is real frosted
// glass cut from a blurred copy of it (FrostPane). Typing anywhere goes to
// the password box; any key or pointer movement also starts Face ID.
//
// Transitions (macOS-like), driven by a snapshot of this output taken just
// before locking (services/Lock.qml):
//   typing  the wallpaper blurs away and the clock steps back; the picture leans a
//           little with the pointer (the login screen does the same: theme/login)
//   lock    the desktop blurs and gently zooms into the frosted wallpaper,
//           then the clock, widgets and password rise in, one after another
//   unlock  the lock UI lifts away and the blurred desktop comes into focus
//           beneath it; only then is the lock released — so the real desktop
//           appears exactly where the animation ended.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services

Item {
    id: root

    property string screenName: ""
    property string wallpaper: ""
    // Entrance/exit progress for the three groups (0 hidden → 1 in place)
    property real heroIn: 0
    property real widgetsIn: 0
    property real authIn: 0
    readonly property string greeting: { const h = clock.date.getHours(); return h < 5 ? "Good night" : h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"; }
    property string userName: Quickshell.env("USER") ?? ""
    // 0 the picture · 1 all attention on the password
    property real focusIn: !leaving && (auth.input.text !== "" || Lock.status === "checking") ? 1 : 0
    Behavior on focusIn { enabled: !Theme.reducedMotion; NumberAnimation { duration: 520; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }
    // where the pointer is, −1 … 1 from the middle
    property real leanX: 0
    property real leanY: 0
    Behavior on leanX { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
    Behavior on leanY { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
    readonly property bool leaving: Lock.status === "success"
    onLeavingChanged: if (leaving) leave.start()
    Component.onCompleted: enter.start()

    SystemClock { id: clock; precision: SystemClock.Minutes }

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/lumen/wallpaper"
        onLoaded: root.wallpaper = text().trim()
    }

    // Display name from the passwd GECOS field, falling back to the login
    Process {
        running: true
        command: ["getent", "passwd", Quickshell.env("USER") ?? ""]
        stdout: StdioCollector {
            onStreamFinished: {
                const gecos = (text.split(":")[4] ?? "").split(",")[0].trim();
                if (gecos !== "") root.userName = gecos;
            }
        }
    }

    // ── Backdrop ────────────────────────────────────────────────────────────
    Rectangle { anchors.fill: parent; color: Theme.scrim }

    Image {
        id: wp
        anchors.fill: parent
        source: root.wallpaper !== "" ? "file://" + root.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.width, root.height)
        visible: false
    }

    // Heavily blurred copy — the material every FrostPane is cut from.
    // Hidden underneath the sharp backdrop, but still rendered so panes can sample it.
    MultiEffect {
        id: frost
        anchors.fill: parent
        source: wp
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        saturation: 0.15
        brightness: -0.08
    }

    MultiEffect {
        id: backdrop
        // a little larger than the screen, so leaning never shows an edge
        x: -16 - root.leanX * 10; y: -9 - root.leanY * 6
        width: root.width + 32; height: root.height + 18
        scale: 1 + root.focusIn * 0.03
        source: wp
        blurEnabled: true
        blur: 0.12
        blurMax: 32
        brightness: -0.14
        opacity: 0
    }
    // the blurred one takes over while you type (fading two pictures costs less than blurring harder)
    ShaderEffectSource {
        x: backdrop.x; y: backdrop.y; width: backdrop.width; height: backdrop.height; scale: backdrop.scale
        sourceItem: root.focusIn > 0 ? frost : null
        live: root.focusIn > 0
        visible: opacity > 0
        opacity: root.focusIn * backdrop.opacity
        Rectangle { anchors.fill: parent; color: Theme.withAlpha(Theme.scrim, 0.16) }
    }

    // ── Snapshot of the desktop (transitions only) ──────────────────────────
    Image {
        id: snapImg
        anchors.fill: parent
        visible: false
        cache: false
        sourceSize: Qt.size(root.width, root.height)
        source: Lock.snapshotReady && root.screenName !== ""
                ? "file://" + Lock.snapshotDir + "/" + root.screenName + ".jpg?v=" + Lock.snapshotVersion : ""
    }
    MultiEffect {
        id: snap
        anchors.fill: parent
        source: snapImg
        visible: snapImg.status === Image.Ready && opacity > 0
        blurEnabled: true
        blurMax: 64
        blur: 0
        brightness: 0
        opacity: 1
    }

    // Lock: desktop → frosted wallpaper → UI, staggered
    ParallelAnimation {
        id: enter
        NumberAnimation { target: snap; property: "blur"; from: 0; to: 1; duration: 420; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard }
        NumberAnimation { target: snap; property: "scale"; from: 1; to: 1.06; duration: 560; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        NumberAnimation { target: snap; property: "brightness"; from: 0; to: -0.1; duration: 420 }
        SequentialAnimation {
            PauseAnimation { duration: 200 }
            NumberAnimation { target: snap; property: "opacity"; from: 1; to: 0; duration: 340; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard }
        }
        // The frosted wallpaper is fully in before the desktop finishes fading
        NumberAnimation { target: backdrop; property: "opacity"; from: 0; to: 1; duration: 260; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard }
        SequentialAnimation {
            PauseAnimation { duration: 200 }
            NumberAnimation { target: root; property: "heroIn"; from: 0; to: 1; duration: 520; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        }
        SequentialAnimation {
            PauseAnimation { duration: 290 }
            NumberAnimation { target: root; property: "widgetsIn"; from: 0; to: 1; duration: 520; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        }
        SequentialAnimation {
            PauseAnimation { duration: 370 }
            NumberAnimation { target: root; property: "authIn"; from: 0; to: 1; duration: 520; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
        }
    }

    // Unlock: UI lifts away, blurred desktop fades in and comes into focus
    ParallelAnimation {
        id: leave
        ScriptAction { script: enter.stop() }
        NumberAnimation { target: root; property: "authIn"; to: 0; duration: 180; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveAccelerate }
        NumberAnimation { target: root; property: "widgetsIn"; to: 0; duration: 200; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveAccelerate }
        NumberAnimation { target: root; property: "heroIn"; to: 0; duration: 220; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveAccelerate }
        SequentialAnimation {
            PropertyAction { target: snap; property: "blur"; value: 1 }
            PropertyAction { target: snap; property: "scale"; value: 1.06 }
            PropertyAction { target: snap; property: "brightness"; value: -0.1 }
            NumberAnimation { target: snap; property: "opacity"; to: 1; duration: 160; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard }
            ParallelAnimation {
                NumberAnimation { target: snap; property: "blur"; to: 0; duration: 300; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard }
                NumberAnimation { target: snap; property: "scale"; to: 1; duration: 320; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
                NumberAnimation { target: snap; property: "brightness"; to: 0; duration: 300 }
            }
        }
        // Without a snapshot, fade the whole scene out instead
        NumberAnimation { target: backdrop; property: "opacity"; to: snapImg.status === Image.Ready ? 1 : 0; duration: 480 }
    }

    // ── Content ─────────────────────────────────────────────────────────────
    // cards rise in one after another (i: its place in the row)
    function stagger(i) { return Math.max(0, Math.min(1, root.widgetsIn * 1.7 - i * 0.12)); }
    Item {
        id: content
        anchors.fill: parent

        // soft shade at the top and bottom, so the clock and the password read on any wallpaper
        Rectangle {
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: parent.height * 0.42
            opacity: root.heroIn
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.withAlpha(Theme.scrim, 0.42) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        Rectangle {
            anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
            height: parent.height * 0.45
            opacity: root.authIn
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Theme.withAlpha(Theme.scrim, 0.55) }
            }
        }

        // Clicking anywhere keeps the keyboard in the password box; moving the
        // pointer counts as "I'm here" and starts Face ID
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: { auth.input.forceActiveFocus(); Lock.intent(); }
            onPositionChanged: m => {
                Lock.intent();
                if (Theme.reducedMotion) return;
                root.leanX = m.x / width * 2 - 1; root.leanY = m.y / height * 2 - 1;
            }
        }

        // Hero clock
        Column {
            id: hero
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: root.leanX * 5
            y: Math.round(root.height * 0.1) - (1 - root.heroIn) * 28 - root.focusIn * 18 + root.leanY * 3
            opacity: root.heroIn * (1 - root.focusIn * 0.35)
            scale: 1 - root.focusIn * 0.06
            transformOrigin: Item.Top
            spacing: -Theme.space.s2

            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.9; shadowOpacity: 0.35; shadowVerticalOffset: 2; shadowColor: "black" }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(clock.date, "dddd, d MMMM")
                color: Theme.withAlpha(Theme.onMedia, 0.85)
                font.family: Theme.fontUi
                font.pixelSize: 22
                font.weight: Font.Medium
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                Text {
                    id: bigTime
                    visible: false          // the baseline for AM / PM
                    text: "0"
                    font.family: Theme.fontUi
                    font.pixelSize: 168
                    font.variableAxes: ({ "wght": 300, "ROND": 100 })
                }
                Row {
                    baselineOffset: bigTime.baselineOffset
                    height: bigTime.implicitHeight
                    // from the right, so the minutes stay themselves when the hour grows a digit
                    Repeater {
                        model: 5
                        RollingDigit { required property int index; pixelSize: 168; digit: Theme.timeDigits(clock.date).padStart(5, " ").charAt(index).trim() }
                    }
                }
                Text {
                    visible: Theme.clock12h
                    anchors.baseline: bigTime.baseline
                    leftPadding: 10
                    text: Theme.timePeriod(clock.date)
                    color: Theme.withAlpha(Theme.onMedia, 0.7)
                    font.family: Theme.fontUi
                    font.pixelSize: 30
                    font.variableAxes: ({ "wght": 560, "ROND": 100 })
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Weather.ready
                topPadding: Theme.space.s2
                spacing: 6
                LIcon { icon: Weather.icon(Weather.now?.code ?? 0, Weather.now?.isDay); size: 20; fill: 1; color: Theme.withAlpha(Theme.onMedia, 0.9); anchors.verticalCenter: wx.verticalCenter }
                Text { id: wx; text: Math.round(Weather.now?.temp ?? 0) + "° " + Weather.describe(Weather.now?.code ?? 0); color: Theme.withAlpha(Theme.onMedia, 0.85)
                       font.family: Theme.fontUi; font.pixelSize: 18 }
            }
        }

        // What's live, in one column: only things that are happening
        Column {
            id: widgets
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(root.height * 0.1) + hero.height + Theme.space.s6
            spacing: Theme.space.s2
            // a small screen with a lot going on: shrink before touching the password
            transformOrigin: Item.Top
            scale: Math.min(1, (who.restY - y - Theme.space.s4) / Math.max(1, implicitHeight))
            readonly property bool lost: FindMy.lost.on ?? false

            LostCard { frost: frost; visible: widgets.lost || FindMy.ringing }
            MediaCard { frost: frost; visible: Media.present && Persist.data.lockMedia; opacity: root.stagger(0); transform: Translate { y: (1 - root.stagger(0)) * 22 } }
            TimerCard { frost: frost; visible: Countdown.active && (Persist.data.lockTimer ?? true); opacity: root.stagger(1); transform: Translate { y: (1 - root.stagger(1)) * 22 } }
            ClassCard { id: classCard; frost: frost; visible: classCard.wanted && !widgets.lost; opacity: root.stagger(2); transform: Translate { y: (1 - root.stagger(2)) * 22 } }
            NotificationsCard { id: waiting; frost: frost; visible: waiting.wanted && !widgets.lost; opacity: root.stagger(3); transform: Translate { y: (1 - root.stagger(3)) * 22 } }
        }

        // Who + password
        Column {
            id: who
            readonly property real restY: Math.round(root.height * 0.72)
            anchors.horizontalCenter: parent.horizontalCenter
            y: restY + (1 - root.authIn) * 20
            opacity: root.authIn
            spacing: Theme.space.s3

            // Avatar: ~/.face if present, else the initial. FaceRing around it says how unlocking is going
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 72; height: 72

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Theme.withAlpha(Theme.onMedia, 0.16)
                    visible: face.status !== Image.Ready
                    Text {
                        anchors.centerIn: parent
                        text: root.userName.charAt(0).toUpperCase()
                        color: Theme.onMedia
                        font.family: Theme.fontUi
                        font.pixelSize: 30
                        font.weight: Font.DemiBold
                    }
                }
                Image {
                    id: face
                    anchors.fill: parent
                    source: "file://" + Quickshell.env("HOME") + "/.face"
                    cache: false
                    sourceSize: Qt.size(144, 144)
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: face
                    visible: face.status === Image.Ready
                    maskEnabled: true
                    maskSource: avatarMask
                }
                FaceRing { anchors.centerIn: parent; size: 88 }
                Item {
                    id: avatarMask
                    anchors.fill: parent
                    layer.enabled: true
                    visible: false
                    Rectangle { anchors.fill: parent; radius: height / 2 }
                }
            }

            LText {
                color: Theme.onMedia
                anchors.horizontalCenter: parent.horizontalCenter
                role: "heading"
                text: Lock.status === "success" ? "Welcome back" : root.greeting + ", " + root.userName.split(" ")[0]
            }

            PasswordBox {
                id: auth
                frost: frost
                anchors.horizontalCenter: parent.horizontalCenter
                Component.onCompleted: input.forceActiveFocus()
            }

            LText {
                anchors.horizontalCenter: parent.horizontalCenter
                role: "caption"
                color: Lock.status === "failed" ? Qt.tint(Theme.error, Theme.withAlpha(Theme.onMedia, 0.25))
                     : Lock.faceStatus === "matched" ? Theme.success : Theme.withAlpha(Theme.onMedia, 0.72)
                text: Lock.status === "checking" ? "Checking…"
                    : Lock.faceStatus === "scanning" ? "Looking for you…"
                    : Lock.faceStatus === "matched" ? "Welcome back"
                    : Lock.message !== "" ? Lock.message
                    : Lock.faceReady && (!Lock.autoFace || Lock.faceMisses >= 3) ? "F2 for Face ID" : ""
                opacity: text !== "" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
            }
        }

        // Top-right: connection, phone and battery
        Row {
            anchors { top: parent.top; right: parent.right; margins: Theme.space.s6 }
            opacity: root.heroIn
            spacing: Theme.space.s3
            LIcon { icon: Network.icon; size: Theme.size.iconSmall; color: Theme.onMedia }
            LIcon { visible: Bluetooth.hasConnection; icon: "bluetooth_connected"; size: Theme.size.iconSmall; color: Theme.onMedia }
            Row {
                readonly property var phone: Link.phone
                visible: Persist.data.lockPhone && (phone?.reachable ?? false) && (phone?.battery ?? -1) >= 0
                spacing: 2
                LIcon { icon: "smartphone"; fill: 1; size: Theme.size.iconSmall; color: Theme.onMedia; anchors.verticalCenter: parent.verticalCenter }
                LText { color: Theme.onMedia; role: "bodyStrong"; text: (parent.phone?.battery ?? 0) + "%"; anchors.verticalCenter: parent.verticalCenter }
            }
            Row {
                visible: Battery.available
                spacing: 2
                LIcon { icon: Battery.icon; rotation: 90; fill: 1; size: Theme.size.iconSmall; color: Theme.onMedia }
                LText {
                color: Theme.onMedia
                    role: "bodyStrong"; anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(Battery.percentage * 100) + "%" + (!Battery.charging && !Battery.pluggedIn && Battery.timeToEmpty > 0 ? " · " + Battery.formatDuration(Battery.timeToEmpty) : "")
                }
            }
        }

        // Bottom-right: sleep · shut down (press twice)
        Row {
            anchors { bottom: parent.bottom; right: parent.right; margins: Theme.space.s6 }
            opacity: root.authIn
            spacing: Theme.space.s2
            property bool confirmOff: false
            Timer { id: confirmReset; interval: 3000; onTriggered: parent.confirmOff = false }

            IconButton { hoverColor: Theme.withAlpha(Theme.onMedia, 0.16); icon: "bedtime"; tone: Theme.onMedia; onActivated: Session.run("suspend") }
            IconButton { hoverColor: Theme.withAlpha(Theme.onMedia, 0.16);
                icon: "power_settings_new"
                tone: parent.confirmOff ? Qt.tint(Theme.error, Theme.withAlpha(Theme.onMedia, 0.25)) : Theme.onMedia
                highlighted: parent.confirmOff
                onActivated: {
                    if (parent.confirmOff) Session.run("poweroff");
                    else { parent.confirmOff = true; confirmReset.restart(); }
                }
            }
            LText {
                anchors.verticalCenter: parent.verticalCenter
                visible: parent.confirmOff
                role: "caption"; color: Qt.tint(Theme.error, Theme.withAlpha(Theme.onMedia, 0.25)); text: "Press again to shut down"
            }
        }
    }
}

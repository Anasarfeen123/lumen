// Lumen's login screen (SDDM). The same as the lock screen (shell/modules/lock): the clock,
// you, one password pill, and sleep and power in the corner.
// The picture follows the pointer a little and blurs away as you type; a ring round your
// picture turns while your password is checked, and closes when it's right.
//   type · Enter to log in · Esc clears · F1 the session · Tab moves between things
// It runs before anyone has logged in, as the "sddm" user: nothing here can use the shell's
// own files. scripts/login-theme.sh puts the pictures and settings beside it.
import QtQuick
import QtQuick.Effects

Rectangle {
    id: root
    width: 1920; height: 1080
    color: "black"

    readonly property color ink: "#ffffff"
    function a(c, o) { return Qt.rgba(c.r, c.g, c.b, o); }
    readonly property color bad: Qt.tint(config.error || "#f66d67", a(ink, 0.25))
    readonly property color good: config.success || "#71d790"
    readonly property color accent: config.accent || "#8ab4f8"
    readonly property string font: config.font || "Google Sans Flex"
    readonly property bool h12: config.clock !== "24h"
    readonly property bool still: String(config.reducedMotion) === "true"
    // every screen shows the picture; only the first has the rest
    readonly property bool first: typeof primaryScreen === "undefined" || primaryScreen
    readonly property var ease: [0.05, 0.7, 0.1, 1, 1, 1]
    readonly property var soft: [0.2, 0, 0, 1, 1, 1]

    property string status: "idle"          // idle | checking | failed | success
    property string message: ""
    property real heroIn: still ? 1 : 0
    property real authIn: still ? 1 : 0
    // 0 the picture · 1 all attention on the password
    property real focusIn: (input.text !== "" || status === "checking") && status !== "success" ? 1 : 0
    Behavior on focusIn { enabled: !root.still; NumberAnimation { duration: 520; easing.type: Easing.Bezier; easing.bezierCurve: root.soft } }
    // where the pointer is, −1 … 1 from the middle; the picture and the clock lean on it
    property real leanX: 0
    property real leanY: 0
    Behavior on leanX { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
    Behavior on leanY { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
    HoverHandler { enabled: !root.still; onPointChanged: { root.leanX = point.position.x / root.width * 2 - 1; root.leanY = point.position.y / root.height * 2 - 1; } }

    // ── who, and into what ──
    property int person: 0
    property int session: 0
    readonly property var me: people.count > 0 ? people.objectAt(person) : null
    readonly property string login: me ? me.name : other.text
    Instantiator {
        id: people
        model: userModel
        delegate: QtObject {
            required property string name
            required property string realName
            required property string icon
        }
    }
    Instantiator {
        id: sessions
        model: sessionModel
        delegate: QtObject {
            required property string name
            required property string file
        }
    }
    readonly property string sessionName: sessions.count > 0 && sessions.objectAt(session) ? sessions.objectAt(session).name : ""

    Component.onCompleted: {
        person = Math.max(0, Math.min(userModel.lastIndex, people.count - 1));
        let s = sessionModel.lastIndex;
        if (!(s >= 0 && s < sessions.count) || !userModel.lastUser) {      // the first time: Lumen, if it's there
            s = 0;
            for (let i = 0; i < sessions.count; i++) if (sessions.objectAt(i).file.endsWith(config.session || "lumen.desktop")) s = i;
        }
        session = s;
        if (!still) enter.start();
        focusIt();
    }
    function focusIt() { if (!first) return; if (people.count === 0) other.forceActiveFocus(); else input.forceActiveFocus(); }
    function go() {
        if (status === "checking" || status === "success" || login === "") return;
        const pw = input.text;
        input.text = ""; message = ""; status = "checking";
        sddm.login(login, pw, session);
    }
    Connections {
        target: sddm
        function onLoginFailed() { root.status = "failed"; if (root.message === "") root.message = "Wrong password"; shake.restart(); root.focusIt(); }
        function onLoginSucceeded() { root.status = "success"; if (!root.still) leave.start(); }
        function onInformationMessage(message) { root.message = message; }
    }

    ParallelAnimation {
        id: enter
        NumberAnimation { target: backdrop; property: "opacity"; from: 0; to: 1; duration: 420; easing.type: Easing.Bezier; easing.bezierCurve: root.soft }
        NumberAnimation { target: backdrop; property: "scale"; from: 1.04; to: 1; duration: 900; easing.type: Easing.Bezier; easing.bezierCurve: root.ease }
        SequentialAnimation { PauseAnimation { duration: 160 } NumberAnimation { target: root; property: "heroIn"; to: 1; duration: 520; easing.type: Easing.Bezier; easing.bezierCurve: root.ease } }
        SequentialAnimation { PauseAnimation { duration: 280 } NumberAnimation { target: root; property: "authIn"; to: 1; duration: 520; easing.type: Easing.Bezier; easing.bezierCurve: root.ease } }
    }
    // Logged in: everything lifts away, and the picture waits for the desktop
    ParallelAnimation {
        id: leave
        SequentialAnimation { PauseAnimation { duration: 260 } NumberAnimation { target: backdrop; property: "scale"; to: 1.05; duration: 900; easing.type: Easing.Bezier; easing.bezierCurve: root.ease } }
        SequentialAnimation { PauseAnimation { duration: 420 }
            ParallelAnimation {
                NumberAnimation { target: root; property: "authIn"; to: 0; duration: 200; easing.type: Easing.InCubic }
                NumberAnimation { target: root; property: "heroIn"; to: 0; duration: 240; easing.type: Easing.InCubic } } }
    }

    // ── the picture ──
    Item {
        id: backdrop
        // a little larger than the screen, so leaning never shows an edge
        x: -16 - root.leanX * 10; y: -9 - root.leanY * 6
        width: root.width + 32; height: root.height + 18
        Rectangle { anchors.fill: parent; visible: sharp.status !== Image.Ready
                    gradient: Gradient { GradientStop { position: 0; color: "#1b1c2b" } GradientStop { position: 1; color: "#07080d" } } }
        Image { id: sharp; anchors.fill: parent; source: config.background ? Qt.resolvedUrl(config.background) : ""; fillMode: Image.PreserveAspectCrop; scale: 1 + root.focusIn * 0.03 }
        // blurred: what the glass is cut from, and what the picture turns into while you type
        Image { id: frost; anchors.fill: parent; source: config.blurred ? Qt.resolvedUrl(config.blurred) : ""; fillMode: Image.PreserveAspectCrop; opacity: root.focusIn; scale: 1 + root.focusIn * 0.03 }
        Rectangle { anchors.fill: parent; color: "black"; opacity: root.focusIn * 0.18 }
    }

    MouseArea { anchors.fill: parent; onClicked: { menu.open = ""; root.focusIt(); } }

    Item {
        anchors.fill: parent
        visible: root.first

        Rectangle { anchors { top: parent.top; left: parent.left; right: parent.right } height: parent.height * 0.42; opacity: root.heroIn
                    gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.42) } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { anchors { bottom: parent.bottom; left: parent.left; right: parent.right } height: parent.height * 0.45; opacity: root.authIn
                    gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.55) } } }

        // ── the clock ──
        property date now: new Date()
        id: page
        readonly property real lift: root.focusIn * 18
        Timer { interval: 1000; running: true; repeat: true; onTriggered: { const d = new Date(); if (d.getMinutes() !== page.now.getMinutes()) page.now = d; } }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: root.leanX * 5
            y: Math.round(root.height * 0.1) - (1 - root.heroIn) * 28 - page.lift + root.leanY * 3
            opacity: root.heroIn * (1 - root.focusIn * 0.35)
            scale: 1 - root.focusIn * 0.06
            transformOrigin: Item.Top
            spacing: -8
            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.9; shadowOpacity: 0.35; shadowVerticalOffset: 2; shadowColor: "black" }
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(page.now, "dddd, d MMMM"); color: root.a(root.ink, 0.85); font.pixelSize: 22 }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                Row {
                    id: big
                    readonly property string digits: root.h12 ? Qt.formatTime(page.now, "h:mm AP").split(" ")[0] : Qt.formatTime(page.now, "HH:mm")
                    baselineOffset: probe.baselineOffset
                    height: probe.implicitHeight
                    Big { id: probe; visible: false; text: "0" }
                    // from the right, so the minutes stay themselves when the hour grows a digit
                    Repeater { model: 5
                               Roll { required property int index; digit: big.digits.padStart(5, " ").charAt(index).trim() } }
                }
                Text { visible: root.h12; anchors.baseline: big.baseline; leftPadding: 10; text: Qt.formatTime(page.now, "AP"); color: root.a(root.ink, 0.7)
                       font.family: root.font; font.pixelSize: 30; font.variableAxes: ({ "wght": 560, "ROND": 100 }) }
            }
        }

        // ── you ──
        Column {
            id: who
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(root.height * 0.72) + (1 - root.authIn) * 20
            opacity: root.authIn
            spacing: 12

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 72; height: 72
                Rectangle { anchors.fill: parent; radius: 36; color: root.a(root.ink, 0.16); visible: face.status !== Image.Ready
                            Words { anchors.centerIn: parent; text: (root.me ? root.me.realName || root.me.name : "?").charAt(0).toUpperCase(); font.pixelSize: 30; font.weight: Font.DemiBold } }
                Canvas {
                    id: ring
                    readonly property real close: root.status === "success" ? 1 : 0
                    property real span: close === 1 ? 1 : root.status === "checking" ? 0.28 : 0
                    property color tint: root.status === "success" ? root.good : root.accent
                    Behavior on span { NumberAnimation { duration: root.still ? 0 : 420; easing.type: Easing.Bezier; easing.bezierCurve: root.ease } }
                    Behavior on tint { ColorAnimation { duration: 240 } }
                    anchors.centerIn: parent; width: 96; height: 96
                    onSpanChanged: requestPaint(); onTintChanged: requestPaint()
                    onPaint: { const c = getContext("2d"); c.reset(); if (span < 0.005) return; c.lineWidth = 3; c.lineCap = "round"; c.strokeStyle = tint; c.beginPath(); c.arc(48, 48, 43, -Math.PI / 2, -Math.PI / 2 + span * Math.PI * 2); c.stroke(); }
                    RotationAnimation on rotation { running: root.status === "checking"; from: 0; to: 360; duration: 1000; loops: Animation.Infinite }
                }
                // the picture you chose; SDDM's own grey stand-in isn't one
                Image { id: face; anchors.fill: parent; visible: false; sourceSize: Qt.size(144, 144); fillMode: Image.PreserveAspectCrop
                        source: root.me && root.me.icon && !/\/\.?default\.face\.icon$|\/\.face\.icon$/.test(root.me.icon) ? root.me.icon : config.face ? Qt.resolvedUrl(config.face) : "" }
                Item { id: round; anchors.fill: parent; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: 36 } }
                MultiEffect { anchors.fill: parent; source: face; visible: face.status === Image.Ready; maskEnabled: true; maskSource: round }
            }
            // more than one of you: choose
            Tap {
                id: whoBtn
                anchors.horizontalCenter: parent.horizontalCenter
                visible: people.count > 0
                enabled: people.count > 1
                width: whoRow.implicitWidth + 20; height: 28
                onTapped: menu.open = menu.open === "who" ? "" : "who"
                Row { id: whoRow; anchors.centerIn: parent; spacing: 2
                      Words { font.pixelSize: 16; font.weight: Font.DemiBold
                              readonly property int h: page.now.getHours()
                              text: !root.me ? "" : root.status === "success" ? "Welcome back"
                                  : (h < 5 ? "Good night, " : h < 12 ? "Good morning, " : h < 17 ? "Good afternoon, " : "Good evening, ") + (root.me.realName || root.me.name).split(" ")[0] }
                      Glyph { visible: people.count > 1; icon: "expand_more"; size: 18 } }
            }
            TextInput {
                id: other
                visible: people.count === 0
                anchors.horizontalCenter: parent.horizontalCenter
                width: 300; horizontalAlignment: TextInput.AlignHCenter
                color: root.ink; font.family: root.font; font.pixelSize: 15
                Words { anchors.centerIn: parent; visible: other.text === ""; color: root.a(root.ink, 0.72); text: "Your user name" }
                onAccepted: input.forceActiveFocus()
                KeyNavigation.tab: input
            }

            // the pill
            Item {
                id: pill
                readonly property bool typing: root.status === "idle" || root.status === "failed"
                property real nudge: 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: nudge
                width: typing ? 300 : 48; height: 48
                Behavior on width { enabled: !root.still; NumberAnimation { duration: 320; easing.type: Easing.Bezier; easing.bezierCurve: root.ease } }
                Glass { anchors.fill: parent; radius: 24
                        edge: root.status === "failed" ? root.bad : root.a(root.ink, input.activeFocus && input.text !== "" ? 0.35 : 0.18) }
                TextInput {
                    id: input
                    anchors.fill: parent
                    opacity: 0
                    enabled: pill.typing
                    echoMode: TextInput.Password
                    maximumLength: 256
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    onAccepted: root.go()
                    Keys.onEscapePressed: { if (menu.open !== "") menu.open = ""; else text = ""; }
                    Keys.onPressed: e => { if (e.key === Qt.Key_F1) { menu.open = menu.open === "session" ? "" : "session"; e.accepted = true; } }
                    onTextChanged: if (text !== "" && root.status === "failed") { root.status = "idle"; root.message = ""; }
                    KeyNavigation.tab: sessionBtn
                }
                Words { anchors.centerIn: parent; visible: pill.typing && input.text === ""; color: root.a(root.ink, 0.72); text: "Enter password" }
                Row {
                    anchors.centerIn: parent
                    visible: pill.typing
                    Repeater {
                        model: 20
                        Item {
                            required property int index
                            readonly property bool there: index < input.text.length
                            width: there ? 15 : 0; height: 8
                            Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                            Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: root.ink; scale: parent.there ? 1 : 0
                                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } } }
                        }
                    }
                }
                Glyph { anchors.centerIn: parent; visible: root.status === "checking"; icon: "progress_activity"; color: root.a(root.ink, 0.72)
                        RotationAnimation on rotation { running: root.status === "checking"; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
                Glyph { anchors.centerIn: parent; visible: root.status === "success"; icon: "check"; color: root.good }
                Tap { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } width: 36; height: 36; focusable: false
                      visible: pill.typing && input.text !== ""; name: "Log in"; onTapped: root.go()
                      Glyph { anchors.centerIn: parent; icon: "arrow_forward"; color: root.a(root.ink, 0.72) } }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: pill; property: "nudge"; to: -12; duration: 50 }
                    NumberAnimation { target: pill; property: "nudge"; to: 10; duration: 70 }
                    NumberAnimation { target: pill; property: "nudge"; to: -6; duration: 60 }
                    NumberAnimation { target: pill; property: "nudge"; to: 3; duration: 50 }
                    NumberAnimation { target: pill; property: "nudge"; to: 0; duration: 40 }
                }
            }
            Words { anchors.horizontalCenter: parent.horizontalCenter; height: 18; font.pixelSize: 12
                    color: root.message !== "" && root.status === "failed" ? root.bad : root.a(root.ink, 0.72)
                    text: root.message !== "" ? root.message : keyboard.capsLock && root.status === "idle" ? "Caps Lock is on" : "" }
        }

        // ── bottom left: the session, and the keyboard's language if there are several ──
        Row {
            anchors { bottom: parent.bottom; left: parent.left; margins: 32 }
            opacity: root.authIn
            spacing: 8
            Tap { id: sessionBtn; width: sesRow.implicitWidth + 24; height: 36; name: "Session: " + root.sessionName
                  visible: sessions.count > 1
                  onTapped: menu.open = menu.open === "session" ? "" : "session"
                  KeyNavigation.tab: langBtn.visible ? langBtn : sleepBtn
                  Row { id: sesRow; anchors.centerIn: parent; spacing: 6
                        Glyph { icon: "desktop_windows"; size: 18; anchors.verticalCenter: parent.verticalCenter } Words { text: root.sessionName; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } } }
            Tap { id: langBtn; width: langRow.implicitWidth + 24; height: 36; name: "Keyboard layout"
                  visible: (keyboard.layouts?.length ?? 0) > 1
                  onTapped: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                  KeyNavigation.tab: sleepBtn
                  Row { id: langRow; anchors.centerIn: parent; spacing: 6
                        Glyph { icon: "keyboard"; size: 18; anchors.verticalCenter: parent.verticalCenter }
                        Words { text: (keyboard.layouts?.[keyboard.currentLayout]?.shortName ?? "").toUpperCase(); font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } } }
        }

        // ── bottom right: sleep · restart · shut down (the last two ask again) ──
        Row {
            id: power
            property string sure: ""
            anchors { bottom: parent.bottom; right: parent.right; margins: 32 }
            opacity: root.authIn
            spacing: 8
            layoutDirection: Qt.RightToLeft
            Timer { id: unsure; interval: 3000; onTriggered: power.sure = "" }
            function press(what) {
                if (what !== "suspend" && sure !== what) { sure = what; unsure.restart(); return; }
                sure = "";
                if (what === "suspend") sddm.suspend(); else if (what === "reboot") sddm.reboot(); else sddm.powerOff();
            }
            Tap { id: offBtn; visible: sddm.canPowerOff; width: 36; height: 36; name: "Shut down"; on: power.sure === "poweroff"; onTapped: power.press("poweroff"); KeyNavigation.tab: input
                  Glyph { anchors.centerIn: parent; icon: "power_settings_new"; color: offBtn.on ? root.bad : root.ink } }
            Tap { id: againBtn; visible: sddm.canReboot; width: 36; height: 36; name: "Restart"; on: power.sure === "reboot"; onTapped: power.press("reboot"); KeyNavigation.tab: offBtn
                  Glyph { anchors.centerIn: parent; icon: "restart_alt"; color: againBtn.on ? root.bad : root.ink } }
            Tap { id: sleepBtn; visible: sddm.canSuspend; width: 36; height: 36; name: "Sleep"; onTapped: power.press("suspend"); KeyNavigation.tab: againBtn
                  Glyph { anchors.centerIn: parent; icon: "bedtime" } }
            Words { visible: power.sure !== ""; height: 36; verticalAlignment: Text.AlignVCenter; font.pixelSize: 12; color: root.bad
                    text: power.sure === "reboot" ? "Press again to restart" : "Press again to shut down" }
        }

        // ── the list of sessions, or of people ──
        Item {
            id: menu
            property string open: ""        // "" | session | who
            property string was: "session"
            property int at: 0
            readonly property var list: was === "who" ? people : sessions
            onOpenChanged: if (open !== "") { was = open; at = open === "who" ? root.person : root.session; forceActiveFocus(); } else root.focusIt()
            function pick(i) { if (was === "who") { root.person = i; input.text = ""; root.message = ""; root.status = "idle"; } else root.session = i; open = ""; }
            width: 240; height: items.implicitHeight + 12
            x: was === "who" ? (parent.width - width) / 2 : 32
            y: (was === "who" ? who.y + 72 : parent.height - 32 - 36) - 8 - height + (1 - shown) * 8
            property real shown: open !== "" ? 1 : 0
            Behavior on shown { enabled: !root.still; NumberAnimation { duration: 180; easing.type: Easing.Bezier; easing.bezierCurve: root.ease } }
            opacity: shown; visible: shown > 0.01
            Keys.onEscapePressed: open = ""
            Keys.onDownPressed: at = Math.min(list.count - 1, at + 1)
            Keys.onUpPressed: at = Math.max(0, at - 1)
            Keys.onReturnPressed: pick(at)
            Keys.onEnterPressed: pick(at)
            Keys.onPressed: e => { if (e.key === Qt.Key_F1 || e.key === Qt.Key_Tab) { open = ""; e.accepted = true; } }
            Glass { anchors.fill: parent; radius: 16; shade: 0.62 }
            Column {
                id: items
                x: 6; y: 6; width: parent.width - 12
                Repeater {
                    model: menu.list.count
                    Tap {
                        id: line
                        required property int index
                        readonly property var it: menu.list.objectAt(index)
                        width: items.width; height: 36; round: 10; on: menu.at === index; focusable: false
                        name: it ? it.realName || it.name : ""
                        onEntered: menu.at = index
                        onTapped: menu.pick(index)
                        Words { anchors { left: parent.left; leftMargin: 12; right: tick.left; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; font.pixelSize: 13; text: line.name }
                        Glyph { id: tick; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } size: 18; icon: "check"
                                visible: line.index === (menu.was === "who" ? root.person : root.session) }
                    }
                }
            }
        }
    }

    // the same blurred picture at full strength, never shown itself
    Image { id: frostCopy; width: backdrop.width; height: backdrop.height; source: frost.source; fillMode: Image.PreserveAspectCrop; visible: false }

    // ── pieces ──
    component Big: Text { color: root.ink; font.family: root.font; font.pixelSize: 168; font.variableAxes: ({ "wght": 300, "ROND": 100 }); font.features: ({ "tnum": 1 }) }
    // one digit: the new one rises in as the old one leaves
    component Roll: Item {
        id: roll
        property string digit: ""
        property string old: ""
        property string now: ""
        property real t: 1
        onDigitChanged: { if (now === "" || root.still) { now = digit; return; } old = now; now = digit; turn.restart(); }
        width: Math.max(0, fresh.implicitWidth - (digit !== "" ? 5 : 0)); height: fresh.implicitHeight
        NumberAnimation { id: turn; target: roll; property: "t"; from: 0; to: 1; duration: 620; easing.type: Easing.Bezier; easing.bezierCurve: root.ease }
        Big { id: fresh; text: roll.now; opacity: roll.t; y: (1 - roll.t) * 46 }
        Big { text: roll.old; visible: roll.t < 1; opacity: 1 - Math.min(1, roll.t * 1.6); y: -roll.t * 46 }
    }
    component Words: Text { color: root.ink; font.family: root.font; font.pixelSize: 13; font.weight: Font.Medium; textFormat: Text.PlainText }
    component Glyph: Text { property string icon; property int size: 20; text: icon; color: root.ink; font.family: config.icons || "Material Symbols Rounded"; font.pixelSize: size
                            font.variableAxes: ({ "FILL": 0, "wght": 400, "opsz": 20 }); width: size; height: size; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
    component Tap: Item {
        id: tap
        property string name: ""
        property bool on: false
        property bool focusable: true
        property real round: height / 2
        default property alias inside: holder.data
        signal tapped()
        signal entered()
        activeFocusOnTab: focusable && visible
        Accessible.role: Accessible.Button; Accessible.name: name
        Keys.onReturnPressed: tapped()
        Keys.onSpacePressed: tapped()
        Rectangle { anchors.fill: parent; radius: tap.round; color: root.a(root.ink, area.pressed ? 0.24 : area.containsMouse || tap.on || tap.activeFocus ? 0.16 : 0)
                    border.width: tap.activeFocus ? 1 : 0; border.color: root.a(root.ink, 0.5)
                    Behavior on color { ColorAnimation { duration: 120 } } }
        Item { id: holder; anchors.fill: parent }
        // under the pointer only when it moves: a menu opening beneath it doesn't choose for you
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; enabled: tap.enabled; onPositionChanged: tap.entered(); onClicked: tap.tapped() }
    }
    // frosted glass: the same place of the blurred picture, rounded, with a shade over it
    component Glass: Item {
        id: glass
        property real radius: 24
        property real shade: 0.5
        property color edge: root.a(root.ink, 0.18)
        Item {
            id: cut
            anchors.fill: parent
            layer.enabled: true
            visible: false
            ShaderEffectSource {
                width: glass.width; height: glass.height
                sourceItem: frostCopy
                sourceRect: { glass.width; glass.height; root.authIn; page.lift; pill.nudge; menu.shown; menu.was; who.y; const p = glass.mapToItem(root, 0, 0); return Qt.rect(p.x - backdrop.x, p.y - backdrop.y, glass.width, glass.height); }
            }
            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, glass.shade) }
        }
        Item { id: shape; anchors.fill: parent; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: glass.radius } }
        MultiEffect { anchors.fill: parent; source: cut; maskEnabled: true; maskSource: shape; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
        Rectangle { anchors.fill: parent; radius: glass.radius; color: "transparent"; border.width: 1; border.color: glass.edge; Behavior on border.color { ColorAnimation { duration: 160 } } }
    }
}

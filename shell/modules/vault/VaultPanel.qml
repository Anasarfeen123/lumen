// Passwords (Ctrl+Super+K, services/Vault.qml), from under the island.
//   list   type to find; what fits the window you came from is first
//          Enter copies the password · Ctrl+Enter types name and password into that window
//          Ctrl+B copies the name · Ctrl+T the code · → opens it · Ctrl+N a new one
//   passkey  a site in the browser asks to save one, or to sign in with one
//   entry  see, change, delete · new  with a made-up password, or a code's QR from the screen
// Esc steps back, then closes.
import QtQuick
import QtQuick.Controls.Basic as QQC
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property bool showing: Vault.open && (Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? ""))
    property string stage: "list"           // list | entry | edit | more | rekey | passkey
    property var target: null
    property int current: 0
    property bool sure: false
    property bool dropping: false
    property string from: ""                // the window you came from
    property double now: Date.now()
    property string newOtp: ""
    property string warned: ""              // the entry you were told belongs to another site

    visible: panel.retained
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-vault"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: showing ? null : nothing
    Region { id: nothing }

    onShowingChanged: {
        if (!showing) { key.text = ""; again.text = ""; fPass.text = ""; rOld.text = ""; rNew.text = ""; rAgain.text = ""; return; }
        const w = Hyprland.activeToplevel, title = w?.title ?? "";
        from = title.toLowerCase(); warned = "";
        Vault.where = null;
        if (/librewolf|firefox/i.test(w?.lastIpcObject?.class || w?.wayland?.appId || "")) Vault.ask({ do: "where", title });
        find.text = ""; current = 0; target = null; sure = false; stage = Vault.pass ? "passkey" : "list";
        if (Vault.scanned) fromScan();
        focusSoon.restart();
    }
    Component.onCompleted: if (Vault.pass) { askedFor = Vault.pass.n; asked = Date.now(); }
    Timer { id: focusSoon; interval: 1; onTriggered: win.focusIt() }
    function focusIt() {
        if (Vault.state === "locked" || Vault.state === "none") key.input.forceActiveFocus();
        else if (stage === "passkey") { if (mine.visible) mine.input.forceActiveFocus(); else panel.forceActiveFocus(); }
        else if (stage === "list") find.input.forceActiveFocus();
        else if (stage === "rekey") rOld.input.forceActiveFocus();
        else if (stage === "edit") fTitle.input.forceActiveFocus();
        else panel.forceActiveFocus();
    }
    Connections {
        target: Vault
        function onPassChanged() {
            if (!Vault.pass) { win.askedFor = 0; win.asking = false; if (win.stage === "passkey" && win.showing) win.stage = "list"; return; }
            if (win.askedFor === Vault.pass.n) return;       // the same one, now being signed
            win.askedFor = Vault.pass.n; win.current = 0; win.asking = false; win.asked = Date.now(); mine.text = ""; Verify.stop();
            if (win.showing) { win.stage = "passkey"; focusSoon.restart(); }
        }
        function onStateChanged() {
            focusSoon.restart();
            if (Vault.state === "locked" && Vault.face && Verify.byItself && win.showing) Vault.ask({ do: "face" });
        }
        function onScannedChanged() { if (Vault.scanned && win.showing) win.fromScan(); }
        function onSaved(id) { win.target = Vault.entries.find(e => e.id === id) ?? null; win.stage = win.target ? "entry" : "list"; focusSoon.restart(); }
        function onRekeyed() { win.stage = "list"; focusSoon.restart(); }
        function onMadeChanged() { if (Vault.made) fPass.text = Vault.made; }
    }
    Timer { running: win.showing && Vault.state === "open"; interval: 250; repeat: true; triggeredOnStart: true; onTriggered: win.now = Date.now() }

    function fits(e) {
        const at = Vault.where ? Vault.placeOf(Vault.where.site) : "", mine = Vault.hostOf(e.url);
        // the address is known: only that decides, unless the entry has none
        if (at && mine) return Vault.placeOf(mine) === at;
        if (from === "") return false;
        const host = mine.split(".")[0], t = e.title.toLowerCase();
        if (at) return t.length > 2 && at.split(".")[0] === t.replace(/\s/g, "");
        return (t.length > 2 && from.includes(t)) || (host.length > 2 && from.includes(host));
    }
    readonly property var rows: {
        const q = find.text.trim().toLowerCase();
        const l = Vault.entries.filter(e => !q || (e.title + " " + e.user + " " + e.url).toLowerCase().includes(q));
        const exact = e => Vault.hostOf(e.url) === Vault.where?.site, good = l.filter(fits);
        return q ? l : good.filter(exact).concat(good.filter(e => !exact(e)), l.filter(e => !good.includes(e)));
    }
    onRowsChanged: current = Math.min(current, Math.max(0, rows.length - 1))
    // ── a passkey ──
    readonly property var pass: Vault.pass
    readonly property var keys: pass?.ask === "get" ? Vault.fitting(pass) : []
    property bool asking: false             // is it you?
    property double asked: 0
    property int askedFor: 0
    function go() {
        // it opened by itself: an Enter meant for the page isn't an answer
        if (!pass || pass.sent || Date.now() - asked < 700) return;
        if (pass.uv && Date.now() - Vault.proved > 110000) {
            if (asking) return;
            asking = true; focusSoon.restart();
            if (Verify.faceReady) Verify.face(yes);
            return;
        }
        Vault.approve(keys[Math.min(current, keys.length - 1)]?.id);
    }
    function yes() { if (!asking) return; asking = false; Vault.proved = Date.now(); go(); }

    readonly property var at: stage === "entry" ? target : rows[current]

    function openEntry(e) { if (!e) return; target = e; sure = false; dropping = false; Vault.error = ""; Vault.shown = null; stage = "entry"; panel.forceActiveFocus(); }
    function edit(e) {
        target = e; newOtp = "";
        fTitle.text = e?.title ?? ""; fUser.text = e?.user ?? ""; fUrl.text = e?.url ?? ""; fPass.text = ""; fOtp.text = "";
        stage = "edit"; focusSoon.restart();
        if (!e) Vault.ask({ do: "make", length: 20 });
    }
    // A new one, for the page you're on
    function fresh() {
        edit(null);
        if (!Vault.where) return;
        const n = Vault.placeOf(Vault.where.site).split(".")[0];
        fUrl.text = "https://" + Vault.where.site;
        fTitle.text = n.charAt(0).toUpperCase() + n.slice(1);
    }
    function fromScan() {
        const s = Vault.scanned; Vault.scanned = null;
        // a code for something you already have goes there
        const have = Vault.entries.find(e => !e.code && e.title.toLowerCase() === s.title.toLowerCase());
        edit(have ?? null);
        if (!have) { fTitle.text = s.title; fUser.text = s.user; }
        newOtp = s.otp;
    }
    function save() {
        const r = { do: "save", title: fTitle.text.trim(), user: fUser.text.trim(), url: fUrl.text.trim(), password: fPass.text };
        if (target) r.id = target.id;
        if (newOtp || fOtp.text.trim()) r.otp = newOtp || fOtp.text.trim();
        Vault.made = ""; Vault.ask(r);
    }
    function rekey() {
        if (Vault.busy) return;
        if (rNew.text !== rAgain.text) { Vault.error = "They're not the same"; return; }
        Vault.ask({ do: "rekey", old: rOld.text, password: rNew.text });
        rOld.text = "";
    }
    function back() {
        if (stage === "list" || stage === "passkey") Vault.hide();
        else { stage = stage === "edit" && target ? "entry" : stage === "rekey" ? "more" : "list"; Vault.shown = null; Vault.made = ""; Vault.error = ""; focusSoon.restart(); }
    }
    function keysFor(e) {
        const ctrl = e.modifiers & Qt.ControlModifier, a = win.at;
        if (e.key === Qt.Key_Escape) win.back();
        else if (win.stage === "passkey" && Vault.state === "open") {
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (!e.isAutoRepeat) win.go(); }
            else if (e.key === Qt.Key_Down) win.current = Math.min(win.keys.length - 1, win.current + 1);
            else if (e.key === Qt.Key_Up) win.current = Math.max(0, win.current - 1);
            else return;
        }
        else if (ctrl && e.key === Qt.Key_N && Vault.state === "open" && win.stage === "list") win.fresh();
        else if (Vault.state !== "open" || !["list", "entry"].includes(win.stage) || !a) return;
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (ctrl) typeInto(a); else if (a.password || a.code) copyAndGo(a, a.password ? "password" : "code"); else if (win.stage === "list") openEntry(a); }
        else if (ctrl && e.key === Qt.Key_B) copyAndGo(a, "user");
        else if (ctrl && e.key === Qt.Key_T) copyAndGo(a, "code");
        else if (win.stage === "list" && e.key === Qt.Key_Down) win.current = Math.min(win.rows.length - 1, win.current + 1);
        else if (win.stage === "list" && e.key === Qt.Key_Up) win.current = Math.max(0, win.current - 1);
        else if (win.stage === "list" && e.key === Qt.Key_Right && find.input.cursorPosition === find.text.length) win.openEntry(a);
        else return;
        e.accepted = true;
    }
    function copyAndGo(e, what) { Vault.copy(e.id, what); Vault.hide(); }
    // Its code is on the clipboard for the next page
    function typeInto(e) {
        const mine = Vault.hostOf(e.url), w = Vault.where;
        if (w?.sure && mine && Vault.placeOf(mine) !== Vault.placeOf(w.site) && warned !== e.id) {
            warned = e.id;
            Vault.error = "This one is for " + mine + ", and the page is " + w.site + ". Again to type it anyway.";
            return;
        }
        Vault.error = "";
        Vault.type(e.id, "login"); if (e.code) Vault.copy(e.id, "code");
    }

    MouseArea { anchors.fill: parent; onClicked: Vault.hide() }

    MotionSurface {
        id: panel
        shown: win.showing
        motionStyle: "popup"; motionOrigin: Item.Top
        level: "panel"; radius: Theme.radius.lg
        width: Math.min(520, win.width - 64)
        height: content.implicitHeight + Theme.space.s4 * 2
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.edgeGap + Theme.barHeight + Theme.space.s3
        Behavior on height { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.withAlpha(Theme.bg, 0.55) }
        MouseArea { anchors.fill: parent }
        Keys.onPressed: e => win.keysFor(e)

        Column {
            id: content
            x: Theme.space.s4; y: Theme.space.s4
            width: parent.width - Theme.space.s4 * 2
            spacing: Theme.space.s3

            // ── header ──
            Item {
                width: parent.width; height: 30
                HoverTarget { id: backBtn; visible: !["list", "passkey"].includes(win.stage) && Vault.state === "open"; width: 28; height: 28; anchors.verticalCenter: parent.verticalCenter; onClicked: win.back()
                              LIcon { anchors.centerIn: parent; icon: "arrow_back"; size: 18; color: Theme.textMuted } }
                LText { role: "heading"; textFormat: Text.PlainText; elide: Text.ElideRight
                        anchors { left: backBtn.visible ? backBtn.right : parent.left; leftMargin: backBtn.visible ? Theme.space.s2 : 0; right: tools.left; verticalCenter: parent.verticalCenter }
                        text: win.stage === "passkey" && win.pass ? (win.pass.ask === "make" ? "Save a passkey" : win.pass.ask === "get" ? "Sign in with a passkey" : "Use Passwords?")
                              : Vault.state !== "open" || win.stage === "list" ? (Vault.state === "open" && Vault.where ? "Passwords for " + Vault.where.site : "Passwords") : win.stage === "more" ? "Settings" : win.stage === "rekey" ? "Master password" : win.target?.title ?? "New" }
                Row {
                    id: tools
                    visible: Vault.state === "open" && win.stage === "list"
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Tool { icon: "add"; tip: "New"; onClicked: win.fresh() }
                    Tool { icon: "qr_code_scanner"; tip: "Add a code from a QR on the screen"; onClicked: { Vault.open = false; Vault.ask({ do: "scan" }); } }
                    Tool { icon: "lock"; tip: "Lock now"; onClicked: { Vault.lock(); Vault.hide(); } }
                    Tool { icon: "settings"; tip: "Settings"; onClicked: { win.stage = "more"; panel.forceActiveFocus(); } }
                }
            }

            // ── a site asks ──
            Column {
                visible: win.stage === "passkey" && !!win.pass
                width: parent.width; spacing: Theme.space.s3
                LText { visible: !!win.pass?.rp; width: parent.width; elide: Text.ElideMiddle; textFormat: Text.PlainText; role: "bodyStrong"; text: win.pass?.rp ?? "" }
                LText { visible: win.pass?.ask === "touch"; width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; text: "Your browser asks which security key to use." }
                Item {
                    visible: Vault.state === "open" && win.pass?.ask === "make"
                    width: parent.width; height: 40
                    Letter { id: who; name: win.pass?.user || win.pass?.display || "?" }
                    LText { anchors { left: who.right; leftMargin: Theme.space.s3; right: parent.right; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; textFormat: Text.PlainText; text: win.pass?.user || win.pass?.display || "Your account" }
                }
                Column {
                    visible: Vault.state === "open" && win.keys.length > 0
                    width: parent.width; spacing: 2
                    Repeater {
                        model: win.keys.slice(0, 8)
                        HoverTarget {
                            id: kr
                            required property var modelData
                            required property int index
                            width: parent.width; height: 48; radius: Theme.radius.sm
                            highlighted: win.keys.length > 1 && win.current === index
                            onClicked: { win.current = index; if (win.keys.length > 1) win.go(); }
                            Letter { id: kl; x: 8; name: kr.modelData.passkey.user || kr.modelData.title }
                            LText { anchors { left: kl.right; leftMargin: Theme.space.s3; right: parent.right; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; textFormat: Text.PlainText; text: kr.modelData.passkey.user || kr.modelData.title }
                        }
                    }
                }
                LField { id: mine; visible: win.asking && Vault.state === "open"; width: parent.width; implicitHeight: 42; icon: "key"; clearOnAccept: false
                         placeholder: Verify.state === "looking" ? "Looking for you… or your login password" : "Your login password"
                         input.echoMode: TextInput.Password; input.inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                         input.Keys.onEscapePressed: win.back()
                         onAccepted: t => { Verify.password(t, win.yes); text = ""; } }
                LText { visible: mine.visible && Verify.message !== ""; role: "caption"; color: Theme.error; text: Verify.message }
                Row {
                    visible: Vault.state === "open" || win.pass?.ask === "touch"
                    spacing: Theme.space.s2
                    Btn { visible: !win.asking; icon: "passkey"; text: win.pass?.ask === "make" ? "Save" : "Continue"; primary: true; onClicked: win.go() }
                    Btn { icon: "close"; text: "Cancel"; onClicked: Vault.hide() }
                }
            }

            // ── not there yet ──
            Column {
                visible: Vault.state === "missing"
                width: parent.width; spacing: Theme.space.s3
                LText { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; text: "One package is needed first: python3-pykeepass, from Fedora." }
                Btn { icon: "terminal"; text: "Install"; primary: true; onClicked: { Vault.hide(); Quickshell.execDetached(["kitty", "--title", "Install python3-pykeepass", "sh", "-c", "sudo dnf install python3-pykeepass; printf 'Press Enter to close… '; read _"]); } }
            }
            // ── locked, or new ──
            Column {
                visible: (Vault.state === "locked" || Vault.state === "none") && win.pass?.ask !== "touch"
                width: parent.width; spacing: Theme.space.s3
                LText { visible: Vault.state === "none"; width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary
                        text: "Choose one password to remember. It opens all the others, and nobody can recover it for you, so write it down somewhere safe." }
                LField { id: key; width: parent.width; implicitHeight: 42; icon: "key"; clearOnAccept: false; placeholder: Vault.state === "none" ? "A long password or a few words" : "Your master password"
                         input.echoMode: TextInput.Password; input.inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                         onAccepted: t => { if (Vault.state === "none") again.input.forceActiveFocus(); else { Vault.ask({ do: "unlock", password: t, remember: Vault.face }); text = ""; } } }
                LField { id: again; visible: Vault.state === "none"; width: parent.width; implicitHeight: 42; icon: "key"; clearOnAccept: false; placeholder: "Again"
                         input.echoMode: TextInput.Password; input.inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                         onAccepted: t => { if (t !== key.text) { Vault.error = "They're not the same"; return; } Vault.ask({ do: "create", password: t }); key.text = ""; text = ""; } }
                Btn { visible: Vault.state === "locked" && Vault.face && Verify.faceReady; icon: "face"; text: Vault.busy ? "Looking for you…" : "Use Face ID"; onClicked: if (!Vault.busy) Vault.ask({ do: "face" }) }
            }
            LText { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.error; text: Vault.error || (Vault.faceMissed ? "Didn't recognise you" : "") }

            // ── list ──
            LField { id: find; visible: Vault.state === "open" && win.stage === "list"; width: parent.width; implicitHeight: 40; icon: "search"; placeholder: "Find"; clearOnAccept: false
                     input.Keys.forwardTo: [panel] }
            LText { visible: Vault.state === "open" && win.stage === "list" && win.rows.length === 0; color: Theme.textMuted
                    text: find.text ? "Nothing with that name" : "Nothing here yet" }
            ListView {
                id: list
                visible: Vault.state === "open" && win.stage === "list" && win.rows.length > 0
                width: parent.width; height: Math.min(contentHeight, 7 * 54)
                clip: true; spacing: 2
                model: win.rows
                currentIndex: win.current
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                boundsBehavior: Flickable.StopAtBounds
                SmoothScroll { view: list }
                QQC.ScrollBar.vertical: QQC.ScrollBar { policy: list.contentHeight > list.height ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }
                delegate: HoverTarget {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property var code: Vault.codes[modelData.id] ?? null
                    width: list.width - 8; height: 52; radius: Theme.radius.sm
                    highlighted: win.current === index
                    onClicked: { win.current = index; win.openEntry(modelData); }
                    Letter { id: letter; x: 8; name: row.modelData.title }
                    Column {
                        anchors { left: letter.right; leftMargin: Theme.space.s3; right: ends.left; rightMargin: Theme.space.s2; verticalCenter: parent.verticalCenter }
                        LText { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: row.modelData.title }
                        LText { visible: text !== ""; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; role: "caption"; color: Theme.textMuted; text: row.modelData.user }
                    }
                    Row {
                        id: ends
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        Code { visible: !!row.code; code: row.code; anchors.verticalCenter: parent.verticalCenter; onClicked: win.copyAndGo(row.modelData, "code") }
                        Tool { visible: row.modelData.password; icon: "content_copy"; opacity: row.containsMouse || containsMouse || row.highlighted ? 1 : 0; onClicked: win.copyAndGo(row.modelData, "password") }
                    }
                }
            }

            // ── one ──
            Column {
                visible: Vault.state === "open" && win.stage === "entry"
                width: parent.width; spacing: 2
                Line { label: "Name"; value: win.target?.user ?? ""; copies: "user" }
                Line { label: "Password"; visible: win.target?.password ?? false; mono: true; copies: "password"
                       value: Vault.shown?.id === win.target?.id ? Vault.shown?.password ?? "" : "••••••••••"
                       Tool { icon: Vault.shown ? "visibility_off" : "visibility"; onClicked: { if (Vault.shown) Vault.shown = null; else Vault.ask({ do: "show", id: win.target.id }); } } }
                Line { label: "Passkey"; value: win.target?.passkey?.rp ?? ""
                       Tool { icon: win.dropping ? "delete_forever" : "delete"; tip: win.dropping ? "Really remove it" : "Remove the passkey"
                              onClicked: { if (!win.dropping) { win.dropping = true; Vault.error = "Without it you can't sign in with a passkey there. Again to remove it."; return; }
                                           Vault.ask({ do: "pass_drop", id: win.target.id }); win.dropping = false; win.stage = "list"; focusSoon.restart(); } } }
                Line { label: "Code"; visible: !!Vault.codes[win.target?.id ?? ""]; value: " "; copies: "code"
                       Code { code: Vault.codes[win.target?.id ?? ""] ?? null; anchors.verticalCenter: parent?.verticalCenter; onClicked: win.copyAndGo(win.target, "code") } }
                Line { label: "Website"; value: win.target?.url ?? ""
                       Tool { icon: "open_in_new"; onClicked: { const u = win.target.url; Vault.hide(); Qt.openUrlExternally(/^\w+:\/\//.test(u) ? u : "https://" + u); } } }
                Line { label: "Notes"; visible: Vault.shown?.id === win.target?.id && value !== ""; value: Vault.shown?.notes ?? "" }
                Item { width: 1; height: Theme.space.s2 }
                Row {
                    spacing: Theme.space.s2
                    Btn { visible: win.target?.password ?? false; icon: "keyboard"; text: "Type it in"; primary: true; onClicked: win.typeInto(win.target) }
                    Btn { icon: "edit"; text: "Change"; onClicked: win.edit(win.target) }
                    Btn { icon: "delete"; text: win.sure ? "Really delete" : "Delete"; danger: win.sure
                          onClicked: { if (!win.sure) { win.sure = true; return; } Vault.ask({ do: "remove", id: win.target.id }); win.stage = "list"; focusSoon.restart(); } }
                }
            }

            // ── new, or a change ──
            Column {
                visible: Vault.state === "open" && win.stage === "edit"
                width: parent.width; spacing: Theme.space.s2
                LField { id: fTitle; width: parent.width; implicitHeight: 40; icon: "label"; placeholder: "What it's for"; clearOnAccept: false; onAccepted: win.save() }
                LField { id: fUser; width: parent.width; implicitHeight: 40; icon: "person"; placeholder: "Your name or email there"; clearOnAccept: false; onAccepted: win.save() }
                Item {
                    width: parent.width; height: 40
                    LField { id: fPass; anchors { left: parent.left; right: dice.left; rightMargin: 4 } implicitHeight: 40; icon: "key"; clearOnAccept: false; onAccepted: win.save()
                             placeholder: win.target?.password ? "Password (as it is)" : "Password"; input.font.family: Theme.fontMono }
                    Tool { id: dice; anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "casino"; tip: "Make one up"; onClicked: { Vault.made = ""; Vault.ask({ do: "make", length: 20 }); } }
                }
                LField { id: fUrl; width: parent.width; implicitHeight: 40; icon: "link"; placeholder: "Website"; clearOnAccept: false; onAccepted: win.save() }
                Item {
                    width: parent.width; height: 40
                    LField { id: fOtp; anchors { left: parent.left; right: scan.left; rightMargin: 4 } implicitHeight: 40; icon: "timer"; clearOnAccept: false; onAccepted: win.save()
                             placeholder: win.newOtp ? "Code ready to save" : win.target?.code ? "Sign-in code (as it is)" : "Setup key for sign-in codes" }
                    Tool { id: scan; anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "qr_code_scanner"; tip: "Read its QR from the screen"; onClicked: { Vault.open = false; Vault.ask({ do: "scan" }); } }
                }
                Btn { icon: "check"; text: "Save"; primary: true; onClicked: win.save() }
            }

            // ── another master password ──
            Column {
                visible: Vault.state === "open" && win.stage === "rekey"
                width: parent.width; spacing: Theme.space.s2
                Secret { id: rOld; placeholder: "The one you have now"; onAccepted: rNew.input.forceActiveFocus() }
                Secret { id: rNew; placeholder: "A long password or a few words"; onAccepted: rAgain.input.forceActiveFocus() }
                Secret { id: rAgain; placeholder: "Again"; onAccepted: win.rekey() }
                LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted; text: "Write it down somewhere safe: nobody can recover it. Your phone will ask for it too." }
                Btn { icon: "check"; text: "Change it"; primary: true; onClicked: win.rekey() }
            }

            // ── settings ──
            Column {
                visible: Vault.state === "open" && win.stage === "more"
                width: parent.width; spacing: Theme.space.s2
                Item {
                    width: parent.width; height: 52
                    visible: Verify.faceReady
                    Column { anchors { left: parent.left; right: sw.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                             LText { text: "Open with Face ID" }
                             LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted; text: "Keeps the master password in your login keyring, where other programs you run could read it" } }
                    LSwitch { id: sw; anchors { right: parent.right; verticalCenter: parent.verticalCenter } checked: Vault.face; onToggled: Vault.ask({ do: "remember", on: !checked }) }
                }
                Item {
                    width: parent.width; height: 52
                    Column { anchors { left: parent.left; right: pks.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                             LText { text: "Passkeys in your browser" }
                             LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Vault.keys === "failed" ? Theme.error : Theme.textMuted
                                     text: Vault.keys === "failed" ? "It stopped. Switch it off and on again" : Vault.keys === "setup" ? "Needs your login password once, in a terminal" : "Sites see Passwords as a security key" } }
                    Row {
                        id: pks
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: Theme.space.s2
                        Btn { visible: Vault.keys === "setup"; icon: "terminal"; text: "Set up"; onClicked: { Vault.hide(); Vault.setUpKeys(); } }
                        LSwitch { anchors.verticalCenter: parent.verticalCenter; checked: Vault.passkeys; onToggled: Persist.data.vaultPasskeys = !checked }
                    }
                }
                Item {
                    width: parent.width; height: 40
                    LText { anchors.verticalCenter: parent.verticalCenter; text: "Lock after" }
                    Segmented { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 260
                                options: [{ id: "1", label: "1 min" }, { id: "5", label: "5 min" }, { id: "30", label: "30 min" }]; current: String(Persist.data.vaultLock ?? 5); onPicked: id => Persist.data.vaultLock = Number(id) }
                }
                Item {
                    width: parent.width; height: 40
                    LText { anchors.verticalCenter: parent.verticalCenter; text: "Master password" }
                    Btn { anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "key"; text: "Change"; onClicked: { Vault.error = ""; win.stage = "rekey"; focusSoon.restart(); } }
                }
                Row {
                    spacing: Theme.space.s2
                    Btn { icon: "upload_file"; text: "Bring in a browser's passwords"; onClicked: { Vault.open = false; pick.running = true; } }
                    Btn { icon: "folder"; text: "Show the file"; onClicked: { const f = Vault.file; Vault.hide(); Quickshell.execDetached(["dolphin", "--select", f]); } }
                }
                LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted
                        text: "In the browser, export passwords to a CSV file and choose it here. Delete that file afterwards: anyone can read it." }
            }
        }
    }
    Process {
        id: pick
        command: ["sh", "-c", 'if command -v kdialog >/dev/null; then kdialog --title "Passwords from a browser" --getopenfilename "$HOME/Downloads" "*.csv"; else zenity --file-selection --filename="$HOME/Downloads/"; fi 2>/dev/null']
        stdout: StdioCollector { onStreamFinished: if (text.trim()) Vault.ask({ do: "import", path: text.trim() }); else Vault.open = true }
    }

    component Secret: LField { width: parent?.width ?? 0; implicitHeight: 40; icon: "key"; clearOnAccept: false
                               input.echoMode: TextInput.Password; input.inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText }
    component Tool: HoverTarget { id: tl; property string icon; property string tip: ""; width: 32; height: 32
                                  Accessible.role: Accessible.Button; Accessible.name: tip || icon
                                  LIcon { anchors.centerIn: parent; icon: tl.icon; size: 18; color: Theme.textSecondary } }
    component Btn: HoverTarget {
        id: bt
        property string icon
        property string text
        property bool primary: false
        property bool danger: false
        width: br.implicitWidth + 28; height: 34
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: bt.primary ? Theme.accent : Theme.withAlpha(Theme.text, 0.06); border.width: bt.primary ? 0 : 1; border.color: bt.danger ? Theme.error : Theme.border }
        Row { id: br; anchors.centerIn: parent; spacing: 6
              LIcon { icon: bt.icon; size: 16; color: bt.primary ? Theme.accentInk : bt.danger ? Theme.error : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
              LText { text: bt.text; color: bt.primary ? Theme.accentInk : bt.danger ? Theme.error : Theme.text; anchors.verticalCenter: parent.verticalCenter } }
    }
    component Letter: Rectangle { property string name; width: 34; height: 34; radius: Theme.radius.sm; anchors.verticalCenter: parent?.verticalCenter; color: Theme.withAlpha(Theme.text, 0.07)
                                  LText { anchors.centerIn: parent; role: "bodyStrong"; color: Theme.textSecondary; text: (parent.name || "?").charAt(0).toUpperCase() } }
    // 123 456 and the time it has left
    component Code: HoverTarget {
        id: cd
        property var code: null
        readonly property real remains: code ? Math.max(0, (code.until - win.now) / 1000) : 0
        width: digits.implicitWidth + 40; height: 32
        LText { id: digits; x: 10; anchors.verticalCenter: parent.verticalCenter; font.family: Theme.fontMono; role: "bodyStrong"; color: cd.remains < 6 ? Theme.warning : Theme.text
                text: { const c = cd.code?.code ?? "", h = Math.ceil(c.length / 2); return c.slice(0, h) + " " + c.slice(h); } }
        LText { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } role: "caption"; color: Theme.textMuted; text: Math.ceil(cd.remains) }
    }
    component Line: Item {
        id: ln
        property string label
        property string value
        property string copies: ""
        property bool mono: false
        default property alias extra: more.data
        visible: value !== ""
        width: parent.width; height: Math.max(42, val.implicitHeight + 16)
        LText { id: lab; width: 84; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.textMuted; text: ln.label }
        LText { id: val; anchors { left: lab.right; right: more.left; verticalCenter: parent.verticalCenter } wrapMode: Text.WrapAnywhere; textFormat: Text.PlainText; text: ln.value; font.family: ln.mono ? Theme.fontMono : Theme.fontUi }
        Row { id: more; anchors { right: ln.copies !== "" ? cp.left : parent.right; verticalCenter: parent.verticalCenter } }
        Tool { id: cp; visible: ln.copies !== ""; width: visible ? 32 : 0; anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "content_copy"; onClicked: win.copyAndGo(win.target, ln.copies) }
    }
}

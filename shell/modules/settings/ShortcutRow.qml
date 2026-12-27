// One shortcut in Settings → Keyboard. Click its keys, press others, done.
//   Esc leaves it as it was · Backspace: no shortcut
// Taken keys are only handed over after you say so.
import QtQuick
import qs.theme
import qs.components
import qs.services

SetRow {
    id: root
    required property var bind          // services/Keybinds.sections[].binds[]
    required property var sheet         // the page: { editing, listening }

    readonly property bool mine: sheet.editing === bind.id
    readonly property bool listening: mine && sheet.listening
    property string wanted: ""          // keys that belong to something else, waiting for a yes
    property string holder: ""
    property string verb: "set"
    property string trouble: ""

    minHeight: 42
    title: bind.desc
    description: !mine ? "" : trouble !== "" ? trouble
               : holder !== "" ? Keybinds.caps(wanted).join(" + ") + " is “" + holder + "” now"
               : listening ? "Esc to cancel, Backspace for no shortcut" : ""
    onMineChanged: if (!mine) { wanted = ""; holder = ""; trouble = ""; }

    function listen() { wanted = ""; holder = ""; trouble = ""; sheet.editing = bind.id; sheet.listening = true; catcher.forceActiveFocus(); }
    function done() { sheet.listening = false; sheet.editing = ""; }
    function back() { done(); keysButton.forceActiveFocus(); }
    Component.onCompleted: if (sheet.last === bind.id) keysButton.forceActiveFocus()
    function ask(v, keys, take) { verb = v; wanted = keys; Keybinds.change(v, bind.id, v === "set" ? keys : "", take); }

    Connections {
        target: Keybinds
        enabled: root.mine
        function onAnswered(id, r) {
            if (id !== root.bind.id) return;
            if (r.ok) { root.done(); return; }
            if (r.holder) { root.holder = r.holder; root.sheet.listening = false; yes.forceActiveFocus(); return; }
            root.trouble = r.error ?? "";
        }
    }

    Row {
        spacing: Theme.space.s2

        Button { id: yes; visible: root.mine && root.holder !== ""; primary: true; text: "Use it here"; onActivated: root.ask(root.verb, root.wanted, true) }
        Button { visible: root.mine && root.holder !== ""; text: "Cancel"; onActivated: root.back() }

        IconButton {
            visible: !!root.bind.changed && !root.mine
            anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26
            icon: "restart_alt"
            Accessible.role: Accessible.Button
            Accessible.name: "Back to Lumen's own keys"
            onActivated: {
                root.sheet.editing = root.bind.id;
                root.ask("reset", Keybinds.actions.find(a => a.main && a.id === root.bind.id)?.def ?? "", false);
            }
        }

        HoverTarget {
            id: keysButton
            visible: root.holder === ""
            anchors.verticalCenter: parent.verticalCenter
            enabled: !!root.bind.can
            width: (root.listening ? prompt.implicitWidth : caps.implicitWidth) + 12
            height: 28
            radius: Theme.radius.sm
            activeFocusOnTab: !!root.bind.can
            acceptedButtons: Qt.LeftButton
            Accessible.role: Accessible.Button
            Accessible.name: "Change the keys for " + root.bind.desc
            onClicked: root.listen()
            Keys.onReturnPressed: root.listen()
            Keys.onSpacePressed: root.listen()
            Rectangle {
                anchors.fill: parent; radius: parent.radius
                color: "transparent"
                border.width: root.listening || parent.activeFocus ? 2 : 0
                border.color: Theme.accent
            }
            LText { id: prompt; anchors.centerIn: parent; visible: root.listening; leftPadding: Theme.space.s2; rightPadding: Theme.space.s2; color: Theme.accent; text: "Press the new keys" }
            Row {
                id: caps
                anchors.centerIn: parent
                visible: !root.listening
                spacing: 4
                LText { visible: root.bind.keys.length === 0; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.textMuted; text: "No shortcut" }
                Repeater {
                    model: root.bind.keys
                    delegate: Rectangle {
                        required property string modelData
                        height: 26
                        width: Math.max(26, capLabel.implicitWidth + 14)
                        radius: Theme.radius.xs
                        color: Theme.withAlpha(Theme.text, 0.07)
                        border.width: 1
                        border.color: Theme.border
                        // a keycap's bottom edge
                        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 } height: 2; radius: 1
                                    color: Theme.withAlpha("black", 0.25) }
                        LText { id: capLabel; anchors.centerIn: parent; role: "caption"; color: Theme.text; text: modelData }
                    }
                }
            }
            Item {
                id: catcher
                onActiveFocusChanged: if (!activeFocus && root.listening) root.done()
                Keys.onPressed: event => {
                    event.accepted = true;
                    if (event.isAutoRepeat || !root.listening) return;
                    const bare = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier | Qt.ShiftModifier));
                    if (bare && event.key === Qt.Key_Escape) { root.back(); return; }
                    if (bare && event.key === Qt.Key_Backspace) { root.ask("clear", "", false); return; }
                    const keys = Keybinds.pressed(event.key, event.modifiers, event.nativeScanCode);
                    if (keys) { root.trouble = ""; root.ask("set", keys, false); }
                }
            }
        }
    }
}

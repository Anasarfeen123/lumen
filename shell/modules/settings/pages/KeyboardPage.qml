// Keyboard & Gestures — every shortcut, live from Hyprland (services/Keybinds),
// so this page is always exactly what your keys do. Type to filter; click a
// shortcut and press other keys to change it (ShortcutRow, scripts/shortcuts.py).
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page

    property string filter: ""
    readonly property var shown: {
        const q = filter.trim().toLowerCase();
        const all = Keybinds.sections;
        if (q === "") return all;
        return all.map(s => ({ title: s.title, binds: s.binds.filter(b =>
                    b.desc.toLowerCase().includes(q) || b.keys.join(" ").toLowerCase().includes(q) || s.title.toLowerCase().includes(q)) }))
                  .filter(s => s.binds.length > 0);
    }
    Component.onCompleted: Keybinds.refresh()

    // The one being changed. While it waits for keys, Hyprland's own shortcuts
    // hold still, so pressing one here doesn't also do it.
    property string editing: ""
    property bool listening: false
    // A change draws the list again: stay at the same place, with its keys focused
    property string last: ""
    property real keepY: -1
    Connections {
        target: Keybinds
        function onAnswered(id, r) { if (r.ok) { page.last = id; page.keepY = page.contentY; } }
        function onSectionsChanged() {
            if (page.keepY < 0) return;
            const y = page.keepY;
            page.keepY = -1;
            Qt.callLater(() => { page.contentY = Math.max(0, Math.min(y, page.contentHeight - page.height)); page.last = ""; });
        }
    }
    ShortcutInhibitor { window: page.QsWindow.window; enabled: page.listening }
    onVisibleChanged: if (!visible) { editing = ""; listening = false; }
    onFilterChanged: { editing = ""; listening = false; }

    Row {
        width: parent.width
        spacing: Theme.space.s3

        // Filter
        Rectangle {
            width: parent.width - cheat.width - parent.spacing - (undo.visible ? undo.width + parent.spacing : 0)
            height: 40
            radius: height / 2
            color: Theme.withAlpha(Theme.text, 0.06)
            border.width: 1
            border.color: field.activeFocus ? Theme.withAlpha(Theme.accent, 0.6) : Theme.border
            LIcon { id: searchIcon; anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                    icon: "search"; size: 18; color: Theme.textMuted }
            TextInput {
                id: field
                anchors { left: searchIcon.right; leftMargin: Theme.space.s2; right: parent.right; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                color: Theme.text
                font.family: Theme.fontUi
                font.pixelSize: Theme.size.body
                onTextChanged: page.filter = text
                Keys.onEscapePressed: text = ""
            }
            LText { anchors { left: field.left; verticalCenter: parent.verticalCenter }
                    visible: field.text === ""; color: Theme.textMuted; text: "Search, or click a shortcut to change it" }
        }
        Button { id: undo; visible: Keybinds.changed; icon: "restart_alt"; text: asked ? "Reset every one?" : "Reset all"
                 property bool asked: false
                 onActivated: { if (asked) Keybinds.change("resetall", ""); asked = !asked; }
                 onActiveFocusChanged: if (!activeFocus) asked = false }
        Button { id: cheat; icon: "keyboard"; text: "Overlay  (Super+/)"; onActivated: SettingsState.shellCall("cheatsheet", "open") }
    }

    Repeater {
        model: page.shown
        delegate: Group {
            required property var modelData
            width: page.width - Theme.space.s8 * 2
            title: modelData.title
            Repeater {
                model: modelData.binds
                delegate: ShortcutRow { required property var modelData; bind: modelData; sheet: page }
            }
        }
    }

    LText {
        visible: page.shown.length === 0
        color: Theme.textMuted
        text: Keybinds.sections.length === 0 ? "Reading your shortcuts…" : "Nothing matches “" + page.filter + "”."
    }
}

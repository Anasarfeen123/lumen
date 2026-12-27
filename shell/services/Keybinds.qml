pragma Singleton
// Every keybind, live from Hyprland (`hyprctl binds -j`), grouped by the
// "Section: Label" description each bind carries in hypr/keybinds.lua, plus
// the gestures (which Hyprland can't list). Used by the cheatsheet (Super+/)
// and Settings → Keyboard & Gestures, so neither can drift from reality.
// Which of them you can change, and what they were, comes from hypr/keys.lua.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    property var sections: []
    property var actions: []            // hypr/keys.lua's list: { main, id, now, def, fixed }
    readonly property bool changed: actions.some(a => a.main && a.now !== a.def && !a.fixed)
    function refresh() { binds.running = true; }
    Component.onCompleted: refresh()

    Process {
        id: binds
        command: ["sh", "-c", 'hyprctl binds -j; printf "\\036"; cat "$XDG_RUNTIME_DIR/lumen-shortcuts-$HYPRLAND_INSTANCE_SIGNATURE.tsv" 2>/dev/null; true']
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("\x1e");
                try {
                    const list = JSON.parse(parts[0]);
                    root.actions = (parts[1] ?? "").split("\n").filter(l => l).map(l => {
                        const c = l.split("\t");
                        return { main: c[0] === "main", id: c[1], now: c[2], def: c[3], fixed: c[4] === "1" };
                    });
                    root.sections = root.build(list);
                } catch (e) {}
            }
        }
    }

    // ── changing one (scripts/shortcuts.py) ──
    signal answered(string id, var result)
    function change(verb, id, keys, take) {
        if (editor.running) return;
        editor.about = id;
        editor.command = [Theme.lumenRoot + "/scripts/shortcuts.py", verb].concat(id ? [id] : [], keys ? [keys] : [], take ? ["--take"] : []);
        editor.running = true;
    }
    Process {
        id: editor
        property string about: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let r;
                try { r = JSON.parse(text); } catch (e) { r = { error: "That didn't save. Try again" }; }
                root.refresh();
                root.answered(editor.about, r);
            }
        }
    }

    // The caps to draw for "SUPER + SHIFT + s"
    function caps(keys) {
        const parts = keys.split("+").map(p => p.trim()).filter(p => p), k = parts.pop();
        const names = { SUPER: "Super", CTRL: "Ctrl", ALT: "Alt", SHIFT: "Shift" };
        return k ? parts.map(p => names[p] ?? p).concat([capFor(k)]) : [];
    }
    readonly property var lowerNames: { const o = {}; for (const k in keyNames) o[k.toLowerCase()] = keyNames[k]; return o; }
    function capFor(k) { return lowerNames[k.toLowerCase()] ?? (k.length === 1 ? k.toUpperCase() : k); }

    // A key press as Hyprland writes it: "SUPER + SHIFT + s"; "" for a modifier on its own.
    // With Shift, "?" is still the / key, so symbols go by where the key sits.
    readonly property var special: ({ [Qt.Key_Space]: "Space", [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "KP_Enter", [Qt.Key_Tab]: "Tab", [Qt.Key_Backtab]: "Tab",
        [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End",
        [Qt.Key_PageUp]: "Page_Up", [Qt.Key_PageDown]: "Page_Down", [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
        [Qt.Key_Print]: "Print", [Qt.Key_Escape]: "Escape", [Qt.Key_Pause]: "Pause", [Qt.Key_Menu]: "Menu" })
    readonly property var placed: ({ 10: "1", 11: "2", 12: "3", 13: "4", 14: "5", 15: "6", 16: "7", 17: "8", 18: "9", 19: "0", 20: "minus", 21: "equal",
        34: "bracketleft", 35: "bracketright", 47: "semicolon", 48: "apostrophe", 49: "grave", 51: "backslash", 59: "comma", 60: "period", 61: "slash" })
    function pressed(key, modifiers, scan) {
        if ([Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_CapsLock, Qt.Key_NumLock].includes(key)) return "";
        const k = special[key] ?? (key >= Qt.Key_F1 && key <= Qt.Key_F24 ? "F" + (key - Qt.Key_F1 + 1)
                : key >= Qt.Key_A && key <= Qt.Key_Z ? String.fromCharCode(key) : placed[scan] ?? "");
        if (!k) return "";
        const mods = [[Qt.MetaModifier, "SUPER"], [Qt.ControlModifier, "CTRL"], [Qt.AltModifier, "ALT"], [Qt.ShiftModifier, "SHIFT"]];
        return mods.filter(m => modifiers & m[0]).map(m => m[1]).concat([k]).join(" + ");
    }

    readonly property var keyNames: ({
        Return: "Enter", grave: "`", Semicolon: ";", Apostrophe: "'", Page_Up: "PgUp", Page_Down: "PgDn",
        mouse_down: "Scroll ↓", mouse_up: "Scroll ↑", "mouse:272": "Drag", "mouse:273": "Right-drag",
        "mouse:275": "Back", "mouse:276": "Forward", SUPER_L: "(tap)", period: ".", Equal: "=", Minus: "−",
        Space: "Space", Escape: "Esc", Delete: "Del", Print: "PrtSc", left: "←", right: "→", up: "↑", down: "↓",
        Tab: "Tab", Slash: "/",
        // Laptop keys: what's printed on (or near) the key, not the XF86 code name
        XF86RFKill: "✈ Airplane key", XF86WLAN: "Wi-Fi key", XF86Bluetooth: "Bluetooth key",
        XF86TouchpadToggle: "Touchpad key", XF86TouchpadOn: "Touchpad on", XF86TouchpadOff: "Touchpad off",
        XF86KbdBrightnessUp: "Keyboard light +", XF86KbdBrightnessDown: "Keyboard light −", XF86KbdLightOnOff: "Keyboard light",
        XF86MonBrightnessUp: "Brightness +", XF86MonBrightnessDown: "Brightness −",
        XF86AudioRaiseVolume: "Volume +", XF86AudioLowerVolume: "Volume −", XF86AudioMute: "Mute", XF86AudioMicMute: "Mic mute",
        XF86AudioPlay: "Play", XF86AudioPause: "Pause", XF86AudioNext: "Next", XF86AudioPrev: "Previous", XF86AudioStop: "Stop",
        XF86AudioMedia: "Media key", XF86Display: "Display key", XF86Calculator: "Calculator key",
        XF86Launch1: "Fn key", XF86Launch3: "Fn key", XF86Launch4: "Fn key", XF86PowerOff: "Power button",
        XF86LogOff: "Log-out key", XF86ScreenSaver: "Lock key", XF86WebCam: "Camera key", XF86Mail: "Mail key",
        XF86WWW: "Web key", XF86Phone: "Phone key", XF86Tools: "Tools key", F24: "Touchpad key",
        BackSpace: "Backspace", KP_Enter: "Num Enter", Insert: "Ins", bracketleft: "[", bracketright: "]", backslash: "\\", comma: ","
    })
    function build(list) {
        const order = [], bySection = {}, place = {}, about = {};
        actions.forEach((a, i) => { if (a.main) { place[a.id] = i; about[a.id] = a; } });
        // in keybinds.lua's order, also after some were changed; an action without keys stays in the list
        const has = new Set(list.map(b => b.description));
        list = list.concat(actions.filter(a => a.main && !has.has(a.id)).map(a => ({ description: a.id, key: "", modmask: 0 })))
                   .map((b, i) => ({ b, at: place[b.description] ?? 10000 + i })).sort((x, y) => x.at - y.at).map(x => x.b);
        for (const b of list) {
            const desc = b.description ?? "";
            const i = desc.indexOf(": ");
            if (i < 0) continue;
            const section = desc.slice(0, i);
            // The key caps show "1…0" / arrows, so the label doesn't repeat them
            const label = desc.slice(i + 2).replace(/\s*(1…0|← → ↑ ↓)/, "");
            const keys = [];
            const m = b.modmask ?? 0;
            if (m & 64) keys.push("Super");
            if (m & 4) keys.push("Ctrl");
            if (m & 8) keys.push("Alt");
            if (m & 1) keys.push("Shift");
            let k = capFor(b.key);
            if (/1…0/.test(desc)) k = "1…0";
            if (/← → ↑ ↓/.test(desc)) k = "← → ↑ ↓";
            if (b.key === "SUPER_L") { keys.length = 0; keys.push("Super"); }
            if (k) keys.push(k);
            const a = about[desc];
            if (!bySection[section]) { bySection[section] = []; order.push(section); }
            if (!bySection[section].some(x => x.desc === label)) bySection[section].push({
                keys, desc: label, id: desc, can: !!a && !a.fixed, changed: !!a && !a.fixed && a.now !== a.def });
        }
        const out = order.map(t => ({ title: t, binds: bySection[t] }));
        out.push({ title: "Gestures", binds: [
            { keys: ["Top-left corner"], desc: "Overview & search" },
            { keys: ["Top-right corner"], desc: "Control centre" },
            { keys: ["4 fingers", "↑ / ↓"], desc: "Open / close overview" },
            { keys: ["4 fingers", "← / →"], desc: "Switch workspace" },
            { keys: ["3 fingers", "drag"], desc: "Move window" },
            { keys: ["3 fingers", "pinch"], desc: "Fullscreen" },
            { keys: ["Scroll", "on the bar"], desc: "Switch workspace" },
            { keys: ["Scroll", "on the island"], desc: "Volume (Shift: brightness)" },
            { keys: ["Right-click", "workspaces / island"], desc: "Apps in the background (tray)" },
            { keys: ["Middle-click", "island"], desc: "Play / pause" },
            { keys: ["Swipe →", "notification"], desc: "Dismiss it" },
        ] });
        return out;
    }

}

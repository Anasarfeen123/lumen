// Windows: gaps, corners, border, animation speed, focus behaviour.
// Applied live (theme/build.py → Hyprland + shell).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page

    readonly property var prefs: Theme.tokens.prefs ?? ({})
    property bool canWobble: false          // Hyprland 0.57 and later
    Process {
        running: true
        command: ["hyprctl", "version", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { const v = JSON.parse(text).version.split("."); page.canWobble = +v[0] > 0 || +v[1] >= 57; } catch (e) {} }
        }
    }
    function set(k, v) { SettingsState.lumen(["set", k, v]); }

    Group {
        title: "Layout"
        SetRow {
            icon: "space_dashboard"
            title: "Gaps"
            description: "Space between windows and around the edges"
            Segmented {
                width: 300
                options: [{ id: "compact", label: "Compact" }, { id: "normal", label: "Normal" }, { id: "roomy", label: "Roomy" }]
                current: prefs.gaps ?? "normal"
                onPicked: id => set("gaps", id)
            }
        }
        SetRow {
            icon: "rounded_corner"
            title: "Corners"
            description: "Windows and cards"
            Segmented {
                width: 300
                options: [{ id: "square", label: "Square" }, { id: "soft", label: "Soft" }, { id: "round", label: "Round" }]
                current: prefs.corners ?? "soft"
                onPicked: id => set("corners", id)
            }
        }
        SetRow {
            icon: "border_style"
            title: "Focus border"
            description: "The accent line around the active window"
            Segmented {
                width: 300
                options: [{ id: "off", label: "Off" }, { id: "thin", label: "Thin" }, { id: "normal", label: "Normal" }]
                current: prefs.border ?? "normal"
                onPicked: id => set("border", id)
            }
        }
    }

    Group {
        visible: page.canWobble
        title: "Borders"
        SetRow {
            icon: "select_all"
            title: "Colour by what's running"
            description: "Red: something runs as admin. Green: Claude or Codex is working. Amber: it wants you"
            LSwitch { checked: Persist.data.borderSignals; onToggled: Persist.data.borderSignals = !checked }
        }
    }

    Group {
        title: "Motion & focus"
        SetRow {
            icon: "speed"
            title: "Animation speed"
            description: "All animations — windows, workspaces and the shell"
            Segmented {
                width: 300
                options: [{ id: "fast", label: "Fast" }, { id: "normal", label: "Normal" }, { id: "relaxed", label: "Relaxed" }]
                current: prefs.anim_speed ?? "normal"
                onPicked: id => set("anim_speed", id)
            }
        }
        SetRow {
            visible: page.canWobble
            icon: "waves"
            title: "Wobbly windows"
            description: "They sway a little as you move them. Not in games or with reduced motion"
            LSwitch { checked: (prefs.wobble ?? "off") === "on"; onToggled: set("wobble", checked ? "off" : "on") }
        }
        SetRow {
            visible: page.canWobble
            icon: "motion_blur"
            title: "Motion blur"
            description: "Windows blur as they move. Not in games, battery saver or with reduced motion"
            LSwitch { checked: (prefs.motion_blur ?? "off") === "on"; onToggled: set("motion_blur", checked ? "off" : "on") }
        }
        SetRow {
            icon: "mouse"
            title: "Focus follows the pointer"
            description: "Windows take focus when the pointer moves over them"
            LSwitch { checked: (prefs.follow_mouse ?? "on") === "on"; onToggled: set("follow_mouse", checked ? "off" : "on") }
        }
        SetRow {
            icon: "terminal"
            title: "Apps replace their terminal"
            description: "An app you start from a terminal takes its place until you close it"
            LSwitch { checked: (prefs.swallow ?? "off") === "on"; onToggled: set("swallow", checked ? "off" : "on") }
        }
    }

    // ── Workspace snapshots (scripts/snapshot.sh) ──
    property var snapshots: []
    Process {
        id: snapList
        running: true
        command: [Theme.lumenRoot + "/scripts/snapshot.sh", "list"]
        stdout: StdioCollector { onStreamFinished: { try { page.snapshots = JSON.parse(text); } catch (e) {} } }
    }
    // one at a time, and the list is read again when the last is done
    property var snapWaiting: []
    function snap(cmd, name) { snapWaiting = snapWaiting.concat([[cmd, name]]); snapNext(); }
    function snapNext() {
        if (snapDo.running || !snapWaiting.length) return;
        snapDo.command = [Theme.lumenRoot + "/scripts/snapshot.sh"].concat(snapWaiting[0]);
        snapWaiting = snapWaiting.slice(1);
        snapDo.running = true;
    }
    Process { id: snapDo; onExited: { if (page.snapWaiting.length) page.snapNext(); else if (!closing.running) snapList.running = true; } }
    // While a deleted row closes the next one slides under the pointer: the second half of a double
    // click must not delete that too
    Timer { id: closing; interval: Theme.motion.normal + 350; onTriggered: if (!snapDo.running) snapList.running = true }

    Group {
        title: "Window layouts"
        SetRow {
            icon: "bookmark_add"
            title: "Save what's open now"
            description: "Apps and their places. Open one by typing its name in search."
            LField { width: 220; icon: "edit"; placeholder: "Name, e.g. “Study”"; onAccepted: t => { if (t.trim()) page.snap("save", t.trim()); } }
        }
        Repeater {
            model: ScriptModel { values: page.snapshots; objectProp: "name" }      // the other rows stay as they are
            delegate: SetRow {
                id: layout
                required property var modelData
                // deleted: it closes up at once, and can't be pressed again
                property bool going: false
                enabled: !going
                clip: going
                opacity: going ? 0 : 1
                height: going ? 0 : implicitHeight
                Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                Behavior on height { enabled: layout.going; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }
                icon: "bookmark"
                title: modelData.name === "last-session" ? "Last session" : modelData.name.replace(/_/g, " ")
                description: modelData.windows + (modelData.windows === 1 ? " window · " : " windows · ") + modelData.apps.slice(0, 5).join(", ") + " · saved " + Qt.formatDateTime(new Date(modelData.saved * 1000), "d MMM, " + Theme.timeFormatFull)
                Row {
                    spacing: Theme.space.s2
                    Button { primary: true; text: "Open"; onActivated: Quickshell.execDetached([Theme.lumenRoot + "/scripts/snapshot.sh", "restore", layout.modelData.name]) }
                    Button { icon: "delete"; text: ""; onActivated: { if (closing.running) return; closing.restart(); layout.going = true; page.snap("delete", layout.modelData.name); } }
                }
            }
        }
    }
}

// Mouse & touchpad: how the pointer moves and scrolls, the touchpad's taps,
// and typing (repeat, layouts). Each change rebuilds the generated config and
// reloads Hyprland, so it applies at once. Your local.lua still wins.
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
    function set(k, v) { SettingsState.lumen(["set", k, v]); }
    function on(k, d) { return (prefs[k] ?? d) === "on"; }

    Group {
        title: "Pointer"
        SetRow {
            icon: "speed"
            title: "Pointer speed"
            description: speed.shown === 0 ? "Default" : (speed.shown > 0 ? "Faster · +" : "Slower · ") + speed.shown
            PrefSlider { id: speed; key: "pointer_speed"; lo: -100; hi: 100; current: Number(page.prefs.pointer_speed ?? 0) }
        }
        SetRow {
            icon: "trending_up"
            title: "Acceleration"
            description: (page.prefs.accel ?? "adaptive") === "flat" ? "The pointer moves exactly as far as your hand" : "Quick flicks travel further"
            Segmented {
                width: 220
                options: [{ id: "adaptive", label: "Adaptive" }, { id: "flat", label: "Flat" }]
                current: page.prefs.accel ?? "adaptive"
                onPicked: id => page.set("accel", id)
            }
        }
        SetRow {
            icon: "swap_horiz"
            title: "Left-handed"
            description: "Swap the primary and secondary buttons"
            LSwitch { checked: page.on("left_handed", "off"); onToggled: page.set("left_handed", checked ? "off" : "on") }
        }
    }

    Group {
        title: "Pointer look"
        // ── the pointer: every installed theme, drawn as it really looks ──
        SetRow {
            id: ptrRow
            icon: "arrow_selector_tool"
            title: "Style"
            property var themes: []
            readonly property string current: (Theme.tokens.prefs ?? {}).cursor ?? "Bibata-Modern-Classic"
            Process {
                running: true
                command: [Theme.lumenRoot + "/scripts/cursor-previews.py"]
                // left-handed copies (…-Right) are the same pointer mirrored: one tile each
                stdout: StdioCollector { onStreamFinished: { try { ptrRow.themes = JSON.parse(text).filter(t => !/-Right$/.test(t.id)); } catch (e) {} } }
            }
        }
        Flow {
            width: parent.width
            spacing: Theme.space.s2
            leftPadding: Theme.space.s3; rightPadding: Theme.space.s3; bottomPadding: Theme.space.s3
            Repeater {
                model: ptrRow.themes
                HoverTarget {
                    id: pt
                    required property var modelData
                    readonly property bool on: modelData.id === ptrRow.current
                    width: 112; height: 84; radius: Theme.radius.md
                    onClicked: SettingsState.lumen(["set", "cursor", modelData.id])
                    Rectangle { anchors.fill: parent; z: -1; radius: parent.radius
                                // a mid-grey card: dark and light pointers both show
                                color: Theme.withAlpha(Theme.text, pt.on ? 0.14 : 0.07)
                                border.width: pt.on ? 2 : 1; border.color: pt.on ? Theme.accent : Theme.border }
                    Image {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 }
                        width: 84; height: 40
                        source: "file://" + pt.modelData.preview
                        fillMode: Image.PreserveAspectFit
                        smooth: true; mipmap: true
                        asynchronous: true
                    }
                    LText {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                        width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        role: "caption"; color: pt.on ? Theme.text : Theme.textSecondary
                        text: pt.modelData.name.replace(/^Bibata-/, "").replace(/-/g, " ").replace(/ cursors$/i, "")
                    }
                }
            }
        }
        SetRow {
            icon: "format_size"
            title: "Size"
            Segmented {
                width: 320
                options: [{ id: "24", label: "Normal" }, { id: "28", label: "Large" }, { id: "32", label: "Larger" }, { id: "40", label: "Huge" }]
                current: String((Theme.tokens.prefs ?? {}).cursor_size ?? "24")
                onPicked: id => SettingsState.lumen(["set", "cursor_size", id])
            }
        }
        SetRow {
            icon: "visibility_off"
            title: "Hide it"
            description: "When the mouse hasn't moved for a while"
            Segmented {
                width: 300
                options: [{ id: "3", label: "3 s" }, { id: "5", label: "5 s" }, { id: "10", label: "10 s" }, { id: "0", label: "Never" }]
                current: String((Theme.tokens.prefs ?? {}).pointer_hide ?? "5")
                onPicked: id => SettingsState.lumen(["set", "pointer_hide", id])
            }
        }
        SetRow {
            icon: "swipe_left"
            title: "Shake to find it"
            description: "The pointer grows when you shake it back and forth"
            LSwitch { checked: Persist.data.pointerShake ?? true; onToggled: Persist.data.pointerShake = !checked }
        }
        SetRow {
            visible: Persist.data.pointerShake ?? true
            icon: "gesture"
            title: "How hard to shake"
            description: teach.running ? (teach.swings ? "Keep going… " + teach.swings : "Shake now, the way you'd like it to work")
                       : teach.note !== "" ? teach.note : ""
            Row {
                spacing: Theme.space.s2
                Segmented {
                    readonly property bool taught: (Persist.data.pointerShakeFit ?? 0) > 0
                    width: taught ? 290 : 220
                    options: [{ id: "easy", label: "Easy" }, { id: "normal", label: "Normal" }, { id: "hard", label: "Hard" }].concat(taught ? [{ id: "yours", label: "Yours" }] : [])
                    current: ({ gentle: "normal", firm: "normal" })[Persist.data.pointerShakeSens] ?? Persist.data.pointerShakeSens ?? "normal"
                    onPicked: id => { teach.note = ""; Persist.data.pointerShakeSens = id; }
                }
                Button { text: teach.running ? "Stop" : "Teach it"; onActivated: { teach.note = ""; teach.swings = 0; teach.running = !teach.running; } }
            }
            // scripts/pointer-gestures.py learn: watches one shake, says how to recognise it
            Process {
                id: teach
                property int swings: 0
                property string note: ""
                command: [Theme.lumenRoot + "/scripts/pointer-gestures.py", "learn"]
                stdout: SplitParser {
                    onRead: line => {
                        let o = {}; try { o = JSON.parse(line); } catch (e) { return; }
                        if (o.swings) teach.swings = o.swings;
                        else if (o.fit) {
                            Persist.data.pointerShakeFit = o.fit; Persist.data.pointerShakeCount = o.count;
                            Persist.data.pointerShakeSens = "yours"; teach.note = "Learned. Try it";
                        } else if (o.error) teach.note = "Didn't catch that. Four quick strokes or more";
                    }
                }
            }
        }
        SetRow {
            icon: "keyboard"
            title: "Hide it while typing"
            LSwitch { checked: ((Theme.tokens.prefs ?? {}).pointer_hide_typing ?? "on") === "on"
                      onToggled: SettingsState.lumen(["set", "pointer_hide_typing", checked ? "off" : "on"]) }
        }
    }

    Group {
        title: "Touchpad"
        SetRow {
            icon: "touch_app"
            title: "Tap to click"
            description: "One finger taps to click, two to right-click"
            LSwitch { checked: page.on("tap_click", "on"); onToggled: page.set("tap_click", checked ? "off" : "on") }
        }
        SetRow {
            icon: "swipe_vertical"
            title: "Natural scrolling"
            description: page.on("natural_scroll", "on") ? "Content follows your fingers, like a phone" : "Fingers move the scrollbar"
            LSwitch { checked: page.on("natural_scroll", "on"); onToggled: page.set("natural_scroll", checked ? "off" : "on") }
        }
        SetRow {
            icon: "unfold_more"
            title: "Scroll speed"
            description: scroll.shown + "% · how far one swipe scrolls"
            PrefSlider { id: scroll; key: "scroll_speed"; lo: 25; hi: 200; current: Number(page.prefs.scroll_speed ?? 70) }
        }
        SetRow {
            icon: "keyboard_hide"
            title: "Ignore the touchpad while typing"
            description: "Palms resting on it don't move the pointer or click"
            LSwitch { checked: page.on("dwt", "on"); onToggled: page.set("dwt", checked ? "off" : "on") }
        }
        SetRow {
            icon: "gesture"
            title: "Gestures"
            description: "3 fingers move a window, 4 switch workspaces"
            Button { text: "All gestures"; onActivated: SettingsState.shellCall("cheatsheet", "open") }
        }
        SetRow {
            icon: "swipe"
            title: "Resting gestures"
            description: TouchGestures.error || "Rest three fingers: circle to search. Rest four: talk to Halo."
            LSwitch { checked: Persist.data.touchGestures ?? false; onToggled: Persist.data.touchGestures = !checked }
        }
    }

    Group {
        title: "Typing"
        SetRow {
            icon: "hourglass_top"
            title: "Repeat delay"
            description: delay.shown + " ms before a held key repeats"
            PrefSlider { id: delay; key: "kb_repeat_delay"; lo: 150; hi: 800; current: Number(page.prefs.kb_repeat_delay ?? 250) }
        }
        SetRow {
            icon: "fast_forward"
            title: "Repeat speed"
            description: rate.shown + " characters a second while held"
            PrefSlider { id: rate; key: "kb_repeat_rate"; lo: 10; hi: 80; current: Number(page.prefs.kb_repeat_rate ?? 35) }
        }
        SetRow {
            icon: "language"
            title: "Keyboard layouts"
            description: "For example us,in. Alt+Shift switches."
            LField {
                width: 200
                icon: "keyboard"
                clearOnAccept: false
                text: page.prefs.kb_layout ?? "us"
                placeholder: "us"
                onAccepted: t => page.set("kb_layout", t.trim().toLowerCase().replace(/\s+/g, ""))
            }
        }
    }
}

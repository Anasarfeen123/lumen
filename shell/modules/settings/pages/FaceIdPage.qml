// Face ID (Gaze): the lock screen, apps you choose, your passwords, and, if you
// turn them on, admin prompts and sudo. Your password always works. Never login.
//
// Enrolment is Gaze's own guided multi-angle capture from the live camera
// (`gaze add-face`); it opens in a small terminal because it needs your
// admin password (polkit) and shows its own camera guidance.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page

    property bool probed: false       // nothing is "missing" until we have looked
    property bool installed: false
    property bool running: false
    property var faces: []            // enrolled face names
    property string testResult: ""    // "" | testing | ok | fail
    // Gaze's liveness settings (read-only here; changed via gaze-admin.sh + pkexec)
    property bool livenessOn: true
    property real threshold: 0.8
    property bool diagnostics: false
    property var uses: []             // system services that ask for your face
    property bool applying: false
    readonly property string helper: Theme.lumenRoot + "/scripts/gaze-admin.sh"
    // Calibration result
    property var calib: null          // { frames, median, p75, best, above, luma, passed }
    property bool calibrating: false
    property real calibStart: 0
    readonly property bool ready: installed && running && faces.length > 0

    function refresh() { probe.running = true; }
    Component.onCompleted: refresh()
    onVisibleChanged: if (visible) refresh()
    Timer { interval: 3000; repeat: true; running: page.visible; onTriggered: page.refresh() }

    Process {
        id: probe
        command: ["sh", "-c", "command -v gaze >/dev/null && echo installed; systemctl is-active -q gazed && echo running; " +
                  "{ [ -e /etc/systemd/system/gazed.service.d/lumen-debug.conf ] || [ -e /etc/systemd/system/gazed.service.d/debug.conf ]; } && echo diagnostics; " +
                  "for f in sudo polkit-1; do grep -qs '^auth.*pam_gaze' /etc/pam.d/$f && echo use:$f; done; " +
                  "sed -n '/^\\[liveness\\]/,/^\\[/p' /etc/gaze/config.toml 2>/dev/null | sed 's/^/cfg:/'; gaze list-faces 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                page.probed = true;
                page.installed = lines.includes("installed");
                page.running = lines.includes("running");
                page.uses = lines.filter(l => l.startsWith("use:")).map(l => l.slice(4));
                page.diagnostics = lines.includes("diagnostics");
                for (const l of lines) {
                    const m = l.match(/^cfg:(enabled|threshold) = (.+)$/);
                    if (!m) continue;
                    if (m[1] === "enabled") page.livenessOn = m[2].trim() === "true";
                    else page.threshold = parseFloat(m[2]);
                }
                // Face rows look like "  • default [RGB] [IR] (10 captures)"
                page.faces = lines.map(l => l.replace(/\x1b\[[0-9;]*m/g, ""))
                                  .filter(l => /\[(RGB|IR)\]/.test(l))
                                  .map(l => l.replace(/^[^A-Za-z0-9_.-]+/, "").split(/\s+/)[0])
                                  .filter(n => n !== "");
            }
        }
    }

    function inTerminal(title, cmd) {
        Quickshell.execDetached(["kitty", "--class", "lumen-faceid", "--title", title, "sh", "-c",
            cmd + "; echo; printf 'Press Enter to close… '; read _"]);
    }

    // Root changes: pkexec asks for your admin password every time
    Process {
        id: admin
        onExited: { page.applying = false; page.refresh(); }
    }
    function adminSet(args) {
        if (admin.running) return;
        page.applying = true;
        admin.command = ["pkexec", page.helper].concat(args);
        admin.running = true;
    }

    // Calibrate: one real face check, then read what gazed measured
    Process {
        id: calibAuth
        command: ["gaze", "auth", "--silent"]
        onExited: code => { calibRead.passed = code === 0; calibRead.running = true; }
    }
    Process {
        id: calibRead
        property bool passed: false
        command: ["sh", "-c", 'journalctl -u gazed --since "@$1" --no-pager -o cat 2>/dev/null | sed "s/\\x1b\\[[0-9;]*m//g" | grep -oE "computed score: [0-9.]+|mean_luma=[0-9]+"',
                  "sh", String(Math.floor(page.calibStart))]
        stdout: StdioCollector {
            onStreamFinished: {
                const scores = [], lumas = [];
                for (const l of text.split("\n")) {
                    let m = l.match(/computed score: ([0-9.]+)/); if (m) scores.push(parseFloat(m[1]));
                    m = l.match(/mean_luma=([0-9]+)/); if (m) lumas.push(parseInt(m[1]));
                }
                scores.sort((a, b) => a - b);
                const pick = f => scores.length ? scores[Math.min(scores.length - 1, Math.floor(scores.length * f))] : 0;
                page.calib = {
                    frames: scores.length,
                    median: pick(0.5), p75: pick(0.75), best: scores.length ? scores[scores.length - 1] : 0,
                    above: scores.length ? scores.filter(x => x >= page.threshold).length / scores.length : 0,
                    luma: lumas.length ? Math.round(lumas.reduce((a, b) => a + b, 0) / lumas.length) : -1,
                    passed: calibRead.passed
                };
                page.calibrating = false;
            }
        }
    }
    function calibrate() {
        page.calib = null;
        page.calibrating = true;
        page.calibStart = Date.now() / 1000 - 1;
        calibAuth.running = true;
    }
    // Suggested strictness: a little below your typical (75th-percentile) score
    readonly property real suggested: calib && calib.frames > 0 ? Math.max(0.05, Math.floor(calib.p75 * 20) / 20) : 0

    Process {
        id: tester
        command: ["gaze", "auth", "--silent"]
        onExited: code => page.testResult = code === 0 ? "ok" : "fail"
    }

    // ── Only when something is missing ──
    Group {
        visible: page.probed && (!page.installed || !page.running)
        SetRow {
            icon: "error"
            title: page.installed ? "The face service is stopped" : "Gaze isn't installed"
            description: page.installed ? "sudo systemctl enable --now gazed" : "sudo dnf install gaze gaze-hyprlock"
            Button { icon: "content_copy"; text: "Copy command"; onActivated: Quickshell.execDetached(["wl-copy", parent.parent.description]) }
        }
    }

    // ── Set up / manage ──
    Group {
        title: "Looks"
        visible: page.installed && page.running
        Repeater {
            model: page.faces
            delegate: SetRow {
                required property string modelData
                icon: "face"
                title: modelData
                Row {
                    spacing: Theme.space.s2
                    Button { icon: "auto_fix_high"; text: "Improve"; onActivated: page.inTerminal("Face ID — improve", "gaze refine-face " + modelData) }
                    Button { icon: "delete"; text: "Remove"; onActivated: page.inTerminal("Face ID — remove", "gaze remove-face " + modelData) }
                }
            }
        }
        SetRow {
            icon: "add_a_photo"
            title: page.faces.length === 0 ? "Set up Face ID" : "Add another look"
            description: page.faces.length === 0 ? "Look at the camera and slowly turn your head as asked" : "With glasses, or in different light"
            Button {
                primary: true
                text: page.faces.length === 0 ? "Set up" : "Add look"
                onActivated: page.inTerminal("Face ID — set up",
                    "gaze add-face " + (page.faces.length === 0 ? "default" : "look" + (page.faces.length + 1)))
            }
        }
        SetRow {
            visible: page.faces.length > 0
            icon: page.testResult === "ok" ? "verified" : page.testResult === "fail" ? "gpp_bad" : "center_focus_strong"
            title: "Test recognition"
            description: page.testResult === "testing" ? "Look at the camera…" : page.testResult === "ok" ? "Recognised ✓" : page.testResult === "fail" ? "Not recognised. Try Improve, or add a look for this light." : "A real check, including the anti-photo test"
            Row {
                spacing: Theme.space.s2
                Button {
                    text: page.testResult === "testing" ? "Testing…" : "Test"
                    enabled: page.testResult !== "testing"
                    onActivated: { page.testResult = "testing"; tester.running = true; }
                }
                // Gaze's own view with per-step scores (match %, liveness)
                Button { icon: "query_stats"; text: "Details"; onActivated: page.inTerminal("Face ID — details", "gaze auth --verbose") }
            }
        }
    }

    // ── Where and when ──
    Group {
        title: "Use it for"
        visible: page.ready
        SetRow {
            icon: "lock"; title: "The lock screen"
            description: "F2 always looks, whatever you choose"
            Segmented { width: 300; options: [{ id: "plugged", label: "Plugged in" }, { id: "always", label: "Always" }, { id: "ask", label: "Only F2" }]
                        current: Persist.data.faceStart ?? "plugged"; onPicked: id => Persist.data.faceStart = id }
        }
        SetRow {
            icon: "wb_incandescent"; title: "Light my face in the dark"
            description: "Too dark to see you: the screen turns white for a moment"
            LSwitch { checked: Persist.data.faceLight ?? true; onToggled: Persist.data.faceLight = !checked }
        }
        SetRow {
            icon: "admin_panel_settings"; title: "Admin prompts"
            description: "Look, then press Enter to allow it"
            LSwitch { checked: page.uses.includes("polkit-1"); enabled: !page.applying; onToggled: page.adminSet(["prompts", checked ? "off" : "on"]) }
        }
        SetRow {
            icon: "terminal"; title: "sudo in a terminal"
            description: "Look, then press Enter. Never over ssh."
            LSwitch { checked: page.uses.includes("sudo"); enabled: !page.applying; onToggled: page.adminSet(["sudo", checked ? "off" : "on"]) }
        }
        SetRow {
            icon: "key"; title: "Passwords"
            description: "Turn it on in Passwords itself, Ctrl+Super+K"
            Button { text: "Open"; onActivated: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-shell-ipc", "vault", "toggle"]) }
        }
    }

    // ── Locked apps ──
    Group {
        title: "Locked apps"
        visible: page.probed
        Repeater {
            model: Persist.data.lockedApps ?? []
            delegate: SetRow {
                id: lockedRow
                required property string modelData
                readonly property var app: Apps.entryFor(modelData)
                icon: "lock"
                title: app?.name || modelData
                description: page.taking === modelData ? (Verify.state === "looking" ? "Looking for you…" : Verify.message || "Your password, to take the lock off") : ""
                Row {
                    LField { visible: page.taking === lockedRow.modelData; width: 200; icon: "key"; placeholder: "Your password"; input.echoMode: TextInput.Password
                             onAccepted: t => Verify.password(t, () => page.unlock(lockedRow.modelData)) }
                    Button { visible: page.taking !== lockedRow.modelData; text: "Remove"; onActivated: { page.taking = lockedRow.modelData; Verify.face(() => page.unlock(lockedRow.modelData)); } }
                }
            }
        }
        SetRow {
            icon: "add"; title: "Lock an app"
            description: "Its window stays covered until it's you. This keeps people beside you out; it doesn't encrypt anything."
            LDropdown {
                width: 200
                options: page.openApps.filter(c => !(Persist.data.lockedApps ?? []).includes(c)).map(c => ({ id: c, label: Apps.entryFor(c)?.name || c }))
                placeholder: "An open app"
                onPicked: id => Persist.data.lockedApps = (Persist.data.lockedApps ?? []).concat([id])
            }
        }
    }
    property string taking: ""
    function unlock(cls) { taking = ""; Persist.data.lockedApps = (Persist.data.lockedApps ?? []).filter(a => a !== cls); }
    property var openApps: []
    Process {
        running: true
        command: ["sh", "-c", "hyprctl -j clients | python3 -c 'import json,sys; print(json.dumps(sorted({c[\"class\"] for c in json.load(sys.stdin) if c[\"class\"] and c[\"class\"] != \"org.quickshell\"})))'"]
        stdout: StdioCollector { onStreamFinished: { try { page.openApps = JSON.parse(text); } catch (e) {} } }
    }

    // ── Calibrate ──
    Group {
        title: "Calibrate"
        visible: page.installed && page.running && page.faces.length > 0
        SetRow {
            icon: "center_focus_weak"
            title: "Check light and liveness"
            description: page.calibrating ? "Look at the camera…" : "One real scan, and what the camera saw" + (page.diagnostics ? "" : ". Turn on Diagnostics to see scores.")
            Button { primary: true; text: page.calibrating ? "Scanning…" : "Calibrate"; enabled: !page.calibrating; onActivated: page.calibrate() }
        }
        SetRow {
            visible: page.calib !== null
            icon: page.calib && page.calib.luma >= 70 ? "light_mode" : "dark_mode"
            title: page.calib ? (page.calib.luma < 0 ? "Light: not measured"
                                 : "Light: " + page.calib.luma + " / 255" + (page.calib.luma < 50 ? " — too dark" : page.calib.luma < 70 ? " — dim" : " — good")) : ""
            description: page.calib && page.calib.luma >= 0 && page.calib.luma < 70 ? "Face a lamp or a bright screen; avoid a window behind you" : "Your face is lit well enough"
        }
        SetRow {
            visible: page.calib !== null
            icon: page.calib && page.calib.passed ? "verified" : "gpp_maybe"
            title: page.calib ? (page.calib.passed ? "Recognised and confirmed live ✓" : "Not unlocked this time") : ""
            description: {
                const c = page.calib;
                if (!c) return "";
                if (c.frames === 0) return page.diagnostics ? "No liveness scores were logged — try again." : "Turn on Diagnostics to see why.";
                return "Liveness — typical " + c.median.toFixed(2) + ", best " + c.best.toFixed(2) + ", threshold " + page.threshold.toFixed(2)
                     + " · " + Math.round(c.above * 100) + "% of frames passed.";
            }
        }
        SetRow {
            visible: page.calib !== null && page.calib.frames > 0 && !page.calib.passed && page.suggested < page.threshold
            icon: "tips_and_updates"
            title: "Suggested strictness: " + page.suggested.toFixed(2)
            description: page.suggested <= 0.15 ? "That low, the anti-photo check barely protects anything. Try better light first." : "You'd pass most scans. A little easier to fool with a photo."
            Button { text: "Use " + page.suggested.toFixed(2); enabled: !page.applying; onActivated: page.adminSet(["threshold", page.suggested.toFixed(2)]) }
        }
    }

    // ── Anti-photo check ──
    Group {
        title: "Anti-photo check (liveness)"
        visible: page.installed
        SetRow {
            icon: "shield_person"
            title: "Check that it's really you, not a photo"
            description: page.livenessOn ? "Needs good light on a normal webcam" : "Off: a photo of you could unlock the screen"
            LSwitch { checked: page.livenessOn; enabled: !page.applying; onToggled: page.adminSet(["liveness", checked ? "off" : "on"]) }
        }
        SetRow {
            visible: page.livenessOn
            icon: "tune"
            title: "Strictness"
            description: "Now " + page.threshold.toFixed(2) + ". Stricter needs a clearer, brighter picture."
            Segmented {
                width: 300
                options: [{ id: "0.8", label: "Strict" }, { id: "0.5", label: "Balanced" }, { id: "0.3", label: "Relaxed" }]
                current: page.threshold >= 0.75 ? "0.8" : page.threshold >= 0.45 ? "0.5" : page.threshold >= 0.25 ? "0.3" : ""
                onPicked: id => page.adminSet(["threshold", id])
            }
        }
        SetRow {
            icon: "monitoring"
            title: "Diagnostics"
            description: "Logs scores for Calibrate. Turn off when done."
            LSwitch { checked: page.diagnostics; enabled: !page.applying; onToggled: page.adminSet(["debug", checked ? "off" : "on"]) }
        }
    }

    LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted
            text: "Your password always works too. On a normal webcam a good video or mask could still fool Face ID. Your face stays on this laptop." }
}

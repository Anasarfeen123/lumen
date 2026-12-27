pragma Singleton
// "Is it you?" for Lumen's own things (a locked app, your passwords): your face
// first, your login password always. The lock screen has its own (services/Lock.qml),
// and admin prompts and sudo go through the system (scripts/gaze-admin.sh).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Services.UPower

Singleton {
    id: root
    property bool faceReady: false              // Gaze is up and knows a face
    property string state: ""                   // "" | "looking" | "checking"
    property string message: ""
    property var then: null
    property string typed: ""
    // Looking by itself: the same rule as the lock screen
    readonly property bool byItself: faceReady && ({ always: true, ask: false })[Persist.data.faceStart] !== false
                                     && (Persist.data.faceStart === "always" || !UPower.onBattery)

    function probe() { if (!prober.running) prober.running = true; }
    Component.onCompleted: probe()
    Process {
        id: prober
        command: ["sh", "-c", "systemctl is-active -q gazed && gaze list-faces 2>/dev/null | grep -q RGB"]
        onExited: code => root.faceReady = code === 0
    }

    // done(true) when it's you; a miss only leaves a message, so you can try again or type
    function face(done) {
        if (state !== "" || !faceReady) return;
        then = done; message = ""; state = "looking";
        looker.began = Date.now();
        looker.running = true;
    }
    function password(text, done) {
        if (state === "checking" || !text) return;
        stop();
        then = done; message = ""; typed = text; state = "checking";
        pam.start();
    }
    function stop() { if (looker.running) looker.running = false; if (state === "looking") state = ""; then = null; message = ""; }
    function yes() { const f = then; then = null; state = ""; message = ""; if (f) f(true); }

    Process {
        id: looker
        property double began: 0
        command: ["gaze", "auth", "--silent"]
        onExited: code => {
            if (root.state !== "looking") return;
            if (code === 0) { root.yes(); return; }
            root.state = "";
            root.message = Date.now() - began < 400 ? "The camera can't look now" : "Didn't recognise you";
        }
    }
    PamContext {
        id: pam
        config: "hyprlock"
        onPamMessage: if (responseRequired) { respond(root.typed); root.typed = ""; }
        onCompleted: result => {
            root.typed = "";
            if (result === PamResult.Success) { root.yes(); return; }
            root.state = "";
            root.message = result === PamResult.MaxTries ? "Too many attempts. Wait a moment" : "Wrong password";
        }
        onError: { root.typed = ""; root.state = ""; root.message = "Couldn't check it. Try again"; }
    }
}

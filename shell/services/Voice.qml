pragma Singleton
// Halo's ears and voice (scripts/halo-voice.py). Offline only: whisper.cpp
// hears, Piper or espeak-ng speaks. Nothing listens until you ask — there is
// no wake word: press the talk key (Super+Alt+H) or the mic in Halo.
//   listen() / stopListening() (use what was said) / cancel()
//   say(text)   spoken only if Settings → Halo → "Speak replies" allows it
//               (on · only with headphones), never during a call
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "speech.js" as Speech

Singleton {
    id: root
    readonly property string script: Theme.lumenRoot + "/scripts/halo-voice.py"

    property var status: ({ tts: "", stt: false })
    function refresh() { if (!statusProc.running) statusProc.running = true; }
    Process {
        id: statusProc
        running: true
        command: [root.script, "status"]
        stdout: StdioCollector { onStreamFinished: { try { root.status = JSON.parse(text); } catch (e) {} } }
    }
    readonly property bool canListen: status.stt === true
    readonly property bool canSpeak: (status.tts ?? "") !== ""

    // The warm ear: whisper-server with the model in memory, from the first
    // listen until two quiet minutes later. Your words show while you speak,
    // and the final text is back almost as soon as you stop.
    readonly property bool canStream: status.server === true
    property bool warm: false
    Timer { id: coolDown; interval: 120000; onTriggered: if (root.listening || root.transcribing) restart(); else root.warm = false; }
    // which model, and the words you're likely to say (as a sentence, which
    // whisper follows better than a list) so names and college terms come out right;
    // a change applies from the next conversation (the server starts fresh then)
    readonly property string sttModel: Persist.data.haloStt ?? "balanced"
    readonly property string sttPrompt: (Halo.you || "I") + " asked " + Halo.name + " on Lumen"
        + (HaloCollege.on ? " to open AmazeCC and check the CGPA, attendance, OD and the FAT and CAT dates at VIT." : " for help.")
    Process {
        id: serveProc
        running: root.canStream && root.warm
        command: [root.script, "serve", "--model", root.sttModel, "--prompt", root.sttPrompt]
    }

    // ── listening ──
    property bool listening: false
    property bool micReady: false       // the mic is actually sending sound (a moment after listening starts)
    property string micKind: ""         // which mic: "laptop" (instead of Bluetooth headphones') | "headset" | "default"
    property bool micSwitched: false    // this time the headphones' mic didn't respond, so the laptop's is listening
    // once the headphones' mic has failed in a conversation, the laptop's for the
    // rest of it: no 4-second wait on every follow-up (Bluetooth headset links on
    // some chips come up dead now and then)
    property bool headsetFailed: false
    readonly property string micPref: headsetFailed ? "auto" : (Persist.data.haloMic ?? "auto")
    Connections { target: Converse; function onOpenChanged() { if (!Converse.open) root.headsetFailed = false; } }
    property bool transcribing: false
    property bool heardSpeech: false
    property real level: 0
    property string lastMiss: ""        // why the last try heard nothing, until the next one
    property string partial: ""         // your words so far, while you're still talking (needs the warm ear)
    property string mutedSource: ""     // the mic that was muted when you tried to talk
    function unmuteAndListen() {
        if (mutedSource) Quickshell.execDetached(["pactl", "set-source-mute", mutedSource, "0"]);
        mutedSource = ""; lastMiss = "";
        Qt.callLater(listen);
    }
    property bool pendingListen: false  // asked while the last recording was still closing
    signal heard(string text)
    signal missed(string why)           // "nothing" | "cancelled" | "no-stt" | an error
    function listen() {
        if (listening || transcribing) return;
        if (!canListen) { refresh(); missed("no-stt"); return; }
        stop();
        level = 0; heardSpeech = false; micReady = false; micSwitched = false; lastMiss = ""; partial = "";
        warm = true; coolDown.restart();
        listening = true;
        if (ear.running) { pendingListen = true; return; }
        ear.running = true;
    }
    function stopListening() { if (ear.running && listening) ear.signal(15); }
    function cancel() { if (ear.running) ear.signal(2); }
    function toggle() { if (listening) stopListening(); else listen(); }
    Process {
        id: ear
        command: [root.script, "listen", "--max", "20", "--mic", root.micPref, "--model", root.sttModel, "--prompt", root.sttPrompt]
        stdout: SplitParser {
            onRead: line => {
                let d; try { d = JSON.parse(line); } catch (e) { return; }
                if (root.pendingListen) return;          // the old recording's last words
                if (d.level !== undefined) root.level = d.level;
                else if (d.switched) { root.micSwitched = true; root.headsetFailed = true; }    // the headphones' mic gave nothing: the laptop's instead
                else if (d.ready) { root.micKind = d.mic ?? ""; root.micReady = true; Sounds.play("listen"); }
                else if (d.speech) root.heardSpeech = true;
                else if (d.partial !== undefined) root.partial = d.partial;
                else if (d.state === "transcribing") { root.listening = false; root.micReady = false; root.transcribing = true; root.level = 0; }
                else if (d.heard !== undefined) {
                    root.transcribing = false; root.partial = "";
                    coolDown.restart();
                    if (d.heard.trim()) root.heard(d.heard); else { root.lastMiss = "nothing"; root.missed("nothing"); }
                }
                else if (d.error) {
                    root.listening = false; root.micReady = false; root.transcribing = false;
                    if (d.error !== "cancelled") root.lastMiss = d.error;
                    if (d.error === "muted") root.mutedSource = d.source ?? "";
                    root.missed(d.error);
                }
            }
        }
        onExited: {
            if (root.pendingListen) { root.pendingListen = false; ear.running = true; return; }
            root.listening = false; root.micReady = false; root.transcribing = false; root.level = 0;
        }
    }

    // ── speaking ──
    readonly property bool headphones: /bluez|headphone|headset|buds|airpods|\bwh-|\bwf-|earphone/i.test((Audio.sink?.name ?? "") + " " + Audio.deviceName)
    readonly property bool wanted: {
        const v = Persist.data.haloVoice ?? "off";
        return v === "on" || (v === "headphones" && headphones);
    }
    property bool speaking: false       // from the first word asked for until the last one is heard
    // Your name, said the way you spelled it for the voice (Settings → Halo → Names)
    function sayName(t) {
        const as = (Persist.data.haloSayName ?? "").trim(), name = Halo.you.trim();
        if (!as || !name || !t) return t;
        return t.replace(new RegExp("\\b" + name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\b", "gi"), as);
    }
    function speakable(t) { return Speech.sentences(Speech.plain(t), 320).list.join(" "); }     // the first few sentences, plain
    readonly property string voiceName: Persist.data.haloVoiceName || (Halo.character === "jarvis" ? "bm_george" : "af_heart")
    function may(force) { return (wanted || force) && canSpeak && !Meeting.live && !Audio.muted; }

    // Say something: the first few sentences, or all of it ("Read aloud")
    function say(text, force, all) {
        if (!may(force)) return;
        const s = Speech.sentences(Speech.plain(text), all ? 6000 : 700);
        if (!s.list.length) return;
        if (following) given = -1;
        begin();
        for (const x of s.list) part(x);
        if (s.more) part("The rest is on screen.");
        send({ end: turn });
    }
    // An answer while it's still being written: each sentence as soon as it's whole.
    // follow(so far) again and again, then follow(everything, true)
    property bool following: false
    property int taken: 0               // how much of the answer has been given to the voice
    property int given: 0
    function follow(full, finished) {
        if (!following) { if (finished) return; following = true; taken = 0; given = 0; }
        const to = finished ? full.length : Speech.ready(full, taken);
        if (to > taken && given >= 0) {
            if (!speaking) begin();
            for (const x of Speech.sentences(Speech.plain(full.slice(taken, to)), 6000).list) {
                if (given > 700) { part("The rest is on screen."); given = -1; break; }
                part(x); given += x.length;
            }
            taken = to;
        }
        if (finished) { following = false; if (speaking) send({ end: turn }); }
    }
    function stop() {
        if (following) given = -1;      // stopped halfway: the rest of this answer stays quiet too
        hush();
    }
    function hush() {
        if (!speaking) return;
        speaking = false; quiet();
        turn++;
        send({ stop: true });
    }

    // The voice stays loaded while you talk with Halo, and a minute after
    property int turn: 0
    property var waiting: []            // said before it was ready
    property bool mouthReady: false
    function wake() { mouthRest.restart(); if (canSpeak) mouthProc.running = true; }
    function begin() { hush(); turn++; speaking = true; wake(); }
    function part(t) { const x = sayName(Speech.spoken(t)); if (x) send({ say: x, id: turn, rate: Persist.data.haloVoiceRate ?? 1, voice: voiceName }); }
    function send(o) {
        if (mouthProc.running && mouthReady) mouthProc.write(JSON.stringify(o) + "\n");
        else if (o.stop) waiting = [];
        else waiting = waiting.concat([o]);
    }
    function quiet() { lips.stop(); mouth = 0; envelope = []; }
    Timer { id: mouthRest; interval: 60000; onTriggered: if (root.speaking || Converse.open) restart(); else mouthProc.running = false; }
    // How loud Halo is right now (0–1): the voice sheet moves with it
    property real mouth: 0
    property var envelope: []
    property real playStart: 0
    Process {
        id: mouthProc
        command: [root.script, "speaker"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let d; try { d = JSON.parse(line); } catch (e) { return; }
                if (d.ready) { root.mouthReady = true; const w = root.waiting; root.waiting = []; for (const o of w) root.send(o); }
                else if (d.play === root.turn) { root.envelope = []; root.playStart = Date.now(); lips.start(); }
                else if (d.env && lips.running) {
                    const e = root.envelope.slice();
                    while (e.length < Math.round(d.at / 0.04)) e.push(0);
                    root.envelope = e.concat(d.env);
                }
                else if (d.done === root.turn) { root.speaking = false; root.quiet(); }
            }
        }
        onExited: { root.mouthReady = false; root.waiting = []; root.speaking = false; root.following = false; root.quiet(); }
    }
    Timer {
        id: lips
        interval: 40; repeat: true
        onTriggered: root.mouth = root.envelope[Math.floor((Date.now() - root.playStart) / 40)] ?? 0
    }

    IpcHandler {
        target: "voice"
        function talk(): void { Converse.show(); }
        function stop(): void { root.stopListening(); root.stop(); }
        function say(text: string): void { root.say(text, true); }
        function state(): string { return JSON.stringify({ status: root.status, listening: root.listening, speaking: root.speaking, headphones: root.headphones }); }
    }
}

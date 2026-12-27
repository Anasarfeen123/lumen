pragma Singleton
// Notes of a call, made on this computer (scripts/meeting-notes.py): it
// records you and what you hear, and when the call ends a local model writes
// the summary, decisions and to-dos into Lumen Notes. The audio is then deleted.
//
// The recorder is its own program, so reloading Lumen doesn't end it; this
// follows what it says in $XDG_RUNTIME_DIR/lumen-meeting. While it records
// there is always a sign in the bar (RibbonChips).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

Singleton {
    id: root
    readonly property string script: Theme.lumenRoot + "/scripts/meeting-notes.py"
    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") + "/lumen-meeting"
    readonly property var prefs: Meeting.prefs          // takeNotes ask|always|never · language · keepAudio

    // ── what it's doing ──
    property var rec: ({})
    property var work: ({})
    readonly property bool recording: rec.on === true
    readonly property bool busy: work.on === true
    readonly property real progress: work.progress ?? 0
    readonly property string workText: work.phase === "writing" ? "Writing the notes" : "Reading back the call"
    readonly property bool byCall: rec.call === true    // started for a call: it ends with it
    function minutes(now) { return recording ? Math.max(0, Math.floor((now - rec.began) / 60000)) : 0; }

    function read(t) { try { return JSON.parse(t) ?? {}; } catch (e) { return {}; } }
    Process {
        running: true
        // the files exist before they're watched; a recorder that died without saying so isn't recording
        command: ["sh", "-c", 'mkdir -p -m 700 "$1" && cd "$1" || exit; for f in recording work; do ' +
                  '[ -s $f.json ] && { p=$(sed -n \'s/.*"pid": *\\([0-9]*\\).*/\\1/p\' $f.json); [ -z "$p" ] || grep -q meeting-notes "/proc/$p/cmdline" 2>/dev/null; } || echo "{}" > $f.json; done', "sh", root.dir]
        onExited: { recFile.path = root.dir + "/recording.json"; workFile.path = root.dir + "/work.json"; if (Persist.automates) Quickshell.execDetached([root.script, "work"]); }
    }
    FileView { id: recFile; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: root.rec = root.read(text()) }
    FileView {
        id: workFile
        property bool first: true
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const was = root.work, now = root.read(text());
            root.work = now;
            if (!first && was.on && !now.on) root.finished(now);
            first = false;
        }
    }

    // ── start, stop, mark ──
    function start(forCall) {
        if (recording || starting.running) return;
        // a pretend call (development) never opens the real microphone
        if (Meeting.mockLive && !Quickshell.env("LUMEN_MEETING_TEST_ME")) return;
        const call = forCall === true || Meeting.live;
        catchup = null;
        starting.command = [script, "start", "--app", Meeting.live ? Meeting.appName : "", "--notes", Notes.dir, "--lang", prefs.language]
            .concat(prefs.keepAudio ? ["--keep"] : [], call ? ["--call"] : []);
        starting.running = true;
    }
    Process { id: starting }
    function stop() { if (recording) Quickshell.execDetached([script, "stop"]); }
    function discard() { if (recording) Quickshell.execDetached([script, "cancel"]); }
    function mark() {
        if (!recording) return;
        Quickshell.execDetached([script, "mark"]);
        Island.system("star", "Marked", "It gets its own place in the notes");
    }
    onRecordingChanged: if (!recording) { catchup = null; if (catching.running) catching.running = false; }

    // The call is over, and stays over: a dropped connection isn't the end
    Timer { running: root.recording && root.byCall && !Meeting.live; interval: Quickshell.env("LUMEN_MEETING_TEST_ME") ? 2000 : 20000; onTriggered: root.stop() }

    // ── "what did I miss?" ──
    property var catchup: null                          // {points, asked, last, minutes}
    readonly property bool catchingUp: catching.running
    function catchUp(minutes) {
        if (!recording || catching.running) return;
        catchup = null;
        catching.command = [script, "catchup", "--minutes", String(minutes ?? 5)];
        catching.running = true;
    }
    Process {
        id: catching
        stdout: StdioCollector { onStreamFinished: { const c = root.read(text); if (root.recording && c.last) root.catchup = c; } }
    }

    // ── the notes are ready ──
    function finished(w) {
        if (!Persist.automates && !Quickshell.env("LUMEN_MEETING_TEST_ME")) return;
        if (w.error) {
            Halo.say({ key: "meeting", icon: "error", title: "Couldn't write the notes", text: (w.why ? w.why + ". " : "") + "The recording is safe.", tone: "concerned", level: "asked", duration: 15000, speak: false,
                       actions: [{ label: "Try again", icon: "refresh", run: () => root.retry() }] });
            return;
        }
        Notes.refresh();
        list();
        Halo.say({ key: "meeting", icon: "summarize", title: w.empty ? "Nobody was heard on that call" : w.title, tone: "happy", level: "asked", duration: 20000, speak: false,
                   text: w.empty ? "The note is empty." : w.summary || "What was said is in Notes.",
                   actions: [{ label: "Open", icon: "open_in_new", run: () => Notes.launch(w.note) },
                             w.todos > 0 ? { label: w.todos === 1 ? "Add your to-do" : "Add your " + w.todos + " to-dos", icon: "add_task", run: () => root.addTodos(w.note) } : null,
                             w.summary ? { label: "Copy", icon: "content_copy", run: () => root.copy(w.note) } : null].filter(a => a) });
    }
    function retry() { Quickshell.execDetached([script, "work"]); }
    function copy(file) {
        Quickshell.execDetached(["sh", "-c", '"$1" summary "$2" | wl-copy', "sh", script, Notes.pathOf(file)]);
        Island.system("content_copy", "Copied", "The notes, without the transcript");
    }

    // Yours (and the ones with no name) into the planner; never twice
    function addTodos(file) { if (todos.running) return; todos.command = [script, "todos", Notes.pathOf(file)]; todos.running = true; }
    Process {
        id: todos
        stdout: StdioCollector {
            onStreamFinished: {
                let l = []; try { l = JSON.parse(text); } catch (e) { return; }
                const have = Planner.todos.map(t => t.text);
                const mine = l.filter(t => t.mine).map(t => t.text).filter(t => !have.includes(t));
                mine.forEach(t => Planner.addTodo(t));
                Island.system("add_task", mine.length ? mine.length + (mine.length === 1 ? " to-do added" : " to-dos added") : "Already in your planner", "");
            }
        }
    }

    // ── past meetings ──
    property var past: []
    function list() { if (!lister.running) { lister.command = [script, "list", "--notes", Notes.dir, "--count", "6"]; lister.running = true; } }
    Process { id: lister; stdout: StdioCollector { onStreamFinished: { try { root.past = JSON.parse(text); } catch (e) {} } } }

    GlobalShortcut { appid: "lumen"; name: "meetingNotes"; description: "Meeting: take notes, then mark a moment"; onPressed: root.recording ? root.mark() : root.start() }
    IpcHandler {
        target: "meeting"
        function notes(): void { root.start(); }
        function stop(): void { root.stop(); }
        function mark(): void { root.mark(); }
        function catchUp(): void { root.catchUp(5); }
        function state(): string { return JSON.stringify({ rec: root.rec, work: root.work, byCall: root.byCall, catchup: root.catchup, past: root.past.length }); }
    }
}

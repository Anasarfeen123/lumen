pragma Singleton
// The left sidebar's data: to-dos, agenda events and a scratchpad note.
// Stored in ~/.local/state/lumen/planner.json and ~/Notes/Scratchpad.md (plain files you
// can read or back up). Events get an island reminder before (10 minutes, Settings).
//
// Quick event entry understands:  [day] [time] title
//   day   today · tomorrow · mon…sun (next one) · 2026-10-02 · 2/10 (d/m)
//   time  18:00 · 9:30 · 6pm · 6-7:30pm      e.g. "fri 6pm Gym", "tomorrow 9:30 Standup"
//   and   @ place · for 2h · every day/weekday/week/month/year (rules in plan.js)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme
import "plan.js" as Plan

Singleton {
    id: root
    property bool open: false
    onOpenChanged: open ? SurfaceState.claim(root) : SurfaceState.release(root)
    Connections {
        target: SurfaceState
        function onActiveChanged() { if (root.open && SurfaceState.active !== root) root.open = false; }
    }
    function toggle() { open = !open; }
    GlobalShortcut { appid: "lumen"; name: "planner"; description: "Your day: weather, agenda, to-dos, notes"; onPressed: root.toggle() }
    // Dev only (LUMEN_DEV)
    IpcHandler {
        target: "plannerTest"
        enabled: Quickshell.env("LUMEN_DEV") === "1"
        function event(t: string): string { return root.addEvent(t) ? "added" : "unparsed"; }
        function parse(t: string): string { const e = root.parse(t); return e ? e.title + " @ " + new Date(e.when).toString() : "null"; }
        function todo(t: string): void { root.addTodo(t); }
        function reset(): void { data.todos = []; data.events = []; }
        function place(q: string): void { Weather.setPlace(q); }
        function noPlace(): void { Weather.clearPlace(); }
        function sunInfo(): string { return Sun.phase + " rise " + Qt.formatTime(Sun.sunrise, "HH:mm") + " set " + Qt.formatTime(Sun.sunset, "HH:mm") + (Sun.known ? " (" + Sun.place.name + ")" : " (default)") + " light: " + NightLight.wanted() + " slot: " + Wallpapers.slotFor(Sun.phase); }
    }
    // open on a tab: today | calendar | todo | week (the window follows it)
    property string wantTab: ""
    function openTab(t) { wantTab = ""; wantTab = t; open = true; }
    IpcHandler { target: "planner"; function toggle(): void { root.toggle(); } function open(): void { root.open = true; } function close(): void { root.open = false; }
                 function tab(t: string): void { root.openTab(t); } }

    readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lumen"
    readonly property alias todos: data.todos
    readonly property alias events: data.events
    property string notes: ""

    FileView {
        id: file
        path: root.dir + "/planner.json"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: data
            property var todos: []        // { text, done }
            property var events: []       // { title, when (ms), reminded }
        }
    }
    // The scratchpad is a Lumen Notes note (~/Notes/Scratchpad.md), so it syncs
    // to your phone like the rest; notes.py moved the old notes.md in.
    FileView {
        id: notesFile
        path: Notes.ready ? Notes.scratchFile : ""
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.notes = text()
    }
    Timer { id: notesSave; interval: 600; onTriggered: notesFile.setText(root.notes) }
    function setNotes(t) { if (t === notes) return; notes = t; notesSave.restart(); }

    // ── to-dos ──
    function addTodo(t) { t = t.trim(); if (t) data.todos = data.todos.concat([{ text: t, done: false }]); }
    function toggleTodo(i) { const a = data.todos.slice(); a[i] = { text: a[i].text, done: !a[i].done }; data.todos = a; }
    function removeTodo(i) { data.todos = data.todos.filter((_, j) => j !== i); }
    function clearDone() { data.todos = data.todos.filter(t => !t.done); }

    // ── events ──
    readonly property var upcoming: {
        // Timed: keep for an hour after they start · all-day: until the day ends.
        // AmazeCC's exams and holidays join in, read-only (external: true, no index).
        const now = Date.now();
        return (data.events ?? []).map((e, i) => { const w = Plan.next(e, e.allDay ? new Date().setHours(0, 0, 0, 0) : now - 3600000);       // a repeat: its next time
                                                         return Object.assign({ index: i }, e, { when: w, end: e.end ? e.end + w - e.when : 0 }); })
                                   .concat(Amazecc.agenda)
                                   .concat(Accounts.events)                // your calendars (iCal links), read-only
                                   .filter(e => e.allDay ? (e.until ?? e.when) + 86400000 > now : Math.max(e.when + 3600000, e.end || 0) > now)
                                   .sort((a, b) => a.when - b.when);
    }
    function addEvent(input) {
        const e = parse(input);
        if (!e) return false;
        const n = { title: e.title, when: e.when, allDay: e.allDay, reminded: e.allDay };
        if (e.end) n.end = e.end;
        if (e.place) n.place = e.place;
        if (e.repeat) n.repeat = e.repeat;
        if (editing >= 0) { data.events = data.events.map((x, i) => i === editing ? n : x); editing = -1; }
        else data.events = data.events.concat([n]);
        return true;
    }
    property int editing: -1            // the one being changed, by typing it again
    function typed(i) { return Plan.text(data.events[i]); }
    property var removed: null          // the last one taken out, for a moment, to put back
    Timer { id: forget; interval: 8000; onTriggered: root.removed = null }
    function putBack() { if (removed) data.events = data.events.concat([removed]); removed = null; }
    // an .ics file's events, as your own
    function bringIn(list) { data.events = data.events.concat(list.map(e => ({ title: e.title, when: e.when, end: e.end, allDay: e.allDay, until: e.until, place: e.location, call: e.call, reminded: e.allDay }))); }
    // Everything as it is now, and back to it (undoing what Halo put in)
    function keep() { return { events: data.events, todos: data.todos, notes }; }
    function same(k) { return JSON.stringify(k) === JSON.stringify(keep()); }
    function backTo(k) { data.events = k.events; data.todos = k.todos; setNotes(k.notes); }
    // An event at an exact time (Halo's study plan)
    function addEventAt(title, when, allDay) {
        data.events = data.events.concat([{ title, when, allDay: !!allDay }]).sort((a, b) => a.when - b.when);
    }
    function removeEvent(i) { removed = data.events[i]; forget.restart(); editing = -1; data.events = data.events.filter((_, j) => j !== i); }

    function parse(input) { return Plan.parse(input, new Date(), picked); }
    property var picked: null           // the day chosen in the month, for what you add
    function onDay(date) {
        const own = (data.events ?? []).map((e, i) => Object.assign({ index: i }, e));
        return Plan.on(own.concat(Amazecc.agenda).concat(Accounts.events), date);
    }
    readonly property var repeatNames: ({ day: "every day", weekday: "on weekdays", week: "every week", month: "every month", year: "every year" })
    // "18:00–19:30 · Hall 2 · every week"
    function about(e, noDay) {
        const t = ms => Qt.formatTime(new Date(ms), Theme.timeFormatFull);
        const when = noDay ? (e.allDay ? "All day" : t(e.when)) : whenLabel(e.when, e.allDay);
        return [when + (e.end > e.when && !e.allDay ? "–" + t(e.end) : ""), e.place, e.detail, repeatNames[e.repeat]].filter(x => x).join(" · ");
    }
    readonly property var call: /https:\/\/(?:[\w-]+\.)*(?:zoom\.us|meet\.google\.com|teams\.(?:microsoft|live)\.com|webex\.com|meet\.jit\.si|whereby\.com)\/\S+/
    function callOf(e) { return e.call || ((e.place ?? "") + " " + (e.title ?? "")).match(call)?.[0] || ""; }

    function whenLabel(ms, allDay) {
        const d = new Date(ms), now = new Date();
        const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        const dd = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - today) / 86400000);
        const time = allDay ? "all day" : Qt.formatTime(d, Theme.timeFormatFull);
        if (dd === 0) return "Today · " + time;
        if (dd === 1) return "Tomorrow · " + time;
        if (dd < 7) return Qt.formatDate(d, "dddd") + " · " + time;
        return Qt.formatDate(d, "ddd d MMM") + " · " + time;
    }

    // Reminders: a while before (Persist remindBefore), once. Yours, and your linked
    // calendars'; AmazeCC does its own.
    readonly property int before: Persist.data.remindBefore ?? 10
    property var told: ({})             // linked events already said: key → when
    function remind(e) {
        const mins = Math.max(0, Math.round((e.when - Date.now()) / 60000)), link = callOf(e);
        const detail = [mins === 0 ? "Starting now" : "In " + mins + " min", e.place || (/^https?:/.test(e.location ?? "") ? "" : e.location)].filter(x => x).join(" · ");
        if (link) Halo.say({ key: "event", icon: "videocam", title: e.title, text: detail, level: "important", duration: 30000, actions: [{ label: "Join", icon: "videocam", run: () => Qt.openUrlExternally(link) }] });
        else Island.notice("event", e.title, detail);
    }
    Timer {
        interval: 30000; running: Persist.automates || Quickshell.env("LUMEN_DEV") === "1"; repeat: true; triggeredOnStart: true
        onTriggered: {
            if (root.before < 0) return;
            const now = Date.now();
            const due = w => w - now <= root.before * 60000 && w - now > -5 * 60000;
            let changed = false;
            const a = (data.events ?? []).map(e => {
                if (e.allDay) return e;
                const w = Plan.next(e, now - 5 * 60000);
                if (!due(w) || (e.repeat ? e.toldAt === w : e.reminded)) return e;
                root.remind(Object.assign({}, e, { when: w }));
                changed = true;
                return Object.assign({}, e, { reminded: true, toldAt: w });
            });
            if (changed) data.events = a;
            const t = {};
            for (const e of Accounts.events) {
                if (e.allDay || !due(e.when)) continue;
                const k = e.calendar + e.title + e.when;
                t[k] = e.when;
                if (!root.told[k]) root.remind(e);
            }
            root.told = t;
        }
    }
}

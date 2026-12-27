pragma Singleton
// Halo — what Lumen's assistant does itself (services/Ai.qml answers the rest).
// It speaks up only when it's worth it:
//
//   say(card)      a Halo card in the island (and, if you want, out loud):
//                  { key, icon?, title, text, tone: normal|happy|concerned,
//                    level: urgent|important|chatter|asked, actions: [{ label,
//                    icon, run }], speak?: string | false, duration? }
//   chattiness     silent     only urgent things (and answers to you)
//                  helpful    + things you'd want to know (default)
//                  companion  + greetings and small check-ins
//   quiet          on a call, in a game, presenting, fullscreen, Focus, Do Not
//                  Disturb, locked: cards wait and come back as one summary
//
//   handle(text)   Jarvis-style requests that Lumen can simply do: "turn on
//                  dark mode", "volume 40", "timer 10 min", "remind me at 9
//                  to call mum", "what did I miss", "how's my computer".
//                  Anything else goes to the model. Destructive things
//                  (shut down, log out…) always ask first.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.theme

Singleton {
    id: root

    // ── who it is ──
    readonly property string name: (Persist.data.haloName ?? "").trim() || "Halo"
    readonly property string character: Persist.data.haloCharacter ?? "friendly"
    readonly property string chattiness: Persist.data.haloChattiness ?? "helpful"
    property string firstName: ""
    readonly property string you: (Persist.data.haloCall ?? "").trim() || firstName
    Process {
        running: true
        command: ["sh", "-c", 'getent passwd "$(id -un)" | cut -d: -f5 | cut -d, -f1']
        stdout: StdioCollector { onStreamFinished: root.firstName = (text.trim().split(/\s+/)[0] ?? "") }
    }
    // How it talks, for the model (added to Halo's system prompt)
    readonly property string style: ({
        calm: "Speak plainly and briefly, with no exclamation marks or small talk.",
        friendly: "Be warm and encouraging, but brief.",
        jarvis: "Speak like a composed, quietly witty butler-assistant (in the spirit of JARVIS): crisp, polite, the occasional dry remark, never verbose. Don't call the user sir."
    })[character] ?? ""

    // ── quiet ──
    readonly property string quietWhy: Meeting.live ? "a call"
        : (GameMode.on || Context.kind === "game") ? "a game"
        : Context.presenting ? "presenting"
        : Context.fullscreen ? "fullscreen"
        : ["deep", "study", "work", "sleep"].includes(Focus.mode) ? "Focus"
        : Notifications.dnd ? "Do Not Disturb"
        : HaloExtras.sharing ? "sharing your screen"
        : Lock.locked ? "locked" : ""
    readonly property bool quiet: quietWhy !== ""

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // ── speaking up ──
    property var held: []               // cards that waited while it was quiet
    property var log: []                // what Halo said lately (newest last), for the panel
    function allowed(level) {
        if (level === "urgent" || level === "asked") return true;
        if (chattiness === "silent") return false;
        if (chattiness === "helpful") return level !== "chatter";
        return true;
    }
    property var capture: null          // someone reading what a card would say, without showing it
    function say(card) {
        if (capture) { capture(card); return; }
        // talking with Halo (the voice sheet): its answers go there
        if (Converse.open && (card.level ?? "important") !== "chatter") { card.time = Date.now(); Converse.card(card); return; }
        const level = card.level ?? "important";
        if (!allowed(level)) return;
        card.time = Date.now();
        card.duration = card.duration ?? 9000;
        // An answer to something you asked, with the panel open: it goes there —
        // and if Halo answered it itself, a way to put it to the model instead
        if (level === "asked" && Ai.open) {
            if (Ai.configured && Ai.lastLocal && Date.now() - Ai.lastLocalAt < 4000 && !(card.actions ?? []).some(a => a?.forceAi)) {
                const q = Ai.lastLocal;
                card.actions = (card.actions ?? []).concat([{ label: "Ask the AI instead", icon: "auto_awesome", forceAi: true, run: () => Ai.send("ai: " + q) }]);
            }
            Ai.note(card);
            if (card.speak !== false && Voice.wanted) Voice.say(card.speak ?? [card.title, card.text].filter(x => x).join(". "));
            return;
        }
        // Too long for the island: one tap shows all of it in Halo
        if (((card.text ?? "").split("\n").length > 4 || (card.text ?? "").length > 240) && !(card.actions ?? []).some(a => a?.full)) {
            const full = Object.assign({}, card);
            card.actions = (card.actions ?? []).concat([{ label: "Show all", icon: "open_in_full", full: true, run: () => { Ai.show(); Ai.note(full); } }]);
        }
        if (quiet && level !== "urgent" && level !== "asked" && !(level === "important" && card.throughQuiet)) {
            held = held.filter(c => c.key !== card.key).concat([card]).slice(-12);
            return;
        }
        log = log.filter(c => c.key !== card.key).concat([card]).slice(-20);
        Island.push({ kind: "halo", key: "halo:" + (card.key ?? "say"), priority: level === "urgent" ? Island.priority.notification : Island.priority.system,
                      duration: card.duration ?? 9000, queueable: true, force: true, data: card });
        if (card.speak !== false) Voice.say(card.speak ?? [card.title, card.text].filter(x => x).join(". "));
    }
    function forget(key) { log = log.filter(c => c.key !== key); held = held.filter(c => c.key !== key); }
    // Back from quiet: what waited, as one card
    onQuietChanged: if (!quiet && held.length) backTimer.restart()
    Timer {
        id: backTimer
        interval: 2500
        onTriggered: {
            if (root.quiet || !root.held.length) return;
            const h = root.held;
            root.held = [];
            if (h.length === 1) { root.say(h[0]); return; }
            root.log = root.log.concat(h).slice(-20);
            root.say({ key: "held", icon: "inbox", title: h.length + " things while you were busy",
                       text: h.map(c => c.title).join(" · "), level: "important",
                       actions: [{ label: "Show", icon: "auto_awesome", run: () => Ai.show() }] });
        }
    }

    // ── a few lines in its own voice ──
    function greeting() {
        const h = clock.date.getHours();
        const part = h < 5 ? "late" : h < 12 ? "morning" : h < 17 ? "afternoon" : "evening";
        const n = you ? ", " + you : "";
        // between midnight and five it's neither evening nor morning
        if (part === "late") return character === "jarvis" ? "Up late" + n + ". Everything's running as it should." : "Up late" + n + ".";
        if (character === "calm") return "Good " + part + n + ".";
        if (character === "jarvis") return "Good " + part + n + ". Everything's running as it should.";
        return (part === "morning" ? "Morning" : "Good " + part) + n + "!";
    }
    function done(what) {
        if (character === "calm") return what;
        if (character === "jarvis") return ["Done — ", "Very good — ", "Taken care of — "][Math.floor(Math.random() * 3)] + what.charAt(0).toLowerCase() + what.slice(1);
        // keep names as they are ("Do Not Disturb on"); lowercase a plain first word
        return "Got it — " + (/^[A-Z][a-z]+ [A-Z]/.test(what) ? what : what.charAt(0).toLowerCase() + what.slice(1));
    }

    // ── Jarvis: things Lumen can simply do ──
    // Returns null (not mine: ask the model) or { ok, title, text, glyph, ask?, run? }
    // Your phrases and what you mean first, then the exact requests, then slips put right (HaloSense)
    function intent(raw) {
        const q = bare(raw);
        return HaloSense.before(q) ?? known(raw) ?? HaloSense.after(q);
    }
    function bare(raw) {
        let q = raw.trim().replace(/[‘’]/g, "'").replace(/[.!?]+$/, "");
        // spoken requests come wrapped: "Hey Halo, can you tell me the time please"
        const nm = root.name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        q = q.replace(new RegExp("^(?:(?:hey|hi|ok|okay)[ ,]+)?(?:" + nm + "|halo)[,!. ]+", "i"), "")
             .replace(/^(?:(?:please|so|um+|uh+)[ ,]+)*(?:(?:can|could|would|will) you[ ,]+)?(?:please[ ,]+)?(?:tell me[ ,]+(?=(?:the|what|when|how|which|who)\b))?/i, "")
             .replace(/[ ,]+(?:please|for me|would you|will you|thanks|thank you|bro|bruh|now please)(?=$|[ ,]+(?:please|would you|thanks))/gi, "").replace(/[.!?]+$/, "").trim() || q;
        return q;
    }
    function known(raw) {
        const q = bare(raw);
        const lower = q.toLowerCase();
        // WhatsApp (services/Inbox.qml): "any messages?", "what did Arya say", "message Arya: …"
        const wa = Inbox.haloIntent(q);
        if (wa) return wa;
        // Your courses (services/Study.qml): only when a course is named
        const study = HaloExtras.studyIntent(q);
        if (study) return study;
        // Halo's own abilities
        if (/^(what did i miss|catch me up|anything new|while i was away|what happened)\b/i.test(lower))
            return { glyph: "inbox", title: "Catching you up", own: () => Brief.away(true) };
        if (/^(wrap ?up|how was my day|end of (the )?day|summari[sz]e (my|the) day|day summary)\b/i.test(lower))
            return { glyph: "nights_stay", title: "Your day", own: () => Brief.evening(true) };
        if (/^(good morning|brief me|morning brief|what'?s (on )?today|plan for today)\b/i.test(lower))
            return { glyph: "wb_sunny", title: "Today", own: () => Brief.morning(true) };
        if (/^(how'?s|how is|check|is) (my |the )?(computer|laptop|system|pc|machine|battery)\b|^(is anything|what'?s) (wrong|slowing)|^why is (it|my (computer|laptop)) (slow|hot|loud)|^health check/i.test(lower))
            return { glyph: "stethoscope", title: "Checking", own: () => Doctor.checkNow(true) };
        if (/^(let me |i want to |can i )?(draw|annotate|scribble) (on|over) (the |my )?screen|^(screen )?(pen|marker|ink)( mode)?$/i.test(lower))
            return { glyph: "draw", title: "Draw on the screen", own: () => { DrawState.open = true; } };
        const appWant = /^(?:open|show|launch|start)? ?(?:the )?(?:amazecc|college app|vtop app|vtop)(?: app)?(?: (timetable|attendance|marks|exams|grades|campus))?$/i.exec(lower);
        if (appWant)
            return { glyph: "school", title: "AmazeCC", own: () => Amazecc.launch(appWant[1] ?? "") };
        if (/^(circle|search) (to search|my screen|the screen|this)|^what'?s this on (my|the) screen|^lens$/i.test(lower))
            return { glyph: "gesture", title: "Circle to search", own: () => Lens.start() };
        // Memory: "remember that …", "what do you remember", "forget …"
        let mm;
        if ((mm = /^(?:please )?remember (?:that |this: ?)?(.{3,300})$/i.exec(q)) && !/^remember me\b/i.test(q))
            return { glyph: "bookmark_add", title: "I'll remember that", plain: true, run: () => root.remember(mm[1]) };
        if (/^(what do you (remember|know) about me|what have i told you|show (my )?memor(y|ies)|my memor(y|ies))$/.test(lower))
            return { glyph: "bookmarks", title: "What I remember", own: () => root.say({ key: "memory", icon: "bookmarks", title: memory.length ? "What I remember (" + memory.length + ")" : "Nothing yet",
                     text: memory.length ? memory.map(x => "• " + x.text).join("\n") : "Tell me “remember that my roll number is …” and I'll keep it — you can see and delete everything in Settings → Halo.",
                     level: "asked", duration: 15000, actions: memory.length ? [{ label: "Manage", icon: "settings", run: () => SettingsState.launch("ai") }] : [] }) };
        if ((mm = /^forget (?:that |about |the fact that )?(.+)$/i.exec(q))) {
            const what = mm[1].toLowerCase();
            if (/^(everything|all of it|all)$/.test(what))
                return { glyph: "delete_sweep", title: "Forget everything I remember", ask: true, run: () => { Persist.data.haloMemory = []; } };
            const hit = memory.find(x => x.text.toLowerCase().includes(what)) ?? memory.find(x => what.split(/\s+/).filter(w => w.length > 3).some(w => x.text.toLowerCase().includes(w)));
            return hit ? { glyph: "bookmark_remove", title: "Forgotten: " + hit.text, plain: true, run: () => root.forgetItem(hit) }
                       : { glyph: "bookmark", title: "I don't remember anything like that", already: true };
        }
        // Quiz me on a topic — your matching note comes along
        if ((mm = /^(?:quiz|test) me(?: on| about)? (.+)$/i.exec(q))) {
            const topic = mm[1].replace(/^(my |the )/i, "").replace(/ notes?$/i, "");
            const words = topic.toLowerCase().split(/\s+/).filter(w => w.length > 1);
            const note = Notes.all.find(n => words.every(w => n.title.toLowerCase().includes(w))) ?? Notes.all.find(n => words.some(w => w.length > 3 && n.title.toLowerCase().includes(w)));
            return { glyph: "quiz", title: "Quiz on " + topic, own: () => {
                if (note) Ai.files = [Notes.pathOf(note.file)];
                Ai.show();
                Ai.send("/quiz " + topic + (note ? " (from my note “" + note.title + "”)" : ""));
            } };
        }
        // Alarms and the world clock (services/Alarms.qml)
        {
            const l = lower;
            if (/^(snooze|snooze (it|the alarm)|5 more minutes|ten more minutes)$/.test(l) && Alarms.ringing)
                return { glyph: "snooze", title: "Snoozed", plain: true, run: () => Alarms.snooze() };
            if (/^(stop|stop (it|the alarm)|turn (it|the alarm) off|i'?m up|i'?m awake)$/.test(l) && Alarms.ringing)
                return { glyph: "alarm_off", title: "Alarm stopped", plain: true, run: () => Alarms.stop() };
            if (/^(turn off|cancel|delete|clear|disable|remove) (all )?(my |the )?alarms?$|^no alarms?( tomorrow)?$/.test(l))
                return Alarms.list.some(a => a.on) ? { glyph: "alarm_off", title: "Alarms off", plain: true, run: () => Alarms.allOff() } : { glyph: "alarm_off", title: "No alarms are on", already: true };
            if (/^(my |what |which |show (me )?(my )?|list (my )?)?alarms?( do i have| are (set|on))?$|^(when('?s| is)|what time is) my (next )?alarm$/.test(l)) {
                const up = Alarms.upcoming;
                return { glyph: "alarm", title: up.length ? "Next alarm " + Alarms.inText(up[0].at) : "No alarms on", own: () => say({ key: "alarms", icon: "alarm", level: "asked", duration: 14000,
                         title: up.length ? "Next alarm " + Alarms.inText(up[0].at) : "No alarms on",
                         text: Alarms.list.length ? Alarms.list.map(a => (a.on ? "● " : "○ ") + Alarms.describe(a)).join("\n") : "Say “wake me up at 7” or “alarm every weekday at 6:30”.",
                         actions: up.length ? [{ label: "All off", icon: "alarm_off", run: () => Alarms.allOff() }] : [] }) };
            }
            let am;
            if ((am = /^(?:set (?:an |my |the )?alarm|alarm|wake me(?: up)?|get me up)\b(.*)$/.exec(l)) && Alarms.parseTime(am[1])) {
                const t = Alarms.parseTime(am[1]), days = Alarms.parseDays(am[1]);
                // what's left once the time and the days are taken out: "to go to the gym" → "go to the gym"
                const label = am[1].replace(/\b\d{1,2}(?:[:.]\d{2})?\s*(?:am|pm|a\.m\.|p\.m\.)?/g, "")
                                   .replace(/\b(every\s*)?(day|daily|weekdays?|weekends?|((mon|tues?|wed(nes)?|thu(rs)?|fri|sat(ur)?|sun)(day)?s?(,|\s|and)*)+)\b|\b((in the )?(morning|evening)|tonight|tomorrow)\b/g, "")
                                   .replace(/^\s*((at|for|on|o'?clock)\s+)*/, "").replace(/^(for|to|called|labell?ed)\s+/, "").replace(/\s+/g, " ").trim();
                const a = { time: t, days, label, on: true };
                const at = Alarms.nextAt(a);
                return { glyph: "alarm_add", title: "Alarm " + Alarms.timeText(t) + " · " + Alarms.daysText(days) + (at ? " (" + Alarms.inText(at) + ")" : ""), plain: true,
                         run: () => Alarms.add(t, days, label) };
            }
            let wc;
            if ((wc = /^(?:what(?:'?s| is) the )?time (?:is it )?(?:now )?in ([a-z .]+)$|^what time is it in ([a-z .]+)$/.exec(l))) {
                const place = (wc[1] ?? wc[2]).trim();
                return { glyph: "public", title: "Time in " + place, own: () => Alarms.timeIn(place, r => say({ key: "worldclock", icon: "public", level: "asked",
                         title: r ? Alarms.timeText(r.time) + " in " + place.replace(/\b\w/g, c => c.toUpperCase()) : "I don't know that place",
                         text: r ? r.day + " · " + (r.diff === 0 ? "same time as here" : Math.abs(r.diff) + " h " + (r.diff > 0 ? "ahead of" : "behind") + " you") + " · " + r.zone.replace(/_/g, " ")
                                 : "Try a city or a country, like “Tokyo” or “Germany”." })) };
            }
        }
        // Calendars and email
        const acc = Accounts.intent(q);
        if (acc) return acc;
        // College (AmazeCC): next class, attendance, skipping, marks, FAT targets, exams
        const college = HaloCollege.intent(q);
        if (college) return college;
        // Reminders: "remind me in 20 min to …", "remind me at 9 (pm) to …"
        let m = /^remind me (?:in |after )?(.+?) (?:to|that|about) (.+)$/i.exec(q) ?? /^remind me to (.+?) (?:in|at|after) (.+)$/i.exec(q);
        if (m) {
            const swap = /^remind me to/i.test(q);
            const when = swap ? m[2] : m[1], what = swap ? m[1] : m[2];
            const at = whenFrom(when);
            if (at > Date.now()) return { glyph: "alarm", title: "I'll remind you " + whenText(at) + " — " + what, plain: true,
                                          run: () => addReminder(at, what) };
        }
        // Web pages, tidying, repairs, battery, updates, music, journal, lectures
        const ex = HaloExtras.intent(q);
        if (ex) return ex;
        // Windows, music, quick answers, files, reading aloud
        const extra = around(q, lower) ?? more(q, lower);
        if (extra) return extra;
        // Everything Lumen's search can do (actions, settings, timers, volume, apps, windows…)
        if (!/^(turn|switch|set|open|launch|start|stop|show|hide|lock|mute|unmute|enable|disable|toggle|play|pause|resume|next|previous|skip|take|record|go|put|make|close|end|kill|restore|save|dim|brighten|raise|lower|increase|decrease|change|run|timer|volume|vol|brightness|bright|caffeine|awake|stay awake|keep awake|screenshot|night light|dark mode|light mode|wifi|wi-fi|bluetooth|airplane|do not disturb|dnd|focus|sleep|suspend|restart|reboot|shut ?down|power off|log ?out)\b/i.test(lower))
            return null;
        let s = lower.replace(/^(please |can you |could you |hey |ok |okay )+/, "").replace(/ please$/, "");
        const want = /\bunmute\b/.test(s) ? false : /\bmute\b/.test(s) ? true
                   : /\b(on|enable|start)\b/.test(s) ? true : /\b(off|disable|stop)\b/.test(s) ? false : null;
        s = s.replace(/^(turn|switch) (on|off) (the )?/, "").replace(/^(turn|switch|toggle|enable|disable) (the )?/, "").replace(/ (on|off)$/, "")
             .replace(/^(set|change) (the )?(volume|brightness) (to )?(\d+)%?$/, "$3 $5").replace(/^(open|launch|start) (the )?/, "")
             .replace(/^(go|put) (to )?/, "").replace(/^make (it|the screen) /, "");
        s = s.replace(/\bwi-fi\b/, "wifi").replace(/\bdnd\b/, "do not disturb");
        const res = Search.searchResults(s).filter(r => ["command", "timer", "action", "app", "window"].includes(r.kind) && r.run && r.badge !== "");
        // the search is generous; doing something isn't: a word you said must be in what it found
        const said = s.replace(/-/g, "").split(/\s+/).filter(w => w.length > 2 && !/^(open|launch|start|show|make|the|and|for|some|this|that|more|less|with|down|off)$/.test(w));
        const fits = x => {
            if (!["action", "app", "window"].includes(x.kind)) return true;
            const has = [x.title, x.keys].join(" ").toLowerCase().replace(/-/g, "").split(/[^a-z0-9]+/);
            return said.some(w => has.some(h => h.startsWith(w))) || (x.kind === "app" && said.length === 1 && s === said[0] && /^(open|launch|start)\b/.test(lower));
        };
        const r = res.find(x => x.title.toLowerCase() === s) ?? res.find(fits);
        if (!r) return null;
        // a toggle already in the state you asked for
        if (r.kind === "action" && want !== null && (r.badge === "On" || r.badge === "Off") && (r.badge === "On") === want)
            return { glyph: r.glyph ?? "check", title: r.title + " is already " + (want ? "on" : "off"), already: true };
        if (r.kind === "action" && want !== null && r.badge !== "On" && r.badge !== "Off" && r.group === "Settings") return null;
        return { glyph: r.glyph ?? "bolt", icon: r.icon ?? "", title: r.title, run: () => r.run(), ask: !!r.destructive, kind: r.kind, doneTitle: doneTitle(r) };
    }
    // ── a question for a model, and there isn't one ──
    function webSearch(q) { Quickshell.execDetached(["xdg-open", Search.webSearchUrl.replace("%s", encodeURIComponent(q))]); }
    function noModel(q) {
        return { key: "nomodel", icon: "travel_explore", title: "That one needs a model or the web", text: "", level: "asked", duration: 14000, speak: "I'd need a model for that, or I can search the web.",
                 actions: [{ label: "Search the web", icon: "travel_explore", run: () => webSearch(q) }]
                     .concat(Ai.localReady ? [{ label: "Use " + Ai.textModel.replace(/:.*$/, "") + " here", icon: "memory", run: () => { Ai.setModel("ollama", "auto"); Ai.show(); Ai.send("ai: " + q); } }]
                                           : [{ label: "Choose a model", icon: "settings", run: () => SettingsState.launch("ai-models") }]) };
    }

    // ── several things in one go: "dark theme, volume 40 and pause the music" ──
    // Only when Halo can do every part itself and none of them needs asking first.
    readonly property var doing: /^(turn|switch|set|open|launch|start|stop|show|hide|mute|unmute|enable|disable|play|pause|resume|next|skip|dim|brighten|lower|raise|close|maximi[sz]e|minimi[sz]e|volume|brightness|timer|lock|more|clear|move|put|go|keep|dark|light|dusk|midnight|oled|paper)\b/i
    function steps(raw) {
        const q = raw.trim().replace(/[.!?]+$/, "").replace(/^(?:(?:hey|ok|okay|please|halo|can you|could you)[ ,]+)+/i, "");
        if (q.length > 160 || !doing.test(q)) return null;
        const parts = q.split(/\s*,\s*(?:and\s+)?(?:then\s+)?|\s+and\s+(?:then\s+)?|\s+then\s+|\s*;\s*/i).filter(p => p);
        if (parts.length < 2 || parts.length > 5) return null;
        const out = [];
        let verb = "";
        for (const p of parts) {
            const v = /^((?:turn|switch) (?:on|off)|open|launch|close|start|enable|disable|mute|unmute)\b/i.exec(p);
            if (v) verb = v[1];
            else if (!doing.test(p) && (!verb || p.split(/\s+/).length > 3)) return null;        // "rock and roll" isn't two things
            const it = intent(doing.test(p) ? p : verb + " " + p);
            if (!it || it.ask || (!it.run && !it.already)) return null;
            out.push(it);
        }
        return out;
    }
    function can(raw) { return !!(steps(raw) || HaloPlan.plan(raw) || intent(raw)); }

    // ── "undo that": the sound, the light, the theme, Do Not Disturb… as they were ──
    property var before: null           // how things were before the last thing Halo did
    function now() {
        return { at: Date.now(), volume: Audio.volume, muted: Audio.muted, mic: Audio.micMuted, brightness: Brightness.value, theme: Theme.tokens.theme ?? "", accent: Theme.tokens.accent_name ?? "",
                 dnd: Notifications.dnd, night: NightLight.enabled, awake: Caffeine.on, preset: SoundPresets.current };
    }
    function undo() {
        const b = before, n = now(), back = [];
        before = null;
        if (!b || n.at - b.at > 600000) return "";
        if (Math.abs(b.volume - n.volume) > 0.005) { Audio.setVolume(b.volume); back.push("volume"); }
        if (b.muted !== n.muted) { Audio.toggleMute(); back.push("sound"); }
        if (b.mic !== n.mic) { Audio.toggleMicMute(); back.push("microphone"); }
        if (Brightness.available && Math.abs((b.brightness ?? 0) - (n.brightness ?? 0)) > 0.005) { Brightness.set(b.brightness); back.push("brightness"); }
        if (b.theme && b.theme !== n.theme) { Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "theme", b.theme]); back.push("theme"); }
        else if (b.accent && b.accent !== n.accent) { Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "accent", b.accent]); back.push("accent"); }
        if (b.dnd !== n.dnd) { Notifications.setDnd(b.dnd); back.push("Do Not Disturb"); }
        if (b.night !== n.night) { NightLight.toggle(); back.push("night light"); }
        if (b.awake !== n.awake) { Caffeine.toggle(); back.push("staying awake"); }
        if (b.preset !== n.preset) { SoundPresets.set(b.preset); back.push("sound preset"); }
        return back.join(", ");
    }

    // ── sums and conversions, by libqalculate ──
    function sum(q, raw) {
        sumProc.raw = raw; sumProc.running = false;
        sumProc.expr = Calc.normalise(q);
        sumProc.command = ["qalc", "-t", sumProc.expr];
        sumProc.running = true;
    }
    Process {
        id: sumProc
        property string raw: ""
        property string expr: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const r = text.trim();
                if (!r || r === sumProc.expr || /error|warning/i.test(r) || /[A-Za-z]{2,}\(/.test(r)) {      // not a sum after all
                    if (Ai.configured) Ai.send("ai: " + sumProc.raw); else root.say(root.noModel(sumProc.raw));
                    return;
                }
                const v = Calc.indian(r);
                root.say({ key: "fact", icon: "calculate", title: v, text: Calc.words(v), level: "asked", duration: 12000, speak: v,
                           actions: [{ label: "Copy", icon: "content_copy", run: () => Quickshell.execDetached(["wl-copy", "--", v.replace(/^≈\s*/, "")]) }] });
            }
        }
    }
    function weather(day) {
        if (!Weather.place) return { icon: "location_on", title: "Which city?", text: "Set it in the planner: click its weather line." };
        if (!Weather.ready) { Weather.refresh(); return { icon: "cloud_off", title: "No forecast yet", text: Weather.error || "Ask again in a moment." }; }
        const d = Weather.days[day], wet = d && d.code >= 51 && d.code <= 99;
        const range = d ? Math.round(d.min) + "° to " + Math.round(d.max) + "°" : "";
        const umbrella = wet ? " Take an umbrella." : "";
        if (day === 0) return { icon: Weather.icon(Weather.now.code, Weather.now.isDay), title: Math.round(Weather.now.temp) + "°, " + Weather.describe(Weather.now.code).toLowerCase(),
                                text: "Today: " + (d ? Weather.describe(d.code).toLowerCase() + ", " : "") + range + (umbrella ? "." + umbrella : "") };
        return { icon: Weather.icon(d?.code ?? 0, true), title: "Tomorrow: " + (d ? Weather.describe(d.code).toLowerCase() : "no forecast"), text: range ? range + (umbrella ? "." + umbrella : "") : "" };
    }

    // ── games, layouts, one app's sound, sound presets, translations, sums, the weather ──
    function around(q, lower) {
        let m;
        const card = (glyph, title, c) => ({ glyph, title, own: () => root.say(Object.assign({ key: "fact", icon: glyph, title, text: "", level: "asked", duration: 9000 }, c())) });
        if (/^(undo( (that|it|this|the last (thing|change)))?|change (it|that) back)$/.test(lower))
            return card("undo", "Undo", () => { const what = undo(); return what ? { title: "Put back", text: what.charAt(0).toUpperCase() + what.slice(1) } : { title: "Nothing to put back" }; });
        // layouts
        if ((m = /^save (?:this|my|the|these)?\s*(?:layout|setup|windows)(?: as| called)? (.+)$/i.exec(q)))
            return { glyph: "bookmark_add", title: "Saved the layout “" + m[1] + "”", plain: true, run: () => Layouts.save(m[1]) };
        if ((m = /^(?:open|restore|load|start|switch to|bring back) (?:my |the )?(.+?) (?:layout|setup|windows)$/.exec(lower))) {
            const l = Layouts.find(m[1]);
            return l ? { glyph: "dashboard", title: "Opening the layout “" + Layouts.label(l) + "”", plain: true, run: () => Layouts.open(l) }
                     : { glyph: "dashboard", title: "No layout called “" + m[1] + "”", already: true };
        }
        // games
        if ((m = /^(?:play|launch|start|open) (?:the game )?(.{3,})$/.exec(lower))) {
            const g = Games.find(m[1]);
            if (g) return { glyph: "sports_esports", title: "Starting " + g.name, plain: true, run: () => Games.play(g) };
        }
        // one app's sound: "spotify volume 30", "turn librewolf down", "mute spotify"
        if ((m = /^(?:set |turn |change )?(?:the )?(.+?)(?:'s)? volume (?:to |at )?(\d{1,3}) ?%?$/.exec(lower)) ?? (m = /^(?:set |turn )(.+?) (?:to )(\d{1,3}) ?%$/.exec(lower))) {
            const g = Audio.groupFor("", m[1]), v = Math.min(100, +m[2]);
            if (g) return { glyph: "volume_up", title: g.name + " at " + v + "%", plain: true, run: () => Audio.setGroupVolume(g, v / 100) };
        }
        if ((m = /^turn (up|down) (.+)$/.exec(lower)) || (m = /^(?:turn|make) (.+?) (up|down|louder|quieter|softer)$/.exec(lower))) {
            const first = /^(up|down)$/.test(m[1]), g = Audio.groupFor("", first ? m[2] : m[1]), up = /up|louder/.test(first ? m[1] : m[2]);
            if (g) return { glyph: up ? "volume_up" : "volume_down", title: g.name + (up ? " louder" : " quieter"), plain: true, run: () => Audio.setGroupVolume(g, Audio.groupVolume(g) + (up ? 0.2 : -0.2)) };
        }
        if ((m = /^(un)?mute (.+)$/.exec(lower))) {
            const g = Audio.groupFor("", m[2]);
            if (g) return Audio.groupMuted(g) === !m[1] ? { glyph: "volume_off", title: g.name + " is already " + (m[1] ? "on" : "muted"), already: true }
                                                       : { glyph: m[1] ? "volume_up" : "volume_off", title: g.name + (m[1] ? " unmuted" : " muted"), plain: true, run: () => Audio.toggleGroupMute(g) };
        }
        // sound presets
        if ((m = /^(?:(?:use |set |turn on )?(?:the )?(?:sound )?(?:preset )?(?:to )?)(more bass|bass boost|clear voices|warm|laptop speakers|plain|normal)(?: (?:sound|preset|sound preset))?$/.exec(lower)) && (/sound|preset|bass|voices/.test(lower))) {
            const id = ({ "more bass": "bass", "bass boost": "bass", "clear voices": "voice", warm: "warm", "laptop speakers": "speakers" })[m[1]] ?? "off";
            return { glyph: "graphic_eq", title: "Sound: " + SoundPresets.label(id), plain: true, run: () => SoundPresets.set(id) };
        }
        // translations
        if ((m = /^translate (.+)$/i.exec(q)) || (m = /^how (?:do|would) (?:you|i) say (.+)$/i.exec(q)) || (m = /^what(?:'s| is) (.+ in \w+)$/i.exec(q))) {
            const p = Translator.parse(m[1]);
            const named = p && new RegExp("(in|into|to)\\s+" + p.language + "$", "i").test(m[1]);
            if (p && !/^(this|that|it|the selection)$/i.test(p.text) && (named || /^translate/i.test(q)))
                return { glyph: "translate", title: "Translating", own: () => Translator.ask(p, (r, err) => root.say({ key: "fact", icon: "translate", title: r || "Couldn't translate that", text: r ? p.text + " · " + p.title : err, level: "asked", duration: 14000, speak: r || err,
                         actions: r ? [{ label: "Copy", icon: "content_copy", run: () => Quickshell.execDetached(["wl-copy", "--", r]) }] : [] })) };
        }
        // the theme, by name or just light and dark
        if ((m = /^(?:(?:turn on|switch to|change to|use|set|go|enable)\s+)?(?:the )?(dark|light|dusk|midnight|oled|paper)(?: (?:mode|theme))$/.exec(lower)) || (m = /^(?:set |change )(?:the )?theme to (dark|light|dusk|midnight|oled|paper)$/.exec(lower))) {
            const light = t => t === "light" || t === "paper", day = Persist.data.themeDay ?? "light", night = Persist.data.themeNight ?? "dark";
            const t = m[1] === "light" ? (light(day) ? day : "light") : m[1] === "dark" ? (light(night) ? "dark" : night) : m[1], name = t === "oled" ? "OLED" : t.charAt(0).toUpperCase() + t.slice(1);
            return Theme.tokens.theme === t ? { glyph: "palette", title: name + " is already on", already: true }
                : { glyph: light(t) ? "light_mode" : "dark_mode", title: name + " theme", plain: true, run: () => Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "theme", t]) };
        }
        // the weather
        if (lower.split(/\s+/).length <= 9 && (/^(what|how|is|will|do|should|tell|show|weather|forecast)\b/.test(lower) && /\b(weather|forecast|umbrella|rain|raining|temperature outside|hot outside|cold outside)\b/.test(lower)))
            return card("partly_cloudy_day", "Weather", () => weather(/tomorrow/.test(lower) ? 1 : 0));
        // sums: "15% of 240", "what's 5 ft in cm", "$40"
        if ((m = /^(?:(?:what(?:'?s| is)|how much is|calculate|compute|work out|convert|solve)\s+)?([\d(√$€£₹.-].*|(?:sqrt|sin|cos|tan|log|ln)\(.*)$/.exec(lower))
            && !/^\d{1,2}([:.]\d{2})?\s*(am|pm)?$/.test(m[1]) && (Calc.looksLikeMath(Calc.normalise(m[1])) || Calc.currencyWords.test(m[1]))) {
            const expr = m[1];
            if (/\b(in|to) the\b/.test(expr)) return null;            // "2 in the morning"
            return { glyph: "calculate", title: "Working it out", own: () => root.sum(expr, q) };
        }
        return null;
    }

    // ── more things Halo can simply do ──
    function hyprDo(cmd) { Quickshell.execDetached(["hyprctl", "dispatch", cmd]); }
    function answer(icon, title, text) { return { glyph: icon, title, own: () => root.say({ key: "fact", icon, title, text: text ?? "", level: "asked", tone: "normal", duration: 7000 }) }; }
    function more(q, lower) {
        let m;
        const trimThe = t => t.replace(/^(the|a|an|that|this) /i, "").replace(/ (button|link|tab|icon|option)$/i, "").replace(/^["“']|["”']$/g, "").trim();
        // ── timers, said naturally ("set a timer for 10 minutes", "a 25 minute timer") ──
        if ((m = /^(?:set|start|put on|make)(?: me)?(?: a| an)? (?:timer|countdown) (?:for |of )?(.+)$/i.exec(lower)) || (m = /^(?:set|start)(?: a| an)? (.+?) (?:timer|countdown)$/i.exec(lower))) {
            const ms = Countdown.parse(m[1].replace(/^half an? hour$/, "30 min").replace(/^(a|an|one) (hour|minute)/, "1 $2").replace(/\bminutes?\b/, "min").replace(/\bseconds?\b/, "s").replace(/\bhours?\b/, "h"));
            if (ms > 0) return { glyph: "timer", title: Countdown.fmt(ms) + " timer started", plain: true, run: () => Countdown.startTimer(ms, "") };
        }
        // ── windows and workspaces ──
        if ((m = /^(?:go to|switch to|show) workspace (\d+)$/.exec(lower)))
            return { glyph: "space_dashboard", title: "Workspace " + m[1], doneTitle: "On workspace " + m[1], run: () => hyprDo("hl.dsp.focus({ workspace = " + m[1] + " })") };
        if ((m = /^(?:move|send|put) (?:this|the|my)? ?(?:window|app)? ?to workspace (\d+)$/.exec(lower)))
            return { glyph: "move_group", title: "Moved to workspace " + m[1], plain: true, run: () => hyprDo("hl.dsp.window.move({ workspace = " + m[1] + " })") };
        if (/^(maximi[sz]e|make (it|this) (big|bigger|full))( (this|the|my) window| it)?$/.test(lower))
            return { glyph: "fullscreen", title: "Maximised", plain: true, run: () => hyprDo("hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\" })") };
        if (/^(full ?screen)( (this|the|my) window| it)?$/.test(lower))
            return { glyph: "fullscreen", title: "Fullscreen", plain: true, run: () => hyprDo("hl.dsp.window.fullscreen({ mode = \"fullscreen\", action = \"toggle\" })") };
        if (/^(float|unfloat|pop out|tile)( (this|the|my) window| it)?$/.test(lower))
            return { glyph: "picture_in_picture", title: "Floating or tiled", plain: true, run: () => { hyprDo("hl.dsp.window.float({ action = \"toggle\" })"); hyprDo("hl.dsp.window.center()"); } };
        if (/^(minimi[sz]e|hide|tuck away)( (this|the|my) window| it)?$/.test(lower))
            return { glyph: "minimize", title: "Tucked away (Super+Shift+H brings it back)", plain: true, run: () => hyprDo("hl.dsp.window.move({ workspace = \"special:minimized\", follow = false })") };
        if (/^close (this|the|my) window$/.test(lower)) {
            const t = Hyprland.activeToplevel?.title ?? "this window";
            return { glyph: "close", title: "Close “" + t.slice(0, 50) + "”", ask: true, run: () => hyprDo("hl.dsp.window.close()") };
        }

        // ── sound ──
        if ((m = /^(un)?mute( the)?( (sound|audio|volume|speakers?|laptop|everything))?$/.exec(lower))) {
            const want = !m[1];
            return Audio.muted === want ? { glyph: want ? "volume_off" : "volume_up", title: "Sound is already " + (want ? "muted" : "on"), already: true }
                                        : { glyph: want ? "volume_off" : "volume_up", title: want ? "Sound muted" : "Sound on", plain: true, run: () => Audio.toggleMute() };
        }
        if ((m = /^(un)?mute( the| my)? (mic|microphone)$/.exec(lower))) {
            const want = !m[1];
            return Audio.micMuted === want ? { glyph: want ? "mic_off" : "mic", title: "Microphone is already " + (want ? "off" : "on"), already: true }
                                           : { glyph: want ? "mic_off" : "mic", title: want ? "Microphone off" : "Microphone on", plain: true, run: () => Audio.toggleMicMute() };
        }
        // ── power and the screen ──
        if (/^(turn |switch )?(on )?(battery|power) saver( mode)?( on)?$|^save (the )?battery$|^(turn on|enable) (battery|power) saver$/.test(lower))
            return Power.saver ? { glyph: "energy_savings_leaf", title: "Battery saver is already on", already: true }
                               : { glyph: "energy_savings_leaf", title: "Battery saver on", plain: true, run: () => Power.saverOn() };
        if (/^(turn |switch )?(off )?(battery|power) saver( mode)? off$|^(turn off|disable) (battery|power) saver$|^balanced( mode)?$/.test(lower))
            return { glyph: "balance", title: "Balanced power", plain: true, run: () => Power.balanced() };
        if (/^(performance|turbo|full power)( mode)?( on)?$/.test(lower))
            return { glyph: "bolt", title: "Performance mode", plain: true, run: () => Power.performance() };
        if (/^(dim|darken)( the)?( screen| display)?( a bit| a little)?$|^(lower|reduce|decrease)( the)? brightness$|^(make )?(the )?screen darker$/.test(lower))
            return { glyph: "brightness_low", title: "Screen dimmed", plain: true, run: () => Brightness.set(Math.max(0.05, (Brightness.value ?? 0.5) - 0.25)) };
        if (/^(brighten|lighten)( the)?( screen| display)?( a bit| a little)?$|^(raise|increase)( the)? brightness$|^(make )?(the )?screen brighter$/.test(lower))
            return { glyph: "brightness_high", title: "Screen brighter", plain: true, run: () => Brightness.set(Math.min(1, (Brightness.value ?? 0.5) + 0.25)) };

        // ── picture in picture ──
        if (/^(?:show |open )?(?:the )?(?:music )?(?:mini ?player|music pip|music picture in picture)$|^pop (?:the )?music out$/.test(lower))
            return { glyph: "picture_in_picture_alt", title: "Mini player", plain: true, run: () => MusicApp.showPip() };
        if (/^(picture[- ]in[- ]picture|pip|pop (it|this|the (video|player|window)) out|float (the )?video|mini ?player)( (on|mode))?$/.test(lower))
            return { glyph: "picture_in_picture", title: "Picture in picture", plain: true, run: () => (Media.playing && Pip.playerWindow() ? Pip.popPlayer() : Pip.pop("")) };
        if ((m = /^(?:move|put) (?:the )?(?:pip|video|mini ?player|picture in picture) (?:to )?(?:the )?(top|bottom) (left|right)$/.exec(lower)))
            return { glyph: "picture_in_picture_alt", title: "Moved", plain: true, run: () => Pip.corner((m[1] === "top" ? "t" : "b") + (m[2] === "left" ? "l" : "r")) };
        if (Pip.active && /^(make (it|the (pip|video)) )?(bigger|larger|smaller)$/.test(lower))
            return { glyph: "aspect_ratio", title: /small/.test(lower) ? "Smaller" : "Bigger", plain: true, run: () => Pip.size(/small/.test(lower) ? "smaller" : "bigger") };
        if (Pip.active && /^(put it back|exit (pip|picture in picture)|close (the )?pip|pip off|stop picture in picture)$/.test(lower))
            return { glyph: "close_fullscreen", title: "Back in its place", plain: true, run: () => Pip.back() };
        if ((m = /^(?:stop|pause) (?:the )?music in (\d+) ?(?:min|minutes)$|^sleep timer (?:for )?(\d+)(?: ?min(?:utes)?)?$/.exec(lower)))
            return { glyph: "bedtime", title: "Music stops in " + (m[1] ?? m[2]) + " min", plain: true, run: () => Media.sleepIn(+(m[1] ?? m[2])) };
        // ── music ──
        if (/^(pause|stop)( the)? (music|song|playback|it)$|^pause$/.test(lower) && Media.playing)
            return { glyph: "pause", title: "Paused", plain: true, run: () => Media.toggle() };
        if (/^(play|resume|continue)( the)? (music|song|playback|it)$|^(play|resume)$/.test(lower) && !Media.playing && Media.present)
            return { glyph: "play_arrow", title: "Playing " + (Media.title || "again"), plain: true, run: () => Media.toggle() };
        if (/^(next|skip)( (song|track|this( song)?))?$/.test(lower) && Media.present)
            return { glyph: "skip_next", title: "Next track", plain: true, run: () => Media.next() };
        if (/^(previous|last|go back a)( song| track)$|^previous$/.test(lower) && Media.present)
            return { glyph: "skip_previous", title: "Previous track", plain: true, run: () => Media.previous() };
        if (/^(play|start|put on)( some| my| the)? music$/.test(lower) && !Media.present)
            return { glyph: "music_note", title: "Opening your music", plain: true, run: () => MusicApp.openApp() };
        if ((m = /^(?:play|put on|listen to) (?:me )?(?:the (?:song|track) |some )?(.{2,80})$/i.exec(q)) && !/^(a|an|the|my|some|with|next|previous|back|it|this|that|music)\b|\b(game|video|movie|sound)s?$/i.test(m[1]))
            return { glyph: "music_note", title: "Finding " + m[1], own: () => MusicApp.find(m[1]) };
        if (/^(what'?s|what is) (playing|this song|the song|on)\b/.test(lower))
            return Media.present ? answer("music_note", Media.title || "Something's playing", [Media.artist, Media.playing ? "playing" : "paused"].filter(x => x).join(" · "))
                                 : answer("music_off", "Nothing's playing", "");

        // ── quick answers ──
        if (/^(how much )?battery( left| level| status)?$|^how('?s| is) (the|my) battery$|^(how long will|when will) (the|my) battery/.test(lower)) {
            if (!Battery.available) return answer("power", "No battery", "This computer runs on mains power.");
            const pct = Math.round(Battery.percentage * 100) + "%";
            return answer(Battery.icon, pct + (Battery.pluggedIn ? (Battery.full ? " — full" : " and charging") : ""),
                          Battery.pluggedIn ? (Battery.timeToFull > 0 ? "Full in " + Battery.formatDuration(Battery.timeToFull) : "") : (Battery.forecastText ? "About " + Battery.forecastText + " left at this rate" : ""));
        }
        if (/^(what('?s| is) )?(the )?(current )?time( is it)?( now| right now)?$|^what time (is it|it is)( now| right now)?$|^(do you (know|have) )?the (current )?time$/.test(lower))
            return answer("schedule", Qt.formatTime(new Date(), Theme.timeFormatFull), Qt.formatDate(new Date(), "dddd d MMMM"));
        if (/^(what('?s| is) )?(the |today'?s )?date( today)?$|^what day is (it|today)( today)?$|^what('?s| is) (today|the day)$/.test(lower))
            return answer("calendar_today", Qt.formatDate(new Date(), "dddd d MMMM yyyy"), "");
        if (/^(what('?s| is) )?(my |the )?(wi-?fi|network)( name| called)?$|^which wi-?fi\b/.test(lower))
            return answer(Network.ssid ? "wifi" : "wifi_off", Network.ssid || "Not connected to Wi-Fi", "");

        // ── to the phone ──
        if (/^send (that|this|it|the answer) to (my )?phone$/.test(lower)) {
            const t = HaloPhone.lastAnswer();
            return !Link.phone ? { glyph: "mobile_off", title: "No phone linked — Settings → Phone", already: true }
                 : !t ? { glyph: "smartphone", title: "Nothing to send yet", already: true }
                 : { glyph: "send_to_mobile", title: "Sent to " + (Link.phone.name ?? "your phone"), plain: true, run: () => Link.sendText(t) };
        }
        // ── quiet, please ──
        if (/^(stop talking|be quiet|shut up|quiet|shh+|stop speaking|that'?s enough)$/.test(lower))
            return { glyph: "volume_off", title: "Okay", own: () => { Voice.stop(); Voice.cancel(); } };
        // ── reading aloud ──
        if (/^read (this|that|it|the selection|my selection|what i selected|my clipboard|the clipboard)( to me| aloud| out loud)?$/.test(lower))
            return { glyph: "record_voice_over", title: "Reading it", own: () => root.readAloud(/clipboard/.test(lower)) };

        // ── to-dos, notes, the calendar, the web ──
        if (/^(?:show (?:me )?|what'?s on |what are )?my (?:to-?dos?|to-?do list)$|^to-?dos?$/.test(lower))
            return { glyph: "checklist", title: "Your to-dos", own: () => {
                const open = Planner.todos.filter(t => !t.done);
                root.say({ key: "todos", icon: "checklist", title: open.length ? open.length + (open.length === 1 ? " thing to do" : " things to do") : "Nothing to do", text: open.slice(0, 10).map(t => "• " + t.text).join("\n"), level: "asked", duration: 12000 });
            } };
        if ((m = /^(?:add |put )(.+?) (?:to|on|in) (?:my |the )?(?:to-?dos?|to-?do list)$/i.exec(q)) || (m = /^(?:add (?:a |to )?)?(?:new )?to-?do:? (.+)$/i.exec(q)))
            return { glyph: "add_task", title: "Added to your to-dos: " + m[1], plain: true, run: () => Planner.addTodo(m[1]) };
        if ((m = /^(?:note:|note that|(?:take|make|add) a note:?(?: that)?) (.+)$/i.exec(q)))
            return { glyph: "note_add", title: "Noted: " + m[1], plain: true, run: () => Planner.setNotes((Planner.notes ? Planner.notes.replace(/\s*$/, "") + "\n" : "") + m[1] + "\n") };
        if ((m = /^(?:add|create|schedule|new) (?:an? )?(?:new )?(?:event|meeting|appointment):? (.+)$/i.exec(q)) || (m = /^(?:add|put) (.+) (?:to|on|in) (?:my |the )?(?:calendar|agenda)$/i.exec(q))) {
            // "Concert on friday at 7pm" as well as "fri 7pm Concert"
            const what = m[1].replace(/^(.+?)\s+(?:on\s+)?((?:today|tonight|tomorrow|(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*)(?:\s+(?:at\s+)?\d{1,2}(?::\d\d)?\s*(?:am|pm)?)?|(?:at\s+)?\d{1,2}(?::\d\d|(?::\d\d)?\s*(?:am|pm)))$/i, "$2 $1")
                             .replace(/\bat\s+(?=\d)/i, "").replace(/^((?:[a-z]+\s+)?\d{1,2})(?=\s+\D)(?!\s*(?:am|pm))/i, "$1:00");
            const e = Planner.parse(what);
            if (!e || !(e.timed || e.dayGiven)) return { glyph: "event", title: "When is it?", own: () => root.say({ key: "fact", icon: "event", title: "When is it?", text: "Say the day first, like “add event fri 7pm Concert”.", level: "asked" }) };
            return { glyph: "event", title: e.title + " · " + Planner.whenLabel(e.when, e.allDay), plain: true, run: () => Planner.addEvent(what) };
        }
        if (/^(?:show (?:me )?|what are )?my reminders$/.test(lower))
            return { glyph: "alarm", title: "Your reminders", own: () => root.say({ key: "fact", icon: "alarm", title: root.reminders.length ? "Your reminders" : "No reminders", level: "asked", duration: 12000,
                                                                                   text: root.reminders.map(r => "• " + root.whenText(r.at) + ", " + r.text).join("\n") }) };
        if ((m = (Ai.webMode === "off" ? /^(?:search the web for|search online for|google|web search:?) (.+)$/i : /^google (.+)$/i).exec(q)))
            return { glyph: "travel_explore", title: "Searching the web for " + m[1], plain: true, run: () => root.webSearch(m[1]) };

        // ── files ──
        if ((m = /^(?:open|show)(?: me)? (?:my |the )?(downloads?|documents?|pictures?|photos|music|videos?|desktop|home)(?: folder| directory)?$/.exec(lower))) {
            const f = m[1].replace(/^photos$/, "pictures").replace(/s?$/, "");
            const dir = ({ download: "DOWNLOAD", document: "DOCUMENTS", picture: "PICTURES", music: "MUSIC", video: "VIDEOS", desktop: "DESKTOP" })[f];
            return { glyph: "folder_open", title: "Opening " + (dir ? m[1][0].toUpperCase() + m[1].slice(1) : "your home folder"), plain: true,
                     run: () => Quickshell.execDetached(["sh", "-c", 'xdg-open "$([ -n "$1" ] && xdg-user-dir "$1" || echo "$HOME")"', "sh", dir ?? ""]) };
        }
        if ((m = /^(?:find|search for|look for|open|where(?:'s| is)) (?:my |the )?(?:file |document |pdf |notes? )?(.+?\.(?:pdf|docx?|pptx?|xlsx?|txt|md|png|jpe?g|zip|mp4|mp3|csv|py|c|cpp|java|js))$/i.exec(q))
            ?? (m = /^(?:find|search for|look for) (?:my |the )?(?:file|files|document|pdf|notes?) (?:called |named |about )?(.+)$/i.exec(q)))
            return { glyph: "search", title: "Looking for " + m[1], own: () => root.findFile(m[1]) };
        return null;
    }

    // Read the selection (or clipboard) aloud — even with spoken replies off
    function readAloud(clipboard) { readProc.command = ["sh", "-c", clipboard ? "wl-paste --no-newline 2>/dev/null | head -c 6000" : "wl-paste --primary --no-newline 2>/dev/null | head -c 6000"]; readProc.running = true; }
    Process {
        id: readProc
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (!t) { root.say({ key: "fact", icon: "record_voice_over", title: "Nothing to read", text: "Select some text first (or copy it and say “read my clipboard”).", level: "asked" }); return; }
                if (!Voice.canSpeak) { root.say({ key: "fact", icon: "volume_off", title: "I can't speak yet", text: "Install espeak-ng (sudo dnf install espeak-ng).", level: "asked" }); return; }
                Voice.say(t, true, true);
            }
        }
    }
    // Find files in your home by name (fd), newest first
    function findFile(name) {
        const words = name.trim().split(/\s+/).filter(w => w).map(w => w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"));
        fileProc.want = name;
        fileProc.command = ["sh", "-c", 'cd "$HOME" && fd -i -t f --max-results 40 --exclude ".*" -- "$1" 2>/dev/null | head -40 | while read -r f; do printf "%s\t%s\n" "$(stat -c %Y "$f" 2>/dev/null)" "$HOME/$f"; done | sort -rn | head -4 | cut -f2',
                            "sh", words.join(".*")];
        fileProc.running = true;
    }
    Process {
        id: fileProc
        property string want: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const files = text.split("\n").filter(f => f);
                if (!files.length) { root.say({ key: "fact", icon: "search_off", title: "No file called “" + fileProc.want + "”", text: "I looked through your home folder (hidden folders skipped).", level: "asked", tone: "concerned" }); return; }
                const nice = f => f.replace(Quickshell.env("HOME"), "~");
                root.say({ key: "files", icon: "description", title: files.length === 1 ? files[0].replace(/.*\//, "") : "Found " + files.length + " files",
                          text: files.map(nice).join("\n"), level: "asked", duration: 15000,
                          actions: files.slice(0, 3).map(f => {
                                       const name = f.replace(/.*\//, ""), dup = files.filter(g => g.replace(/.*\//, "") === name).length > 1;
                                       const dir = f.replace(/\/[^\/]*$/, "").replace(/.*\//, "");
                                       return { label: "Open " + name.slice(0, 22) + (dup ? " · " + dir.slice(0, 14) : ""), icon: "open_in_new", run: () => Qt.openUrlExternally("file://" + f) };
                                   })
                                   .concat([{ label: "Show in folder", icon: "folder_open", run: () => Quickshell.execDetached(["xdg-open", files[0].replace(/\/[^\/]*$/, "")]) },
                                            { label: "Ask about it", icon: "auto_awesome", run: () => Ai.askAboutFiles([files[0]], "file") }]) });
            }
        }
    }

    // What was done, said naturally: "Start a 25:00 timer" → "25:00 timer started"
    function doneTitle(r) {
        const t = r.title;
        let m;
        if ((m = /^Start a (.+) timer$/.exec(t))) return m[1] + " timer started";
        if (/^Start a stopwatch$/.test(t)) return "Stopwatch started";
        if ((m = /^Set (volume|brightness) to (.+)$/.exec(t))) return m[1].charAt(0).toUpperCase() + m[1].slice(1) + " at " + m[2];
        if ((m = /^Stay awake (.+)$/.exec(t))) return "Staying awake " + m[1];
        if (r.kind === "app") return "Opening " + t;
        if (r.kind === "window") return "Switched to " + t;
        if (r.kind === "action" && (r.badge === "On" || r.badge === "Off")) return t + (r.badge === "Off" ? " on" : " off");
        return t;
    }
    // "20 min" · "an hour" · "9" · "9 pm" · "21:30" · "tomorrow 8am" → ms epoch (0 if unreadable)
    function whenFrom(t) {
        t = t.trim().toLowerCase().replace(/^at /, "");
        const rel = Countdown.parse(t.replace(/^an? /, "1 ").replace(/^half an hour$/, "30m"));
        if (rel > 0 && !/^\d{1,2}(:\d{2})?\s*(am|pm)?$/.test(t)) return Date.now() + rel;
        const m = /^(tomorrow )?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/.exec(t);
        if (!m) return 0;
        let h = +m[2]; const min = +(m[3] ?? 0);
        if (m[4] === "pm" && h < 12) h += 12;
        if (m[4] === "am" && h === 12) h = 0;
        const now = new Date();
        let d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + (m[1] ? 1 : 0), h, min);
        if (!m[4] && !m[1] && h <= 12 && d.getTime() <= now.getTime()) d = new Date(d.getTime() + 12 * 3600000);   // "at 9" in the evening means 9 pm
        if (d.getTime() <= now.getTime()) d = new Date(d.getTime() + 86400000);
        return d.getTime();
    }
    function whenText(at) {
        const mins = Math.round((at - Date.now()) / 60000);
        if (mins < 90) return "in " + Math.max(1, mins) + " min";
        return Planner.whenLabel(at, false).replace(/^Today · /, "at ").replace(" · ", " at ").replace(/^Tomorrow/, "tomorrow");
    }
    // Do it (or ask first). Answers in the panel when it's open, else as a card.
    // Returns true when Halo handled the request itself.
    function handle(raw, where) {
        const many = steps(raw);
        if (many) {
            const was = now();
            for (const s of many) s.run?.();
            before = was;
            HaloSense.did(raw, "");
            say({ key: "act", icon: "done_all", title: many.map(s => s.plain || s.already ? s.title : (s.doneTitle ?? s.title)).join(" · "), level: "asked", tone: "happy", duration: 5000 });
            return true;
        }
        // several things, or one that needs your time worked out: shown first, done once you say so
        const plan = HaloPlan.plan(raw);
        if (plan) { HaloPlan.show(plan); return true; }
        const it = intent(raw);
        if (!it) return false;
        if (!/^(again|once more|same again|repeat that|(a (bit|little) )?(more|less)|undo.*)$/i.test(bare(raw))) HaloSense.did(bare(raw), it.title);
        if (it.own) { it.own(); return true; }
        const card = { key: "act", icon: it.glyph, title: it.title, level: "asked" };
        if (it.already) { card.tone = "normal"; card.speak = it.title; }
        else if (it.ask) {
            card.title = it.title + "?";
            card.text = "Nothing happens until you say so.";
            card.tone = "concerned";
            card.duration = 15000;
            card.actions = [{ label: it.title, icon: it.glyph, run: it.run }, { label: "Cancel", icon: "close", run: () => {} }];
        } else {
            before = now();
            it.run();
            card.title = it.plain ? it.title : done(it.doneTitle ?? it.title);
            card.tone = "happy";
            card.duration = it.text || it.offer?.length ? 7000 : 3500;
            if (it.text) card.text = it.text;
            if (it.offer?.length) card.actions = it.offer;
        }
        say(card);
        return true;
    }

    // ── talking to it (Super+Alt+H, or the mic in the panel) ──
    // The island shows it live: listening →
    // what you said → the answer, spoken if you want; "Open in Halo" continues.
    property string heard: ""
    property bool session: false        // a spoken question is being answered in the island
    function live(extra) {
        if (Converse.open) return;              // the voice sheet shows it
        Island.push(Object.assign({ kind: "halo", key: "halo:live", priority: Island.priority.system, duration: 25000, force: true,
                                    data: { key: "live", live: true } }, extra ?? {}));
    }
    function talk() {
        if (!Ai.open) { Converse.show(); return; }    // the voice sheet (Ai.open: the panel's own mic)
        if (Voice.listening) { Voice.stopListening(); return; }
        if (Ai.open) { Voice.listen(); return; }          // the panel shows it itself
        heard = "";
        Ai.prepare();
        Voice.listen();
        if (Voice.listening) live();
    }
    Connections {
        target: Voice
        function onHeard(text) { if (!Converse.open) root.ask(text); }
        function onMissed(why) {
            if (Converse.open) return;
            if (why === "cancelled") { Island.dismiss(); return; }
            const card = why === "no-stt"
                ? { key: "live", icon: "mic_off", title: "I can't hear yet", text: "Voice needs whisper.cpp — Settings → Halo shows how (it all stays on this computer).",
                    level: "asked", duration: 7000, actions: [{ label: "Set it up", icon: "settings", run: () => SettingsState.launch("ai") }] }
                : { key: "live", icon: "hearing", title: why === "nothing" ? "I didn't catch anything" : "I couldn't listen", text: why === "nothing" ? "" : why, level: "asked", duration: 2500, speak: false };
            if (Ai.open) Ai.error = card.title + (card.text ? " — " + card.text : "");
            else root.say(card);
        }
    }
    function ask(text) {
        heard = text;
        if (Ai.open) { Ai.send(text); return; }
        if (handle(text, "island")) return;
        if (!Ai.configured) {
            say(noModel(text));
            return;
        }
        session = true;
        live({ duration: 120000 });
        Ai.send(text);
    }
    // The answer to a spoken question, in the island (and aloud)
    function answered(answer, offer) {
        session = false;
        if (Converse.open) { Converse.answered(answer); return; }
        const plain = Voice.speakable(answer) || answer.replace(/\s+/g, " ").slice(0, 280);
        const ms = Math.max(8000, Math.min(20000, plain.length * 60));
        Island.push({ kind: "halo", key: "halo:live", priority: Island.priority.system, duration: ms, force: true,
                      data: { key: "live", icon: "auto_awesome", title: "“" + heard + "”", text: plain, answer, duration: ms,
                              actions: (offer ? [{ label: offer.title, icon: offer.icon, run: offer.actions[0].run }] : []).concat([{ label: "Open in Halo", icon: "open_in_full", run: () => Ai.show() },
                                        { label: "Copy", icon: "content_copy", run: () => Ai.copy(answer) }]) } });
        Voice.say(answer);
    }

    // ── memory: what you asked Halo to keep (Settings → Halo shows and deletes it) ──
    readonly property var memory: Persist.data.haloMemory ?? []
    function remember(text) {
        text = text.trim().replace(/[.]+$/, "");
        if (!text) return;
        Persist.data.haloMemory = memory.filter(x => x.text.toLowerCase() !== text.toLowerCase()).concat([{ text, at: Date.now() }]).slice(-60);
    }
    function forgetItem(item) { Persist.data.haloMemory = memory.filter(x => x.text !== item.text); }
    // for the model: only if you allow it (Settings → Halo → Memory)
    readonly property string memoryText: (Persist.data.haloUseMemory ?? false) && memory.length
        ? "Things the user asked you to remember:\n" + memory.map(x => "- " + x.text).join("\n") : ""

    // ── reminders (kept across restarts) ──
    readonly property var reminders: Persist.data.haloReminders ?? []
    function addReminder(at, text) { Persist.data.haloReminders = reminders.concat([{ at, text }]).sort((a, b) => a.at - b.at); }
    function removeReminder(i) { Persist.data.haloReminders = reminders.filter((_, j) => j !== i); }
    Timer {
        interval: 15000; repeat: true; triggeredOnStart: true
        running: Persist.automates && root.reminders.length > 0
        onTriggered: {
            const now = Date.now(), due = root.reminders.filter(r => r.at <= now);
            if (!due.length) return;
            Persist.data.haloReminders = root.reminders.filter(r => r.at > now);
            for (const r of due) {
                Sounds.play("alarm");
                root.say({ key: "remind:" + r.at, icon: "alarm", title: "Reminder", text: r.text, level: "urgent", duration: 20000,
                           speak: (root.you ? root.you + ", " : "") + "a reminder: " + r.text,
                           actions: [{ label: "In 10 minutes", icon: "snooze", run: () => root.addReminder(Date.now() + 600000, r.text) }, { label: "Done", icon: "done", run: () => {} }] });
            }
        }
    }

    IpcHandler {
        target: "halo"
        function say(title: string, text: string): void { root.say({ key: "ipc", icon: "auto_awesome", title, text, level: "asked" }); }
        function handle(text: string): bool { return root.handle(text, "island"); }
        // what Halo would do with it, without doing it
        function check(text: string): string { const p = root.steps(text) ? null : HaloPlan.plan(text); if (p) return p.none ?? p.found?.title ?? "plan: " + p.steps.map(s => s.title).join(" + "); const many = root.steps(text); if (many) return many.map(s => s.doneTitle ?? s.title).join(" + "); const it = root.intent(text); return it ? (it.ask ? "asks: " : "") + (it.doneTitle ?? it.title) : "(not mine — the model)"; }
        function state(): string { return JSON.stringify({ quiet: root.quietWhy, islandHovered: Island.hovered, variant: Island.variant }); }
    }
}

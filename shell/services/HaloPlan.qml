pragma Singleton
// Halo, several steps at once: "find a free hour tomorrow evening, add gym and remind me
// 15 minutes before". It works all of them out first and shows them as one list. Nothing
// happens until you say so, once, and Undo takes back what it put in your planner.
// If any part isn't clear, there is no plan and the request goes on as before.
import QtQuick
import Quickshell
import qs.theme
import "plan.js" as Plan

Singleton {
    id: root
    readonly property var asks: /^(?:(?:hey|ok|okay|please|halo|can you|could you|will you)[ ,]+)+/i

    // What takes your time that day: events, linked calendars and classes
    function busy(day) {
        const d = new Date(day), at = m => new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, m).getTime();
        const classes = Amazecc.cfg.enabled && Amazecc.ready ? Amazecc.classesOn(d).map(c => ({ when: at(c.start), end: at(c.end) })) : [];
        return Planner.onDay(d).filter(e => !e.allDay).concat(classes);
    }
    // The first stretch that fits, on a quarter of an hour
    function slot(want) {
        const quarter = 900000, now = Date.now() + 5 * 60000;
        for (let i = 0; i < (want.any ? 7 : 1); i++) {
            const d = new Date(want.day), at = h => new Date(d.getFullYear(), d.getMonth(), d.getDate() + i, h).getTime();
            for (const [a, b] of Plan.free(busy(at(0)), Math.max(at(want.from), now), at(want.to), want.need)) {
                const start = Math.ceil(a / quarter) * quarter;
                if (start + want.need <= b) return { when: start, end: start + want.need };
            }
        }
        return null;
    }
    // Every stretch that day (or on the next days, the first day that has one)
    function gaps(want) {
        const t = ms => Qt.formatTime(new Date(ms), Theme.timeFormatFull);
        for (let i = 0; i < (want.any ? 7 : 1); i++) {
            const d = new Date(want.day), at = h => new Date(d.getFullYear(), d.getMonth(), d.getDate() + i, h).getTime();
            const l = Plan.free(busy(at(0)), Math.max(at(want.from), Date.now()), at(want.to), want.need);
            if (l.length) return { title: "Free " + Planner.whenLabel(at(12), true).replace(/ · .*/, "").replace(/^T/, "t"), text: l.map(g => t(g[0]) + "–" + t(g[1])).join("\n") };
        }
        return null;
    }
    function add(title, s) {
        return { title: title + " · " + Planner.about({ when: s.when, end: s.end, allDay: false }), glyph: "event", when: s.when, name: title,
                 run: () => Planner.bringIn([{ title, when: s.when, end: s.end, allDay: false }]) };
    }
    // Titles say what was done; here it's still to come
    function ahead(t) { return t.replace(/^Added to your to-dos: /, "Add to your to-dos: ").replace(/^Noted: /, "Note: ").replace(/^I'll remind you /, "Remind you ").replace(/^Opening /, "Open "); }
    function capital(t) { return t.charAt(0).toUpperCase() + t.slice(1); }

    // → { steps: [{ title, run }] } or { none: "why it can't" } or null (not something for this)
    function plan(raw) {
        const q = raw.trim().replace(asks, "");
        if (q.length > 260 || /\n|\?\s*$/.test(q)) return null;
        const parts = Plan.cut(q);
        if (!parts.length || parts.length > 6) return null;
        const only = parts.length === 1 && /^(?:find|get|look for|when)\b/i.test(q) && !/ for (?!\d|an? |half)/i.test(q) ? Plan.asksFree(q, new Date()) : null;
        if (only) return { found: gaps(only) };
        const steps = [];
        let free = null, event = null, m;
        for (const p of parts) {
            const want = Plan.asksFree(p, new Date());
            if (want) {
                // "find a free hour tomorrow for gym", "schedule gym tomorrow when I'm free", or the next part says what for
                const what = (/^(?:find|get|look for|pick)\b.*\bfor (?!\d|an? hour|half)(?:my |the |a |some )?(.+?)(?: (?:today|tomorrow|on \w+|this \w+|in the \w+))?$/i.exec(p)
                           ?? /^(?:add|put|schedule|book|plan|block) (?:in )?(?:an? |some |my )?(.+?)(?= (?:for \d|for an? |for half|today|tomorrow|tonight|on (?:sun|mon|tue|wed|thu|fri|sat)|this |when i|in (?:a|the|my) |after |before |between |at a free))/i.exec(p))?.[1];
                if (!what && !/^(?:find|get|look for|pick)\b/i.test(p)) return null;
                free = slot(want);
                if (!free) return { none: "No free " + (want.need >= 3600000 ? Math.round(want.need / 360000) / 10 + (want.need === 3600000 ? " hour" : " hours") : want.need / 60000 + " minutes") + (want.any ? " this week" : " then") };
                if (what) { event = add(capital(what), free); steps.push(event); free = null; }
                continue;
            }
            if (free && (m = /^(?:add|put|schedule|book|plan|block)(?: in)? (?:an? |some |my )?(.+?)(?: (?:in(?: it| there)?|there|then|to (?:my |the )?(?:calendar|agenda)))?$/i.exec(p))) {
                event = add(capital(m[1]), free); steps.push(event); free = null;
                continue;
            }
            // "remind me 15 minutes before"
            if (event?.when && (m = /^remind me (?:(\d+) ?(min(?:ute)?s?|h(?:ou)?rs?)|(an hour)|(half an hour)) (?:before|earlier)(?: it| that)?$/i.exec(p))) {
                const at = event.when - (m[3] ? 60 : m[4] ? 30 : Number(m[1]) * (/^h/i.test(m[2]) ? 60 : 1)) * 60000, name = event.name;
                if (at < Date.now()) return { none: "That reminder would already be past" };
                steps.push({ title: "Remind you " + Halo.whenText(at), glyph: "alarm", run: () => Halo.addReminder(at, name) });
                continue;
            }
            const it = Halo.intent(p);
            if (!it || it.own || (!it.run && !it.already)) return null;
            if (it.already) continue;
            // an event keeps its time, for "remind me an hour before"
            const e = it.glyph === "event" ? Planner.parse(p.replace(/^(?:add|create|schedule|new) (?:an? )?(?:new )?(?:event|meeting|appointment):? /i, "")) : null;
            const s = { title: ahead(it.title), glyph: it.glyph, run: it.run, when: e?.timed ? e.when : 0, name: e?.title ?? "" };
            if (e) event = s;
            steps.push(s);
        }
        if (free) return null;                              // found time, but for what?
        return steps.length > 1 || steps.length === 1 && event && Plan.asksFree(q, new Date()) ? { steps } : null;
    }

    function show(p) {
        if (p.found) { Halo.say({ key: "plan", icon: "event_available", title: p.found.title, text: p.found.text, level: "asked", duration: 12000 }); return; }
        if (p.found === null) p = { none: "Nothing free then" };
        if (p.none) { Halo.say({ key: "plan", icon: "event_busy", title: p.none, text: "Try another day or a shorter time.", level: "asked" }); return; }
        Halo.say(card(p.steps));
    }
    function card(steps) {
        const one = steps.length === 1;
        return { key: "plan", icon: one ? steps[0].glyph : "checklist", title: one ? steps[0].title + "?" : "Do these " + steps.length + " things?", level: "asked", duration: 25000,
                 text: one ? "" : steps.map((s, i) => (i + 1) + ". " + s.title).join("\n"),
                 speak: (one ? "" : "I'd do this: ") + steps.map(s => s.title).join(", ") + ". Shall I?",
                 actions: [{ label: one ? "Yes" : "Do it", icon: "check", run: () => root.carryOut(steps) }, { label: "Cancel", icon: "close", run: () => {} }] };
    }
    function carryOut(steps) {
        const kept = Planner.keep(), reminders = Halo.reminders;
        Halo.before = Halo.now();
        for (const s of steps) s.run();
        const planned = !Planner.same(kept) || JSON.stringify(Halo.reminders) !== JSON.stringify(reminders);
        Halo.say({ key: "act", icon: "done_all", title: steps.length === 1 ? steps[0].title : "All " + steps.length + " done", level: "asked", tone: "happy", duration: planned ? 9000 : 4000, speak: "Done.",
                   actions: planned ? [{ label: "Undo", icon: "undo", run: () => {
                       Planner.backTo(kept); Persist.data.haloReminders = reminders;
                       Halo.undo();
                   } }] : [] });
    }
}

.pragma library
// The planner's own rules: what you type, and when a repeating event comes next.
//   [every day|weekday|week|month|year|monday] [day] [time | from-to] title [@ place] [for 2h]
// The day and time can come after the title too ("Dentist fri 4pm").

const DAYS = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
const DAY = 86400000;
function midnight(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }

// base: the day it means when you name none (the one picked in the month)
function parse(input, now, base) {
    let s = " " + input.trim().replace(/\s+/g, " ") + " ";
    if (!s.trim()) return null;
    now = now || new Date();
    const today = midnight(now);
    let day = null, m, repeat = "", place = "", end = 0, h = -1, min = 0, to = -1;
    const take = re => { const f = s.match(re); if (f) s = (s.slice(0, f.index) + " " + s.slice(f.index + f[0].length)).replace(/ +/g, " "); return f; };
    const weekday = w => { const n = new Date(today); n.setDate(n.getDate() + ((DAYS.indexOf(w.slice(0, 3).toLowerCase()) - n.getDay() + 7) % 7 || 7)); return n; };

    if ((m = take(/ @ ?([^@]+?)(?= (?:every|for \d) | $)/i))) place = m[1].trim();
    if ((m = take(/ every (day|weekday|week|month|year)(?= )/i)) || (m = take(/ (daily|weekly|monthly|yearly)(?= )/i)))
        repeat = ({ daily: "day", weekly: "week", monthly: "month", yearly: "year" })[m[1].toLowerCase()] || m[1].toLowerCase();
    else if ((m = take(/ every (sun|mon|tue|wed|thu|fri|sat)[a-z]*(?= )/i))) { repeat = "week"; day = weekday(m[1]); }
    if ((m = take(/ for (\d+(?:\.\d+)?) ?(h|hours?|hrs?|m|mins?|minutes?)(?= )/i))) end = Number(m[1]) * (/^h/i.test(m[2]) ? 3600000 : 60000);

    // the day: at the start or the end, so "Mon Dieu, a film" at the front still can't be told apart, but a title's middle is safe
    const edge = (re, use) => {
        if (day) return;
        let f = s.match(new RegExp("^ ?(?:on )?" + re + "(?= )", "i")), cut = f && s.slice(f[0].length);
        if (!f && (f = s.match(new RegExp(" (?:on )?" + re + "((?: (?:at )?\\d[^ ]*(?: ?[ap]m)?)?) $", "i")))) cut = s.slice(0, f.index) + (f[f.length - 1] || "") + " ";
        if (f) { const d = use(f); if (d) { day = d; s = cut.startsWith(" ") ? cut : " " + cut; } }
    };
    edge("(?:today|tonight)", () => new Date(today));
    edge("(?:tomorrow|tmr|tmrw)", () => new Date(today.getTime() + DAY + 7200000));
    edge("(sun|mon|tue|tues|wed|thu|thur|thurs|fri|sat|sunday|monday|tuesday|wednesday|thursday|friday|saturday)", f => weekday(f[1]));
    edge("(\\d{4})-(\\d{1,2})-(\\d{1,2})", f => new Date(+f[1], +f[2] - 1, +f[3]));
    edge("(\\d{1,2})/(\\d{1,2})", f => { if (+f[2] > 12 || +f[1] > 31) return null; const d = new Date(today.getFullYear(), +f[2] - 1, +f[1]); if (d < today) d.setFullYear(d.getFullYear() + 1); return d; });
    if (day) day = midnight(day);

    const hour = (x, ap) => ap === "pm" && x < 12 ? x + 12 : ap === "am" && x === 12 ? 0 : x;
    const T = "(\\d{1,2})(?:[:.](\\d{2}))?", ends = "(?= )";
    const time = re => { let f = s.match(new RegExp("^ ?(?:at |from )?" + re + ends, "i")); if (f) { s = " " + s.slice(f[0].length).trim() + " "; return f; }
                         f = s.match(new RegExp(" (?:at |from )?" + re + " $", "i")); if (f) s = s.slice(0, f.index) + " "; return f; };
    if ((m = time(T + " ?(am|pm)? ?(?:-|–|to) ?" + T + " ?(am|pm)")) || (m = time("(\\d{1,2})[:.](\\d{2})() ?(?:-|–|to) ?(\\d{1,2})[:.](\\d{2})()"))) {
        const ap2 = (m[6] || "").toLowerCase(), ap1 = (m[3] || ap2).toLowerCase();
        h = hour(+m[1], ap1); min = +(m[2] || 0); to = hour(+m[4], ap2) * 60 + +(m[5] || 0);
        if (!m[3] && ap2 === "pm" && h * 60 + min > to) h -= 12;            // 11-1pm
    } else if ((m = time(T + " ?(am|pm)")) || (m = time("(\\d{1,2})[:.](\\d{2})()"))) { h = hour(+m[1], (m[3] || "").toLowerCase()); min = +(m[2] || 0); }

    const title = s.trim(), timed = h >= 0;
    if (!title || h > 23 || min > 59 || to >= 1440 || (day && isNaN(day))) return null;
    const given = !!day;
    if (!day) day = base ? midnight(base) : new Date(today);
    if (timed) day.setHours(h, min, 0, 0);
    // "9:30 Standup" typed at 10:00 means tomorrow
    if (timed && !given && !base && day < now) day.setDate(day.getDate() + 1);
    const when = day.getTime();
    if (timed && to >= 0) { const e = new Date(day); e.setHours(Math.floor(to / 60), to % 60); if (e <= day) e.setDate(e.getDate() + 1); end = e.getTime(); }
    else end = timed && end ? when + end : 0;
    return { title, when, end, place, repeat, timed, dayGiven: given, allDay: !timed };
}
// Back to what you'd type, to change it
function text(e, two) {
    const d = new Date(e.when), p = n => String(n).padStart(2, "0"), t = x => p(x.getHours()) + ":" + p(x.getMinutes());
    return [d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate()), e.allDay ? "" : t(d) + (e.end ? "-" + t(new Date(e.end)) : ""), e.title,
            e.place ? "@ " + e.place : "", e.repeat ? "every " + e.repeat : ""].filter(x => x).join(" ");
}

// The n-th time of a repeating event; null when that month or year has no such day
function nth(e, n) {
    const d = new Date(e.when), day = d.getDate();
    if (e.repeat === "day" || e.repeat === "weekday") d.setDate(day + n);
    else if (e.repeat === "week") d.setDate(day + 7 * n);
    else if (e.repeat === "month") d.setMonth(d.getMonth() + n);
    else if (e.repeat === "year") d.setFullYear(d.getFullYear() + n);
    if ((e.repeat === "month" || e.repeat === "year") && d.getDate() !== day) return null;
    if (e.repeat === "weekday" && (d.getDay() === 0 || d.getDay() === 6)) return null;
    return d.getTime();
}
// Its first time at or after `from`
function next(e, from) {
    if (!e.repeat || e.when >= from) return e.when;
    const about = { day: DAY, weekday: DAY, week: 7 * DAY, month: 31 * DAY, year: 366 * DAY }[e.repeat];
    for (let n = Math.max(0, Math.floor((from - e.when) / about) - 1), k = 0; k < 500; n++, k++) { const t = nth(e, n); if (t !== null && t >= from) return t; }
    return e.when;
}
// What's on a day, in order; a repeat comes back with that day's time
function on(events, date) {
    const a = midnight(date).getTime(), nx = new Date(a); nx.setDate(nx.getDate() + 1);
    const b = nx.getTime(), out = [];
    for (const e of events) {
        if (e.repeat) { const t = next(e, a); if (t >= a && t < b) out.push(Object.assign({}, e, { when: t, end: e.end ? e.end + t - e.when : 0 })); }
        else if (e.when < b && (e.when >= a || (e.allDay ? (e.until || e.when) >= a : (e.end || 0) > a))) out.push(e);
    }
    return out.sort((x, y) => (y.allDay ? 1 : 0) - (x.allDay ? 1 : 0) || x.when - y.when);
}

// The free stretches between from and to (ms) that are at least `need` long. busy: [{ when, end }]
function free(busy, from, to, need) {
    const out = [];
    let at = from;
    for (const b of busy.slice().sort((a, b) => a.when - b.when)) {
        const end = b.end > b.when ? b.end : b.when + 3600000;     // no end given: an hour
        if (end <= at) continue;
        if (b.when >= to) break;
        if (b.when - at >= need) out.push([at, b.when]);
        at = Math.max(at, end);
    }
    if (to - at >= need) out.push([at, to]);
    return out;
}
// "a free hour tomorrow evening" → { need (ms), day (0 = today, or a weekday's date), from, to (hours), said, any }; null if it isn't asking for time
function asksFree(text, now) {
    const l = " " + text.toLowerCase().replace(/[.,!?]/g, " ").replace(/\s+/g, " ").trim() + " ";
    if (!/ free | when i(?:'m| am) free | gap /.test(l)) return null;
    let m, need = 3600000;
    if ((m = / (\d+(?:\.\d+)?) (?:free )?(?:h|hours?|hrs?) /.exec(l))) need = Number(m[1]) * 3600000;
    else if ((m = / (\d+) ?(?:free )?(?:m|mins?|minutes?) /.exec(l)) || (m = / (\d+)-?min(?:ute)? /.exec(l))) need = Number(m[1]) * 60000;
    else if (/ half (?:an? )?(?:free )?hour | free half hour /.test(l)) need = 1800000;
    else if (/ (?:couple of|two) (?:free )?hours /.test(l)) need = 7200000;
    if (need < 300000 || need > 12 * 3600000) return null;
    const today = midnight(now);
    let day = null, any = false;
    if (/ tomorrow | tmrw /.test(l)) day = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1);
    else if (/ today | tonight | this (?:morning|afternoon|evening) /.test(l)) day = today;
    else if ((m = / (?:on |this |next )?(sun|mon|tue|wed|thu|fri|sat)[a-z]* /.exec(l))) day = new Date(today.getFullYear(), today.getMonth(), today.getDate() + ((DAYS.indexOf(m[1]) - today.getDay() + 7) % 7 || 7));
    else { day = today; any = true; }
    let from = 8, to = 21;
    if (/ morning /.test(l)) { from = 7; to = 12; }
    else if (/ afternoon /.test(l)) { from = 12; to = 17; }
    else if (/ evening | tonight /.test(l)) { from = 17; to = 22; }
    const hour = (h, ap) => ap === "pm" && h < 12 ? h + 12 : ap === "am" && h === 12 ? 0 : !ap && h < 8 ? h + 12 : h;
    if ((m = / between (\d{1,2}) ?(am|pm)? and (\d{1,2}) ?(am|pm)? /.exec(l))) { to = hour(+m[3], m[4]); from = hour(+m[1], m[2] || (+m[1] < +m[3] ? m[4] : "")); }
    else {
        if ((m = / after (\d{1,2}) ?(am|pm)? /.exec(l))) from = hour(+m[1], m[2]);
        if ((m = / before (\d{1,2}) ?(am|pm)? /.exec(l))) to = hour(+m[1], m[2]);
        if (from >= to) to = Math.min(24, from + 5);
    }
    return { need, day: day.getTime(), from, to, any };
}
// A request cut where a new thing to do starts: "add dinner with Sam and Rin fri 7pm and remind me an hour before"
const STEP = "(?:add|put|schedule|book|plan|block|create|remind|note|make a note|find|turn|switch|set|open|launch|start|stop|play|pause|resume|mute|unmute|dim|lock|enable|disable|close|volume|brightness|dark|light|timer|stay|to-?do)";
function cut(text) {
    return text.trim().replace(/[.!]+$/, "").split(new RegExp("\\s*(?:[,;]\\s*(?:and\\s+)?(?:then\\s+)?|\\s+and\\s+(?:then\\s+|also\\s+)?|\\s+then\\s+)(?=" + STEP + "\\b)", "i")).map(p => p.trim()).filter(p => p);
}

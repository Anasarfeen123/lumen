// What Halo says out loud, from what it wrote: Markdown, code and shorthand
// don't read well aloud. And an answer that's still being written, cut into
// sentences that can be spoken already.
.pragma library

// Written shorthand, said the way a person would say it
function spoken(t) {
    const unit = (n, one, many) => n + " " + (Number(n) === 1 ? one : many);
    return t.replace(/(\d+)\s*h\s*(\d+)\s*m(in)?\b/g, (_, h, m) => unit(h, "hour", "hours") + " " + unit(m, "minute", "minutes"))
            .replace(/(\d+(?:\.\d+)?)\s*h\b/g, (_, h) => unit(h, "hour", "hours"))
            .replace(/(\d+)\s*min\b/g, (_, m) => unit(m, "minute", "minutes"))
            .replace(/(\d+)\s*s\b/g, (_, x) => unit(x, "second", "seconds"))
            .replace(/\b(\d{1,2}):00\s*([AP])\.?M\b\.?/gi, (_, h, x) => h + " " + x.toUpperCase() + " M")
            .replace(/\b(\d{1,2}):0(\d)\b/g, "$1 oh $2").replace(/\b(\d{1,2}):(\d\d)\b/g, "$1 $2")
            .replace(/(\d)\s*([AP])\.?M\b/gi, (_, d, x) => d + " " + x.toUpperCase() + " M")
            .replace(/(\d+(?:\.\d+)?)\s*GB\b/g, "$1 gigabytes").replace(/(\d+(?:\.\d+)?)\s*MB\b/g, "$1 megabytes")
            .replace(/(\d+)\s*°\s*C\b/g, "$1 degrees").replace(/(\d+)\s*°/g, "$1 degrees")
            .replace(/(\d+)\s*%/g, "$1 percent").replace(/₹\s*([\d,.]*\d)/g, "$1 rupees")
            .replace(/\s+[·•|]\s+/g, ", ").replace(/\s*→\s*/g, ", ").replace(/\s+[—–]\s+/g, ", ").replace(/(\d)–(\d)/g, "$1 to $2").replace(/…/g, ".")
            .replace(/\be\.g\./gi, "for example").replace(/\bi\.e\./gi, "that is")
            .replace(/\bvs\.?\s/gi, "versus ").replace(/&/g, " and ")
            .replace(/[\u{1F000}-\u{1FAFF}\u2600-\u27BF\uFE0F]/gu, "").replace(/\s+/g, " ").trim();
}

// Markdown → plain words (shown: to read on screen, so code is just left out)
function plain(t, shown) {
    return (t ?? "").replace(/```[\s\S]*?(```|$)/g, shown ? "\n" : "\nThe code is on screen.\n").replace(/`([^`]*)`/g, "$1")
        .replace(/!\[[^\]]*\]\([^)]*\)/g, "").replace(/\s*\[[⁰¹²³⁴⁵⁶⁷⁸⁹]\]\([^)]*\)|\s*\[\d(?:\s*,\s*\d)*\](?!\()/g, "").replace(/\[([^\]]+)\]\([^)]*\)/g, "$1").replace(/https?:\/\/\S+/g, "a link")
        .replace(/^\s*(#+|[-•*]|\d+[.)])\s+/gm, "")
        .replace(/[*_~>|#]/g, "").replace(/:\s*\n/g, ": ")
        .replace(/([^\s.!?:;,])[ \t]*\n+/g, "$1. ")          // a line without a full stop still ends there
        .replace(/\s+/g, " ").trim();
}

// Where a sentence ends: after . ! ? before a space, not in "e.g. ", "Dr. " or "1. "
function ends(t) {
    const at = [];
    for (let i = 0; i < t.length; i++) {
        if (t[i] === "\n") { at.push(i + 1); continue; }
        if (!/[.!?…]/.test(t[i])) continue;
        let j = i + 1;
        while (j < t.length && /["”’')\]*_]/.test(t[j])) j++;
        if (j >= t.length || !/\s/.test(t[j])) continue;
        if (t[i] === "." && /(^|[\s(])(e\.g|i\.e|vs|etc|mr|mrs|ms|dr|prof|st|no|approx|\d{1,2})$/i.test(t.slice(Math.max(0, i - 8), i))) continue;
        at.push(j + 1);
    }
    return at;
}

// The first sentences, up to `limit` characters (always at least one)
function sentences(t, limit) {
    const list = [];
    let from = 0, n = 0;
    for (const e of ends(t).concat([t.length])) {
        const s = t.slice(from, e).trim();
        from = e;
        if (!s) continue;
        if (list.length && n + s.length > limit) return { list, more: true };
        list.push(s); n += s.length;
    }
    return { list, more: false };
}

// An answer being written: how far it can be spoken already. Never into an
// open code block (its end isn't there yet).
function ready(full, from) {
    const t = full.slice(from), open = (t.match(/```/g) ?? []).length % 2 ? t.lastIndexOf("```") : t.length;
    let to = 0;
    for (const e of ends(t)) if (e <= open && (t.slice(0, e).match(/```/g) ?? []).length % 2 === 0) to = e;
    return from + to;
}

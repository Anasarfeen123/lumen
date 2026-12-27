// Text from notifications, as people would read it (Notifications, WhatsApp).
.pragma library

const NAMED = { lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " ", hellip: "…", mdash: "—", ndash: "–", rsquo: "’", lsquo: "‘", rdquo: "”", ldquo: "“" };

function code(n, all) {
    if (!(n > 0 && n < 0x110000) || (n >= 0xD800 && n < 0xE000)) return all;
    return String.fromCodePoint(n);
}

// &#39; &#x27; &apos; … → the character. `keep`: leave < > & written out, for text that stays markup
function entities(s, keep) {
    const special = c => keep && /[<>&]/.test(c);
    return s.replace(/&(?:#(\d{1,7})|#x([0-9a-f]{1,6})|([a-z]{2,6}));/gi, (all, dec, hex, name) => {
        if (name === "amp") return all;
        const c = name ? NAMED[name] ?? all : code(parseInt(dec ?? hex, dec ? 10 : 16), all);
        return special(c) ? all : c;
    }).replace(/&amp;/g, keep ? "&amp;" : "&");         // last: "&amp;lt;" is the text "&lt;"
}

// Marks nobody sees, which some fonts draw as boxes: direction marks, control and
// private-use characters. The joiners stay: emoji families and Indian scripts need them
function visible(s) {
    return s.replace(/[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u00ad\u200b\u200e\u200f\u202a-\u202e\u2060-\u206f\ufeff\ufff9-\ufffd\ue000-\uf8ff]/g, "");
}

// Some apps send a line break as the two characters \ and n (not in C:\new)
function breaks(s) {
    return (/\b[a-z]:\\/i.test(s) ? s : s.replace(/(?:\\r)?\\n/g, "\n")).replace(/\r\n?|\u2028|\u2029/g, "\n");
}
// One flowing line, for the two a banner has: "first, second"
function flow(s) { return s.replace(/\s*\n\s*/g, " ").trim(); }

// "https://www.example.com/p/AbC123?igsh=…" → "example.com/…"
function shortLinks(s) {
    return s.replace(/\bhttps?:\/\/(?:www\.)?([^\s\/?#]+)([^\s]*)/gi, (all, host, rest) => all.length > 36 ? host + "/…" : host + rest.replace(/\/$/, ""));
}

// Only real tags: "I <3 this" and "5 < 6 > 2" are text
function untagged(s) {
    return s.replace(/<br\s*\/?>/gi, " ").replace(/<\/?(?:b|i|u|a|p|img|span|font|em|strong|div|tt|code|small|big|sub|sup|ul|ol|li|h[1-6])(?:\s[^>]*)?\/?>/gi, "");
}

function text(s) { return visible(breaks(entities(untagged(String(s ?? ""))))); }
function banner(s) { return flow(shortLinks(text(s))); }
function rich(s) { return visible(breaks(entities(String(s ?? ""), true))).trim().replace(/\n+/g, "<br>"); }

// WhatsApp's own writing: *bold* _italic_ ~struck~ ```code```, and mentions, which
// arrive as a bare number
function chat(s) {
    let t = text(s).replace(/```([\s\S]+?)```/g, "$1").replace(/`([^`\n]+)`/g, "$1");
    // links stay whole while the marks go: they may have _ in them
    const links = [];
    t = t.replace(/https?:\/\/\S+/gi, l => { links.push(l); return "\u0001" + (links.length - 1) + "\u0001"; });
    for (let i = 0; i < 2; i++)                             // *_both_*
        for (const m of ["\\*", "_", "~"])
            t = t.replace(new RegExp("(^|[\\s(\\[\"'*_~.,!?:;-])" + m + "(?=\\S)([^\\n]*?\\S)" + m + "(?=$|[\\s)\\]\"'*_~.,!?:;-])", "gm"), "$1$2");
    t = t.replace(/@\+?\d{7,20}(?:@(?:lid|s\.whatsapp\.net|c\.us))?/g, "@someone")
         .replace(/\u0001(\d+)\u0001/g, (_, i) => links[i]);
    return shortLinks(t).replace(/[ \t]{2,}/g, " ").replace(/\n{2,}/g, "\n").trim();
}

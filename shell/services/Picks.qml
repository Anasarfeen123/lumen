pragma Singleton

// What you choose in the launcher, so it comes first next time. Two things are
// kept per result: how often and how lately you ran it, and what you had typed
// when you did ("se" → Settings). Only names of results, on this machine:
// ~/.local/state/lumen/launcher-picks.json. Apps also keep their launch
// history in Apps.qml (it feeds the row of recent apps).
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property var data: ({})      // key → { n, last, q: { typed: n } }
    readonly property string path: Persist.dir + (Persist.testing ? "/launcher-picks-test.json" : "/launcher-picks.json")
    FileView {
        id: store
        path: root.path; printErrors: false
        onLoaded: { try { root.data = JSON.parse(text()) ?? {}; } catch (e) { root.data = {}; } }
    }

    function keyOf(r) { return r.kind === "app" ? "app:" + (r.entry?.id ?? r.title) : r.kind + ":" + r.title; }
    // only things that are the same thing next time (not a window, a sum or a file)
    function remembers(r) { return r.kind === "app" || r.kind === "action"; }

    // How much a result deserves to move up for what's typed now. Typing the same
    // letters you chose it with counts most; use fades with a one-week half-life.
    function boost(r, typed) {
        const p = data[keyOf(r)];
        if (!p) return 0;
        const t = typed.toLowerCase().trim(), fade = Math.pow(0.5, (Date.now() - p.last) / 86400000 / 7);
        let same = 0;
        for (const k in p.q ?? {}) if (k === t || k.startsWith(t) || t.startsWith(k)) same += p.q[k] * (k === t ? 1 : 0.5);
        return fade * (Math.min(120, Math.log(1 + p.n) * 40) + Math.min(320, Math.log(1 + same) * 200));
    }

    function chose(r, typed) {
        if (!remembers(r)) return;
        const t = typed.toLowerCase().trim();
        if (t === "") return;
        const d = Object.assign({}, data), k = keyOf(r), p = d[k] ?? { n: 0, last: 0, q: {} };
        const q = Object.assign({}, p.q);
        q[t] = (q[t] ?? 0) + 1;
        // the six things you type for it most, and the 200 results used last
        const keep = Object.keys(q).sort((a, b) => (b === t) - (a === t) || q[b] - q[a]).slice(0, 6);
        const kept = {};
        for (const x of keep) kept[x] = q[x];
        d[k] = { n: p.n + 1, last: Date.now(), q: kept };
        const all = Object.keys(d);
        if (all.length > 200) all.sort((a, b) => d[a].last - d[b].last).slice(0, all.length - 200).forEach(x => delete d[x]);
        data = d;
        store.setText(JSON.stringify(d));
    }
}

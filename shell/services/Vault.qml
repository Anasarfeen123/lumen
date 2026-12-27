pragma Singleton
// Passwords and sign-in codes (Ctrl+Super+K). scripts/vault.py holds the open
// file; the shell only ever has names, and a password while you're looking at it.
// It locks after a while (Persist vaultLock), with the screen, and on sleep.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

Singleton {
    id: root
    property bool open: false
    property string state: ""               // "" (not asked yet) | missing | none | locked | open
    property string file: ""
    property var entries: []
    property var codes: ({})                // id → { code, until, period }
    property var where: null                // { site, sure }: what the browser you came from shows
    property var shown: null                // { id, password, notes }: one, while you look at it
    property string error: ""
    property bool busy: false
    property bool faceMissed: false
    property string made: ""
    property var scanned: null
    property int imported: -1
    signal saved(string id)
    readonly property bool face: Persist.data.vaultFace ?? false

    readonly property string home: Quickshell.env("HOME")
    readonly property string place: Persist.data.vaultFile || (sharedDir.there ? home + "/Shared/Passwords.kdbx" : home + "/Documents/Passwords.kdbx")
    Process { id: sharedDir; property bool there: false; property bool known: false; running: true; command: ["test", "-d", root.home + "/Shared"]; onExited: code => { there = code === 0; known = true; } }

    function show() { error = ""; if (!sharedDir.running) ask({ do: "state", file: place }); open = true; }
    // "accounts.google.com" and "mail.google.com" are one place; two people's pages on github.io aren't
    readonly property var sharedHosts: /(?:^|\.)(?:github\.io|gitlab\.io|vercel\.app|netlify\.app|pages\.dev|workers\.dev|web\.app|firebaseapp\.com|blogspot\.com|herokuapp\.com|onrender\.com|duckdns\.org)$/
    function hostOf(url) { return ((url ?? "").trim().match(/^(?:\w+:\/\/)?(?:[^\/@]*@)?([^\/:?#]+)/)?.[1] ?? "").toLowerCase().replace(/^www\./, ""); }
    function placeOf(host) {
        const p = host.split(".");
        if (p.length < 3 || /^[\d.]+$/.test(host)) return host;
        const deep = sharedHosts.test(host) || /^(?:com?|ac|gov|net|org|edu|nic|res|ernet)$/.test(p[p.length - 2]) && p[p.length - 1].length === 2;
        return p.slice(deep ? -3 : -2).join(".");
    }
    function hide() { open = false; shown = null; made = ""; scanned = null; }
    function toggle() { open ? hide() : show(); }
    function ask(what) { if (!proc.running) proc.running = true; proc.write(JSON.stringify(what) + "\n");
        if (what.do !== "codes") { busy = true; error = ""; touch(); }       // the clock isn't you using it
    }
    function touch() { rest.restart(); }
    function lock() { shown = null; entries = []; codes = ({}); if (proc.running) ask({ do: "lock" }); }
    function copy(id, what) { ask({ do: "copy", id: id, what: what }); }
    function type(id, what) { hide(); ask({ do: "type", id: id, what: what }); }

    Process {
        id: proc
        stdinEnabled: true
        command: [Theme.lumenRoot + "/scripts/vault.py", "serve"]
        stdout: SplitParser { onRead: line => root.got(line) }
        onExited: { root.state = ""; root.entries = []; root.codes = ({}); root.shown = null; root.busy = false; }
    }
    function got(line) {
        let r;
        try { r = JSON.parse(line); } catch (e) { return; }
        if (r.re !== "codes") busy = false;
        if (r.state) { state = r.state; file = r.file ?? file; entries = r.entries ?? []; if (r.state !== "open") codes = ({}); }
        if (r.error) error = r.error;
        faceMissed = r.faceMissed ?? false;
        if (r.codes) { const c = {}, now = Date.now(); for (const x of r.codes) c[x.id] = { code: x.code, until: now + x.left * 1000, period: x.period }; codes = c; }
        if (r.shown && open) shown = r.shown;
        if (r.where) where = r.where.site ? r.where : null;
        if (r.made) made = r.made;
        if (r.scanned) { scanned = r.scanned; open = true; }
        if (r.imported !== undefined) { imported = r.imported; open = true; Island.system("key", r.imported ? r.imported + " added to Passwords" : "Nothing new to add", ""); }
        if (r.re === "scan" && r.error) { open = true; error = r.error; }
        if (r.remembered !== undefined) Persist.data.vaultFace = r.remembered;
        if (r.saved) saved(r.saved);
        if (r.copied) Island.system("content_paste", ({ password: "Password", user: "Name", code: "Code" })[r.copied] + " copied", r.copied === "user" ? "" : "Gone from the clipboard in 30 seconds");
        if (r.typed && r.error) Island.system("error", r.error, "");
        if (state === "open" && ["state", "unlock", "face", "create", "save", "import", "scan", "remove"].includes(r.re)) ask({ do: "codes" });
    }
    // The codes move on together with the clock
    Timer {
        running: root.open && root.state === "open" && Object.keys(root.codes).length > 0
        interval: 500; repeat: true
        onTriggered: { const now = Date.now(); if (!root.busy && Object.values(root.codes).some(c => c.until <= now)) root.ask({ do: "codes" }); }
    }
    Timer { id: rest; interval: Math.max(1, Persist.data.vaultLock ?? 5) * 60000; onTriggered: { if (root.state === "open") { root.lock(); root.hide(); } } }
    Connections { target: Lock; function onLockedChanged() { if (Lock.locked) { root.hide(); proc.running = false; } } }

    GlobalShortcut { appid: "lumen"; name: "vault"; description: "Passwords and codes"; onPressed: root.toggle() }
    IpcHandler { target: "vault"; function toggle(): void { root.toggle(); } function lock(): void { root.lock(); } function status(): string { return root.state; } }
}

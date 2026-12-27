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
    signal rekeyed()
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
    // ── passkeys ──
    // scripts/passkey.py is a security key to the browser. What a site asks waits here
    // until you've answered in the panel; vault.py signs, and the key passes it on.
    property var pass: null                 // { n, ask: make | get | touch, rp, …, fits }: what's being asked
    property string keys: ""                // "" off | starting | ready | setup (needs scripts/passkey-setup.sh) | failed
    property double proved: 0               // when you last showed it's you
    readonly property bool passkeys: Persist.data.vaultPasskeys ?? false
    readonly property bool signing: pass?.sent ?? false
    onPasskeysChanged: keyStart()
    Component.onCompleted: keyStart()
    function keyStart() {
        if (!Persist.automates) return;
        if (passkeys && !keyProc.running) { keys = "starting"; keyProc.running = true; }
        else if (!passkeys) { keys = ""; keyProc.running = false; }
    }
    Process {
        id: keyProc
        stdinEnabled: true
        command: [Theme.lumenRoot + "/scripts/passkey.py", "serve"]
        stdout: SplitParser { onRead: line => { try { root.asked(JSON.parse(line)); } catch (e) {} } }
        onExited: { root.pass = null; if (root.keys === "ready" || root.keys === "starting") root.keys = root.passkeys ? "failed" : ""; }
    }
    function setUpKeys() { setupProc.running = true; }
    Process {
        id: setupProc
        command: ["kitty", "--title", "Passkeys", "sh", "-c", 'echo "This lets your login use passkeys from Passwords in the browser."; sudo "$0" on; printf "Press Enter to close… "; read _', Theme.lumenRoot + "/scripts/passkey-setup.sh"]
        onExited: root.keyStart()
    }
    function fitting(q) { return entries.filter(e => e.passkey?.rp === q.rp && (!q.allow.length || q.allow.includes(e.passkey.id))); }
    function asked(q) {
        if (q.ready) { keys = "ready"; return; }
        if (q.error) { keys = q.error === "setup" ? "setup" : "failed"; return; }
        if (q.ask === "gone") { if (pass?.n === q.n) { pass = null; hide(); } return; }
        if (Lock.locked) { reply(q.n, { error: "denied" }); return; }
        pass = Object.assign({ sent: false }, q);
        if (q.ask !== "touch" && state === "open") { settle(); if (!pass) return; }
        show();
    }
    // Once the file is open: what can be answered without you, and what can't be answered at all
    function settle() {
        if (!pass || pass.sent || pass.ask !== "get" || state !== "open") return;
        const l = fitting(pass);
        if (!l.length) {
            const quiet = pass.up === false;
            reply(pass.n, { error: "none" });
            hide();
            if (!quiet) Island.system("key", "No passkey for this site", "");
        } else if (pass.up === false) { sign(l[0].id, false); if (open) open = false; }      // the browser only looks which are here
    }
    function reply(n, r) { if (keyProc.running) keyProc.write(JSON.stringify(Object.assign({ n: n }, r)) + "\n"); else replied = JSON.stringify(Object.assign({ n: n }, r)); if (pass?.n === n) pass = null; }
    property string replied: ""             // (tests)
    function approve(id) {
        if (!pass || pass.sent) return;
        if (pass.ask === "touch") { reply(pass.n, { ok: true }); hide(); return; }
        sign(id, Date.now() - proved < 120000);
    }
    function sign(id, verified) {
        const q = pass;
        pass = Object.assign({}, q, { sent: true });
        ask(Object.assign({}, q, { do: "pass_" + q.ask, id: id ?? "", verified: verified }));
    }
    function signed(r) {
        const q = pass;
        if (!q || q.n !== r.n) return;
        reply(q.n, r.pass);
        hide();
        if (q.up === false) return;
        if (r.pass.error === "excluded") Island.system("key", "You already have a passkey here", "");
        else if (r.pass.error) Island.system("error", "The passkey didn't work", "");
        else Island.system("key", q.ask === "make" ? "Passkey saved" : "Signed in", q.rp);
    }

    function hide() { if (pass) reply(pass.n, { error: "denied" }); open = false; shown = null; made = ""; scanned = null; }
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
        if (["unlock", "face", "create"].includes(r.re) && state === "open" && !r.error) proved = Date.now();
        if (r.pass) signed(r);
        else if (r.error && pass?.sent) { reply(pass.n, { error: "failed" }); hide(); Island.system("error", "The passkey didn't work", ""); }
        else settle();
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
        if (r.rekeyed) { rekeyed(); Island.system("key", "Master password changed", ""); }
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
    IpcHandler {
        target: "vaultTest"
        function asked(q: string): void { if (!Persist.automates) root.asked(JSON.parse(q)); }
        function replied(): string { return Persist.automates ? "" : root.replied; }
        function proved(ago: int): void { if (!Persist.automates) root.proved = Date.now() - ago * 1000; }
    }
    IpcHandler { target: "vault"; function toggle(): void { root.toggle(); } function lock(): void { root.lock(); } function status(): string { return root.state; } }
}

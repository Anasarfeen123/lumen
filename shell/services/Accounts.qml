pragma Singleton
// Your calendars (read-only) and inbox, set up in Settings → Calendar & mail:
//   calendars   iCal links (Google Calendar's secret address, Outlook, college…)
//               → events in the planner's agenda, briefs, "what's on tomorrow",
//               and the agent's calendar tool (scripts/halo-ics.py, every 30 min)
//   email       IMAP with an app password → the planner's Mail tab, "any new
//               emails?", "emails from Arya", a quiet card the moment something
//               arrives (with its sign-in code to copy), the count in "while you
//               were away". Marked read or archived only when you press it.
//               "email arya@… about the lab report" opens a draft filled in — you
//               press Send (scripts/halo-mail.py)
//   your email app  Settings → Default apps → Email (Persist.mailApp): Aerion
//               (io.github.hkdb.Aerion, Flathub) when installed, else Gmail in the
//               browser. "Open inbox" and drafts go there.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property string scripts: Theme.lumenRoot + "/scripts"
    readonly property bool active: Persist.automates || dev
    property bool dev: false

    // ── calendars ──
    property var calendars: []          // [{ name, host }]
    property var events: []             // [{ title, when, end, allDay, location, calendar, external, source }]
    property string calError: ""
    function refreshCalendars() { if (!calList.running) calList.running = true; }
    Process { id: calList; running: true; command: [root.scripts + "/halo-ics.py", "list"]
              stdout: StdioCollector { onStreamFinished: { try { root.calendars = JSON.parse(text); } catch (e) {} if (root.calendars.length) root.fetchEvents(); else root.events = []; } } }
    function fetchEvents() { if (!calEvents.running) calEvents.running = true; }
    Process {
        id: calEvents
        command: [root.scripts + "/halo-ics.py", "events", "62", "month"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = []; try { d = JSON.parse(text); } catch (e) { return; }
                root.calError = d.filter(x => x.error).map(x => x.error).join("; ");
                // a calendar that can't be reached now keeps what it had
                const lost = d.filter(x => x.error).map(x => x.error.split(": ")[0]);
                root.events = d.filter(x => !x.error).map(e => Object.assign({ external: true, source: "calendar", detail: [e.location, e.calendar].filter(x => x && !/^https?:/.test(x)).join(" · ") }, e))
                               .concat(root.events.filter(e => lost.includes(e.calendar)));
            }
        }
    }
    Timer { interval: 30 * 60000; repeat: true; running: root.calendars.length > 0; onTriggered: root.fetchEvents() }
    function addCalendar(name, url, then) {
        job([scripts + "/halo-ics.py", "add", name.trim() || "Calendar", url.trim()], out => { let r = {}; try { r = JSON.parse(out); } catch (e) {} refreshCalendars(); if (then) then(r); });
    }
    function removeCalendar(name) { job([scripts + "/halo-ics.py", "remove", name], () => refreshCalendars()); }

    // ── email ──
    property var mail: ({ configured: false, user: "", host: "" })
    property var unread: []
    property string mailError: ""
    property var seenUids: []
    // connected or changed in Settings, which is its own process
    FileView { path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lumen/mail.json"; preload: false; printErrors: false; watchChanges: true
               onFileChanged: { root.restarting = true; root.mailFirst = true; root.unread = []; again.restart(); } }
    Timer { id: again; interval: 800; onTriggered: { root.restarting = false; root.refreshMail(); } }
    FileView { path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lumen/calendars.json"; preload: false; printErrors: false; watchChanges: true
               onFileChanged: root.refreshCalendars() }
    function refreshMail() { if (!mailStatus.running) mailStatus.running = true; }
    Process { id: mailStatus; running: true; command: [root.scripts + "/halo-mail.py", "status"]
              stdout: StdioCollector { onStreamFinished: { try { root.mail = JSON.parse(text); } catch (e) {} if (root.mail.configured) root.checkMail(); } } }
    function checkMail() { if (server.running) tell({ do: "check" }); else if (mail.configured && !active && !mailCheck.running) mailCheck.running = true; }
    // The main shell stays connected, so mail shows up as it arrives; elsewhere (Settings) one look
    Process { id: mailCheck; command: [root.scripts + "/halo-mail.py", "unread", "25"]
              stdout: StdioCollector { onStreamFinished: { let d; try { d = JSON.parse(text); } catch (e) { return; } root.gotMail(Array.isArray(d) ? { unread: d } : d); } } }
    Process {
        id: server
        command: [root.scripts + "/halo-mail.py", "serve"]
        running: root.mail.configured && Persist.automates && !root.restarting
        stdinEnabled: true
        stdout: SplitParser { onRead: line => { let r; try { r = JSON.parse(line); } catch (e) { return; } root.gotMail(r); } }
    }
    property bool restarting: false             // connected anew after a change of account
    property bool mailFirst: true
    property var mailText: ({})                 // uid → its text, once you opened it
    property var gone: []                       // read or archived here, before the server has said so
    readonly property var inbox: unread.filter(m => !gone.includes(m.uid))
    function tell(r) { if (server.running) server.write(JSON.stringify(r) + "\n"); }
    function openMail(m) { if (mailText[m.uid] === undefined) tell({ do: "read", uid: m.uid }); }
    function markRead(m) { gone = gone.concat([m.uid]); tell({ do: "seen", uid: m.uid }); }
    function archive(m) { gone = gone.concat([m.uid]); tell({ do: "archive", uid: m.uid }); }
    function copyCode(m) { tell({ do: "code", uid: m.uid }); }
    function reply(m) { compose(m.email, /^re:/i.test(m.subject) ? m.subject : "Re: " + m.subject, ""); }
    function gotMail(r) {
        if (r.error !== undefined && r.re === undefined) { mailError = r.away ? "" : r.error; return; }
        if (r.error) { gone = []; Island.system("error", r.error, ""); return; }
        if (r.text !== undefined) { const t = Object.assign({}, mailText); t[r.uid] = r.text; mailText = t; return; }
        if (r.done === "code") { Island.system("content_paste", "Code copied", ""); return; }
        if (!Array.isArray(r.unread)) return;
        mailError = "";
        const d = r.unread, fresh = mailFirst ? [] : d.filter(m => !seenUids.includes(m.uid));
        mailFirst = false;
        unread = d;
        gone = gone.filter(u => d.some(m => m.uid === u));
        seenUids = d.map(m => m.uid).concat(seenUids.filter(u => !d.some(m => m.uid === u))).slice(0, 200);
        if (!fresh.length || !active) return;
        const one = fresh.length === 1 ? fresh[0] : null, coded = fresh.find(m => m.code);
        Halo.say({ key: "mail", icon: coded ? "password" : "mail", title: one ? one.from : fresh.length + " new emails",
                   text: one ? one.subject : fresh.slice(0, 4).map(m => m.from + ": " + m.subject).join("\n"), level: coded ? "important" : "chatter", duration: coded ? 20000 : 9000,
                   actions: (coded ? [{ label: "Copy " + coded.code, icon: "content_copy", run: () => root.copyCode(coded) }] : [])
                            .concat([{ label: "Read", icon: "mail", run: () => Planner.openTab("mail") }])
                            .concat(one && !coded ? [{ label: "Mark read", icon: "done", run: () => root.markRead(one) }] : []) });
    }
    // Dev only (LUMEN_DEV): a pretend inbox and calendar
    IpcHandler {
        target: "accountsTest"
        enabled: Quickshell.env("LUMEN_DEV") === "1"
        function mail(json: string): void { root.dev = true; root.mail = { configured: true, user: "sam@example.org", host: "imap.example.org" }; root.gotMail(JSON.parse(json)); }
        function events(json: string): void { root.events = JSON.parse(json).events.map(e => Object.assign({ external: true, source: "calendar" }, e)); }
    }
    function setMail(host, user, password, then) {
        const p = mailSet;
        p.cb = then;
        p.command = [scripts + "/halo-mail.py", "set", host.trim() || "imap.gmail.com", user.trim()];
        p.pw = password;
        p.running = true;
    }
    Process {
        id: mailSet
        property var cb: null
        property string pw: ""
        stdinEnabled: true
        onStarted: { write(pw + "\n"); pw = ""; }
        stdout: StdioCollector { onStreamFinished: { let r = {}; try { r = JSON.parse(text); } catch (e) {} const f = mailSet.cb; mailSet.cb = null; if (r.ok) root.refreshMail(); else root.mailError = r.error ?? ""; if (f) f(r); } }
    }
    function removeMail() { job([scripts + "/halo-mail.py", "remove"], () => { unread = []; refreshMail(); }); }
    // ── the email app ──
    property bool aerionInstalled: false
    Process { running: true; command: ["sh", "-c", "flatpak info io.github.hkdb.Aerion >/dev/null 2>&1 && echo yes"]
              stdout: StdioCollector { onStreamFinished: root.aerionInstalled = text.trim() === "yes" } }
    // New in Aerion since you last looked at it: only the number (scripts/aerion-unread.py).
    // An inbox with years of unread mail stays quiet until something arrives.
    property int aerionUnread: -1
    readonly property bool aerionLooks: aerionInstalled && Persist.automates && (Persist.data.mailCount ?? true)
    readonly property bool aerionInFront: Context.cls === "io.github.hkdb.Aerion"
    readonly property int newMail: aerionLooks && aerionUnread >= 0 && Persist.data.mailSeen >= 0 ? Math.max(0, aerionUnread - Persist.data.mailSeen) : 0
    function mailLooked() { if (aerionUnread >= 0) Persist.data.mailSeen = aerionUnread; }
    onAerionInFrontChanged: mailLooked()
    onAerionUnreadChanged: if (aerionInFront || Persist.data.mailSeen < 0 || aerionUnread < Persist.data.mailSeen) mailLooked()
    readonly property string aerionDb: Quickshell.env("HOME") + "/.var/app/io.github.hkdb.Aerion/data/aerion/aerion.db"
    FileView { path: root.aerionLooks ? root.aerionDb + "-wal" : ""; preload: false; printErrors: false; watchChanges: true; onFileChanged: if (!aerionSoon.running) aerionSoon.start() }
    Timer { id: aerionSoon; interval: 8000; onTriggered: aerionCount.running = true }       // a sync writes many times over
    Timer { interval: 5 * 60000; running: root.aerionLooks; repeat: true; triggeredOnStart: true; onTriggered: aerionCount.running = true }
    Process { id: aerionCount; command: [root.scripts + "/aerion-unread.py"]
              stdout: StdioCollector { onStreamFinished: { try { root.aerionUnread = JSON.parse(text).unread ?? -1; } catch (e) {} } } }
    readonly property string mailApp: { const p = Persist.data.mailApp ?? "auto"; return p === "auto" ? (aerionInstalled ? "aerion" : "web") : p; }
    readonly property string mailAppName: mailApp === "aerion" ? "Aerion" : /gmail/.test(mail.host) || !mail.configured ? "Gmail" : "your email"
    function aerion(arg) { Quickshell.execDetached(["flatpak", "run", "io.github.hkdb.Aerion"].concat(arg ? [arg] : [])); }
    function openInbox() {
        if (mailApp === "aerion") { aerion(""); return; }
        Qt.openUrlExternally(/gmail/.test(mail.host) ? "https://mail.google.com/mail/u/0/#inbox" : "mailto:");
    }
    // a draft in your mail, to send yourself
    function compose(to, subject, body) {
        if (mailApp === "aerion") { aerion("mailto:" + encodeURIComponent(to) + "?subject=" + encodeURIComponent(subject) + "&body=" + encodeURIComponent(body)); return; }
        if (/gmail/.test(mail.host) || !mail.configured)
            Qt.openUrlExternally("https://mail.google.com/mail/?view=cm&fs=1&to=" + encodeURIComponent(to) + "&su=" + encodeURIComponent(subject) + "&body=" + encodeURIComponent(body));
        else Qt.openUrlExternally("mailto:" + encodeURIComponent(to) + "?subject=" + encodeURIComponent(subject) + "&body=" + encodeURIComponent(body));
    }

    function job(cmd, then) { const p = runner.createObject(root, { cb: then }); p.command = cmd; p.running = true; }
    Component { id: runner; Process { id: rp; property var cb: null; stdout: StdioCollector { onStreamFinished: { const f = rp.cb; rp.cb = null; if (f) f(text); rp.destroy(); } } } }

    // ── what Halo understands here ──
    function intent(q) {
        const l = q.toLowerCase().replace(/[?.!]+$/, "").trim();
        let m;
        if (/^(any (new )?(e-?mails?|mail)|check (my )?(e-?mail|mail|inbox)|(do i have|have i got) (any )?(new )?(e-?mails?|mail)|my (e-?mails?|inbox)|unread (e-?mails?|mail))$/.test(l)) {
            if (!mail.configured) return { glyph: "mail", title: "Email isn't set up", own: () => Halo.say({ key: "mail", icon: "mail", title: "Email isn't set up", text: "Add your inbox in Settings → Calendar & mail, with an app password.", level: "asked", actions: [{ label: "Set it up", icon: "settings", run: () => SettingsState.launch("accounts") }] }) };
            return { glyph: "mail", title: "Your inbox", own: () => { checkMail(); Halo.say({ key: "mail", icon: "mail", title: unread.length ? unread.length + " unread" : "No unread email",
                text: unread.slice(0, 6).map(m => m.from + ": " + m.subject).join("\n"), level: "asked", duration: 14000,
                actions: [{ label: "Open " + root.mailAppName, icon: "open_in_new", run: () => root.openInbox() }].concat(unread.length > 2 && Ai.configured ? [{ label: "Summarise", icon: "auto_awesome", run: () => root.summariseMail() }] : []) }); } };
        }
        if ((m = /^(?:any )?(?:e-?mails?|mail) from (.+)$/.exec(l)) && mail.configured) {
            const who = m[1].trim();
            const hits = unread.filter(x => (x.from + " " + x.email).toLowerCase().includes(who));
            return { glyph: "mail", title: "Email from " + who, own: () => Halo.say({ key: "mail", icon: "mail", title: hits.length ? hits.length + " unread from " + who : "Nothing unread from " + who,
                     text: hits.map(x => x.subject).join("\n"), level: "asked" }) };
        }
        if (/^summari[sz]e my (e-?mails?|inbox)$/.test(l) && mail.configured) return { glyph: "auto_awesome", title: "Summarising", own: () => root.summariseMail() };
        if ((m = /^(?:e-?mail|write an e-?mail to|draft an e-?mail to|mail) (\S+@\S+|[\w .'-]+?)(?: (?:about|saying|re|regarding) (.+))?$/i.exec(q)) && !/^(e-?mails?|mail) from/i.test(q)) {
            const to = m[1].trim(), about = (m[2] ?? "").trim();
            const addr = /@/.test(to) ? to : (unread.find(x => x.from.toLowerCase().includes(to.toLowerCase()))?.email ?? "");
            return { glyph: "edit", title: "A draft to " + to, own: () => {
                compose(addr, about ? about.charAt(0).toUpperCase() + about.slice(1) : "", "");
                Halo.say({ key: "mail", icon: "edit", title: "Draft opened" + (addr ? " to " + addr : ""), text: addr ? "Write it and press Send — I never send mail myself." : "I don't know " + to + "'s address — add it in the draft.", level: "asked", duration: 6000 });
            } };
        }
        if (/^(what'?s|what is) (on )?(my calendar|on) (today|tomorrow)$|^(what'?s|anything) (on )?tomorrow$|^my (schedule|calendar)( today| tomorrow)?$/.test(l) && events.length) {
            const tomorrow = /tomorrow/.test(l);
            const day = new Date(); day.setHours(0, 0, 0, 0); if (tomorrow) day.setDate(day.getDate() + 1);
            const list = (Planner.upcoming ?? []).filter(e => e.when >= day.getTime() && e.when < day.getTime() + 86400000);
            return { glyph: "event_note", title: tomorrow ? "Tomorrow" : "Today", own: () => Halo.say({ key: "calendar", icon: "event_note", title: (tomorrow ? "Tomorrow" : "Today") + ": " + (list.length ? list.length + (list.length === 1 ? " thing" : " things") : "nothing on the calendar"),
                     text: list.map(e => (e.allDay ? "All day" : Qt.formatTime(new Date(e.when), Theme.timeFormatFull)) + " — " + e.title + (e.location ? " · " + e.location : "")).join("\n"), level: "asked", duration: 14000 }) };
        }
        return null;
    }
    function summariseMail() {
        Ai.show();
        Ai.askWith("Summarise my unread email", "Here are my unread emails (sender and subject only). Group them: what needs a reply or action first, then the rest in a line.\n\n"
                   + unread.map(m => "- " + m.from + " <" + m.email + ">: " + m.subject).join("\n"), ["mail"]);
    }
}

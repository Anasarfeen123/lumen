pragma Singleton
// How Halo understands what you mean when you don't use its words. No model:
//
//   before(q)   phrases you taught it, "a bit more" / "again" / "and tomorrow?",
//               reminders in any order, and things people say instead of asking
//               ("it's too bright", "I can't hear anything")
//   after(q)    nothing knew it: the same words with the typing slips put right
//   facts()     how the computer is right now, for the model
//   offer(text) the "DO: …" line a model may end with → a button, never run by itself
//
// All of these return what Halo.intent returns. Nothing here acts until run()/own().
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

Singleton {
    id: root

    function tell(icon, title, text, extra) { Halo.say(Object.assign({ key: "fact", icon, title, text: text ?? "", level: "asked", duration: 10000 }, extra ?? {})); }
    function fact(icon, title, fn) { return { glyph: icon, title, own: fn }; }
    function act(icon, title, run, extra) { return Object.assign({ glyph: icon, title, plain: true, run }, extra ?? {}); }
    function chip(label, icon, run) { return { label, icon, run }; }
    // questions and writing are the model's, whatever words they contain
    readonly property var forModel: /^(why|explain|write|describe|compare|what do you think|how (do|does|can|would|to)|what (does|is an?|are)|who|tell me (a|about)|should i|summari[sz]e|draft)\b/i

    // ── what was just done, for "a bit more" and "again" ──
    property var last: null             // { raw, topic, dir, at }
    function did(raw, title) {
        const t = (raw + " " + title).toLowerCase();
        const topic = /bright|dim|dark in here|screen (is|too)/.test(t) && !/theme/.test(t) ? "brightness" : /volume|loud|quiet|sound|hear/.test(t) && !/sound:/.test(t) ? "volume" : /weather|forecast|rain|umbrella|jacket/.test(t) ? "weather" : /timer/.test(t) ? "timer" : "";
        const dir = /quiet|soft|lower|down|dim|too (loud|bright)|darker|less/.test(t) ? -1 : 1;
        const switched = /^(?:turn|switch) (?:on|off) (?:the )?(.+)$|^(?:turn|switch) (?:the )?(.+?) (?:on|off)$|^(?:enable|disable) (?:the )?(.+)$/i.exec(raw);
        last = { raw, topic, dir, thing: switched ? (switched[1] ?? switched[2] ?? switched[3]) : "", at: Date.now() };
    }
    readonly property bool fresh: last !== null
    function nudge(topic, by) {
        const bright = topic === "brightness", from = bright ? Brightness.value : Audio.volume;
        const to = Math.max(bright ? 0.05 : 0, Math.min(1, from + by)), pct = Math.round(to * 100) + "%";
        if (Math.abs(to - from) < 0.005) return { glyph: bright ? "brightness_medium" : "volume_up", title: (bright ? "Brightness" : "Volume") + " is already " + (to >= 0.995 ? "at its highest" : to <= (bright ? 0.055 : 0.005) ? "at its lowest" : pct), already: true };
        return act(bright ? (by > 0 ? "brightness_high" : "brightness_low") : (by > 0 ? "volume_up" : "volume_down"), (bright ? "Brightness " : "Volume ") + pct,
                   () => { if (bright) Brightness.set(to); else { if (Audio.muted && by > 0) Audio.toggleMute(); Audio.setVolume(to); } });
    }
    function follow(l) {
        if (!last || Date.now() - last.at > 180000) return null;
        let m;
        if (last.topic === "volume" || last.topic === "brightness") {
            const small = /\b(bit|little|slightly|touch)\b/.test(l) ? 0.08 : 0.15;
            if (/^(a (bit|little|touch) )?(more|further)( please)?$|^(even|some|slightly) more$|^(still )?not enough$|^keep going$/.test(l)) return nudge(last.topic, last.dir * small);
            if (/^(a (bit|little|touch) )?less$|^(that'?s )?too (much|far)$|^not (that|so) much$|^(a (bit|little) )?back$/.test(l)) return nudge(last.topic, -last.dir * 0.08);
        }
        if (last.topic === "weather" && /^(and |what about |how about )?tomorrow$/.test(l)) return Halo.known("weather tomorrow");
        if (last.topic === "timer" && /^(cancel|stop|never ?mind)( (it|that|the timer))?$/.test(l) && Countdown.active) return act("timer_off", "Timer stopped", () => Countdown.stop());
        if (/^(never ?mind|no,? go back|actually,? no|put it back)$/.test(l)) return Halo.known("undo that");
        if (last.thing && (m = /^(?:and )?(?:turn|switch) (?:it|that) (?:back )?(on|off)(?: again)?$/.exec(l))) return Halo.known("turn " + m[1] + " " + last.thing);
        if (/^((do )?(that|it) )?(again|once more)$|^same again$|^repeat that$/.test(l)) return Halo.known(last.raw);
        return null;
    }

    // ── reminders, in whatever order you say them ──
    readonly property var hours: ({ morning: 9, noon: 12, afternoon: 15, evening: 18, night: 20 })
    function whenIn(text) {
        let s = " " + text + " ", m, at = 0;
        const cut = x => { s = s.replace(x, " "); };
        const words = { a: 1, an: 1, one: 1, two: 2, three: 3, four: 4, five: 5, ten: 10, fifteen: 15, twenty: 20, thirty: 30 };
        if ((m = /\b(?:in|after) (half an hour|(?:an? |one )?hour and a half|(?:\d+(?:\.\d+)?|an?|one|two|three|four|five|ten|fifteen|twenty|thirty) ?(?:h|hrs?|hours?|m|mins?|minutes?|days?|weeks?)\b(?: (?:and )?\d+ ?(?:m|mins?|minutes?)\b)?)/i.exec(s))) {
            const t = m[1].toLowerCase(), n = /^([\d.]+|[a-z]+) ?([a-z]+)/.exec(t);
            const more = / (\d+) ?m/.exec(t.replace(/^[\d.]+ ?m[a-z]*/, ""));
            const unit = n[2][0] === "h" ? 60 : n[2][0] === "d" ? 1440 : n[2][0] === "w" ? 10080 : 1;
            const mins = t === "half an hour" ? 30 : /and a half/.test(t) ? 90 : (words[n[1]] ?? +n[1]) * unit + (more ? +more[1] : 0);
            if (!(mins > 0)) return null;
            cut(m[0]);
            return { at: Date.now() + mins * 60000, rest: s, mins };
        }
        const now = new Date();
        let add = 0, day = false, part = "";
        if ((m = /\b(?:(today|tonight|tomorrow)|(?:on |this |next )?(mon|tues?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?|sun)day)\b/i.exec(s))) {
            day = true;
            if (m[2]) { add = (["sun", "mon", "tue", "wed", "thu", "fri", "sat"].indexOf(m[2].slice(0, 3).toLowerCase()) - now.getDay() + 7) % 7 || 7; }
            else if (/tomorrow/i.test(m[1])) add = 1;
            else if (/tonight/i.test(m[1])) part = "night";
            cut(m[0]);
        }
        if ((m = /\b(?:in the |this |at )?(morning|afternoon|evening|night|noon)\b/i.exec(s)) && (day || /\b(in the|this|at) /i.test(m[0]))) { part = m[1].toLowerCase(); cut(m[0]); }
        let h = -1, min = 0;
        if ((m = /\b(?:at|by|around) (\d{1,2})(?:[:.](\d{2}))?(?: ?(am|pm))?\b|\b(\d{1,2})(?:[:.](\d{2}))? ?(am|pm)\b/i.exec(s))) {
            h = +(m[1] ?? m[4]); min = +(m[2] ?? m[5] ?? 0);
            const ap = (m[3] ?? m[6] ?? "").toLowerCase();
            if (h > 23 || min > 59) return null;
            if (ap === "pm" && h < 12) h += 12;
            else if (ap === "am" && h === 12) h = 0;
            else if (!ap && h < 12 && /afternoon|evening|night/.test(part)) h += 12;
            else if (!ap && !part && add > 0 && h >= 1 && h <= 6) h += 12;            // "tomorrow at 5" is the afternoon
            else if (!ap && !part && add === 0 && h >= 1 && h < 12 && h * 60 + min <= now.getHours() * 60 + now.getMinutes()) h += 12;
            cut(m[0]);
        } else if (part) h = hours[part];
        else if (day && add > 0) h = 9;
        if (h < 0) return null;
        at = new Date(now.getFullYear(), now.getMonth(), now.getDate() + add, h, min).getTime();
        if (at <= Date.now()) { if (day) return null; at = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, h, min).getTime(); }
        return { at, rest: s, mins: 0 };
    }
    function reminder(q) {
        const m = /^(?:remind me|set a reminder|don'?t let me forget)\b(.*)$/i.exec(q);
        if (!m) return null;
        const w = whenIn(m[1]);
        if (!w) return null;
        const what = w.rest.replace(/\s+/g, " ").trim().replace(/^(to|that|about|for|of)\s+/i, "").replace(/\s+(to|on|at)$/i, "").trim();
        if (!what) return null;
        return act("alarm", "I'll remind you " + Halo.whenText(w.at) + " — " + what, () => Halo.addReminder(w.at, what));
    }

    // ── what people say instead of asking ──
    readonly property var amounts: ({ max: 100, maximum: 100, full: 100, highest: 100, half: 50, halfway: 50, medium: 50, low: 20, minimum: 5, min: 5, lowest: 5, quarter: 25 })
    function meaning(l) {
        let m;
        const c = chip;
        // the screen and the sound
        if ((m = /^(?:set |put |turn |make )?(?:the |my )?(volume|sound|brightness|screen)(?: up| down)?(?: to| at)? (?:the |a )?(max|maximum|full|highest|half|halfway|medium|low|minimum|min|lowest|quarter)$/.exec(l))) {
            const v = amounts[m[2]], b = /bright|screen/.test(m[1]);
            return nudge(b ? "brightness" : "volume", v / 100 - (b ? Brightness.value : Audio.volume));
        }
        if (/^(?:it'?s |this is |that'?s |the screen'?s? (?:is )?)?(?:way |far |a bit |a little |so )?too bright\b/.test(l))
            return Object.assign(nudge("brightness", -0.25), Theme.dark ? {} : { offer: [c("Dark theme", "dark_mode", () => Halo.handle("dark theme"))] });
        if (/\btoo (dark|dim)\b(?!.*theme)|\bcan'?t see (?:the |my |anything on (?:the |my ))?screen\b/.test(l)) return nudge("brightness", 0.25);
        if (/\bmy eyes (?:hurt|are (?:tired|burning|sore)|ache)\b|\b(?:easier|gentler) on (?:my|the) eyes\b/.test(l))
            return act("visibility", "Warmer, dimmer screen", () => { if (!NightLight.enabled) NightLight.toggle(); Brightness.set(Math.max(0.15, Brightness.value - 0.2)); },
                       { text: "Look at something far away for 20 seconds, too.", offer: Theme.dark ? [] : [c("Dark theme", "dark_mode", () => Halo.handle("dark theme"))] });
        if (/^(?:it'?s |this is |that'?s |the (?:music|sound)(?:'s| is) )?(?:way |a bit |so )?too loud\b/.test(l)) return nudge("volume", -0.2);
        if (/^(?:it'?s |this is |that'?s |the (?:music|sound)(?:'s| is) )?(?:way |a bit |so )?too quiet\b/.test(l)) return nudge("volume", 0.2);
        if ((m = /^(?:make it |turn it |turn this |go )?(?:(a (?:bit|little)|much|way) )?(louder|quieter|softer|up|down)(?: (a (?:bit|little)))?$/.exec(l)) && (/loud|quiet|soft/.test(m[2]) || /^turn/.test(l)))
            return nudge(last?.topic === "brightness" && Date.now() - last.at < 180000 && /up|down/.test(m[2]) ? "brightness" : "volume", (/loud|up/.test(m[2]) ? 1 : -1) * (/bit|little/.test(l) ? 0.08 : /much|way/.test(l) ? 0.3 : 0.15));
        if (/^(?:i )?can'?t hear (?:anything|it|the|any|my)\b|^(?:there'?s |i have )?no (?:sound|audio)$|^(?:the |my )?(?:sound|audio|speakers?) (?:is|are|does|do)(?:n'?t| not) work(?:ing)?$/.test(l)) return noSound();
        // what you're about to do
        if (/^(?:i'?m |i am )?(?:going|off|heading) to (?:sleep|bed)\b|^good ?night$|^time (?:for|to) (?:bed|sleep)$/.test(l)) {
            const up = Alarms.upcoming[0];
            return act("bedtime", "Good night", () => { Focus.set("sleep"); if (Media.playing) Media.sleepIn(20); },
                       { text: (up ? "Alarm " + Alarms.inText(up.at) + ". " : "No alarm is set. ") + "Quiet and warm light are on" + (Media.playing ? "; the music stops in 20 min." : "."),
                         offer: [c("Lock", "lock", () => Halo.handle("lock"))] });
        }
        if (/^(?:i (?:need|want|have) to |help me |let me |time to )(?:focus|concentrate|get (?:some )?work done)$|^(?:i'?m )?(?:getting )?distracted$/.test(l))
            return act("psychology", "Deep work", () => Focus.set("deep"), { text: "25-minute rounds, and notifications wait.", offer: [c("Stop", "close", () => Focus.set("off"))] });
        if ((m = /^(?:i (?:need|want|have) to |i'?m going to |let me |help me )?(?:study|work|focus|read|code) for (.+)$/.exec(l))) {
            const w = whenIn("in " + m[1]);
            if (w?.mins) return act("school", "Quiet for " + w.mins + " min", () => { quietFor(w.mins); Countdown.startTimer(w.mins * 60000, "Study"); }, { text: "The timer's running and notifications wait until it ends." });
        }
        if (/^(?:i'?m |i am )(?:in|on|joining|starting) (?:a |my |the )?(?:meeting|call|class|lecture)(?: now)?$/.test(l))
            return act("groups", "Quiet for your meeting", () => { Notifications.setDnd(true, true); if (Media.playing) Media.toggle(); }, { text: "Notifications wait" + (Media.playing ? " and the music is paused." : "."), offer: [c("I'm back", "check", () => Notifications.setDnd(false, false))] });
        if ((m = /^(?:stop|pause|mute|hold|silence|no|snooze) (?:all |the |my )?notifications(?: for (.+))?$/.exec(l)) || (m = /^(?:do not disturb|dnd|quiet)(?: on)? for (.+)$/.exec(l))) {
            const w = m[1] ? whenIn("in " + m[1]) : null;
            if (m[1] && !w?.mins) return null;
            return act("do_not_disturb_on", w ? "Quiet for " + w.mins + " min" : "Do Not Disturb on", () => { if (w) quietFor(w.mins); else Notifications.setDnd(true, true); });
        }
        if ((m = /^wake me(?: up)? (?:in|after) (.+)$/.exec(l))) {
            const w = whenIn("in " + m[1]);
            if (w?.mins) { const t = Qt.formatTime(new Date(w.at), "HH:mm"); return act("alarm_add", "Alarm " + Alarms.timeText(t) + ", in " + w.mins + " min", () => Alarms.add(t, [], "")); }
        }
        if (/^(?:i'?m )?(?:so )?bored\b|^(?:play|put on) something(?: (?:nice|good))?$/.test(l) && !/game/.test(l))
            return Media.present && !Media.playing ? act("play_arrow", "Playing " + (Media.title || "again"), () => Media.toggle()) : Halo.known("play some music");
        // the screen, saved
        if (/^(?:take|grab|get)(?: me)? (?:a |another )?screen ?shot(?: of (?:the |my |this )?(?:whole )?screen)?$|^screen ?shot(?: this)?$/.test(l))
            return act("screenshot_monitor", "Taking a screenshot", () => { Ai.open = false; later(Theme.lumenRoot + "/scripts/screenshot.sh", "screen"); });
        if (/^(?:take |grab )?(?:a )?screen ?shot (?:of )?(?:a |this |the )?(window|region|area|part.*)$/.test(l))
            return act("screenshot_region", "Taking a screenshot", () => { Ai.open = false; later(Theme.lumenRoot + "/scripts/screenshot.sh", /window/.test(l) ? "window" : "region"); });
        if (/^(?:i want to |start |let me )?(?:record|recording)(?: a video of)? (?:my |the |this )?screen$|^start (?:a )?(?:screen )?recording$/.test(l))
            return act("screen_record", "Recording the screen", () => { Ai.open = false; later(Theme.lumenRoot + "/scripts/screen-record.sh", "toggle", "screen"); }, { text: "Do the same to stop." });
        if (/^(?:show|open)(?: me)? (?:my |the )?(?:last|latest|newest) screen ?shot$/.test(l)) return fact("image", "Your last screenshot", () => look("shot"));
        if (/^what did i (?:just )?copy\b|^(?:show|open)(?: me)? (?:my |the )?(?:clipboard|copied (?:things|stuff))(?: history)?$/.test(l)) return fact("content_paste", "What you copied", () => { Ai.open = false; Overview.toggle("clipboard"); });
        if ((m = /^where (?:did i put|are|is) my notes? (?:on|about|for) (.+)$/.exec(l)) || (m = /^(?:find|show|open)(?: me)? my notes? (?:on|about|for) (.+)$/.exec(l))) {
            const w = m[1].split(" ").filter(x => x.length > 2), n = Notes.all.find(x => w.every(y => x.title.toLowerCase().includes(y))) ?? Notes.all.find(x => w.some(y => x.title.toLowerCase().includes(y)));
            return n ? fact("description", n.title, () => tell("description", n.title, "", { actions: [chip("Open", "open_in_new", () => Quickshell.execDetached(["xdg-open", Notes.pathOf(n.file)]))] })) : Halo.known("find file " + m[1]);
        }
        // power, and the places people name
        if (/^lock(?: (?:it|up|the|my|this))*(?: (?:screen|computer|laptop|pc))?$/.test(l)) return act("lock", "Locked", () => Session.run("lock"));
        if (/^(?:shut ?down|power ?off|turn off|switch off|shut|turn it all off)(?: (?:the|my|this))?(?: (?:computer|laptop|pc|system))?(?: now)?$/.test(l) && l !== "shut" && !/^(turn|switch) off$/.test(l))
            return { glyph: "power_settings_new", title: "Shut down", ask: true, run: () => Quickshell.execDetached(["systemctl", "poweroff"]) };
        if (/^(?:restart|reboot)(?: (?:the|my|this))?(?: (?:computer|laptop|pc|system))?(?: now)?$/.test(l)) return { glyph: "restart_alt", title: "Restart the computer", ask: true, run: () => Quickshell.execDetached(["systemctl", "reboot"]) };
        if (/^(?:log|sign) ?(?:me )?out$/.test(l)) return { glyph: "logout", title: "Log out", ask: true, run: () => Session.run("logout") };
        if (/^(?:suspend|(?:go to |put (?:it|the (?:computer|laptop)) to )sleep|sleep now)$/.test(l)) return act("bedtime", "Going to sleep", () => Session.run("suspend"));
        if (/^(?:open |show )?(?:the |lumen )?settings$/.test(l)) return act("settings", "Opening Settings", () => SettingsState.launch(""));
        if (/^(?:open|show)(?: me)? (?:my |the )?(?:calendar|planner|agenda)$/.test(l)) return act("event_note", "Your planner", () => { Planner.open = true; });
        if (/^(?:change|choose|pick|show|open|new)(?: me)? (?:my |the |a )?(?:new |different )?(?:wallpapers?|background)(?: picker)?$/.test(l)) return act("wallpaper", "Pick a wallpaper", () => { Ai.open = false; Wallpapers.show(); });
        if (/^(?:open|show)(?: me)? (?:my |the )?notifications$/.test(l)) return act("notifications", "Your notifications", () => { Ai.open = false; Sidebar.show("notifications"); });
        if (/^(?:open|launch|start) (?:vs ?code|visual studio)$/.test(l) ) { const e = DesktopEntries.heuristicLookup("code"); if (e) return act("code", "Opening " + e.name, () => e.execute()); }
        if (/^(?:open|launch|start) (?:the |my |a )?(?:web )?browser$/.test(l)) return act("public", "Opening your browser", () => Quickshell.execDetached(["sh", "-c", 'exec gtk-launch "$(xdg-settings get default-web-browser)"']));
        if ((m = /^put (?:me )?(?:some |on )?(.+?)(?: music)? on$/.exec(l))) { const g = Halo.known("play " + m[1] + " music"); if (g && !/^Finding/.test(g.title)) return g; }
        // about the computer
        if (/^how much (?:ram|memory|cpu) (?:is|am i|are we)(?: being)? us(?:ed|ing)$/.test(l)) return Halo.known("what's using my memory");
        if (/^(?:how much )?(?:disk|storage|free)?(?: ?space)(?: (?:is|do i have))?(?: (?:left|free|available))*$|^(?:is )?my (?:disk|storage|drive) (?:is )?(?:nearly |almost )?full$|^(?:disk|storage)$/.test(l) && l.length > 4) return fact("hard_drive", "Disk space", () => look("disk"));
        if (/^(?:what'?s |what is |show )?(?:my )?(?:local )?ip(?: address)?$/.test(l)) return fact("lan", "Your address", () => look("ip"));
        if (/^how long have i been (?:on|using|at) (?:the |my |this )?(?:computer|laptop|pc)\b|^(?:my )?screen ?time(?: today)?$/.test(l)) return fact("hourglass_top", "Today", () => {
            const top = Object.entries(ScreenTime.data.apps ?? {}).map(([id, v]) => [id, typeof v === "number" ? v : (v?.secs ?? v?.total ?? 0)]).sort((a, b) => b[1] - a[1]).filter(x => x[1] > 60).slice(0, 3);
            tell("hourglass_top", ScreenTime.enabled ? ScreenTime.fmt(ScreenTime.data.total ?? 0) + " today" : "Screen time is off", top.map(x => ScreenTime.nameOf(x[0]) + " " + ScreenTime.fmt(x[1])).join(" · "));
        });
        if (/^(?:my |the )?(?:wi-?fi|internet|network|connection|web)(?:'s| is| isn'?t| does| doesn'?t)?(?: (?:not|so|very|really|super))?(?: (?:working|work|slow|down|bad|broken|dead|connecting))$|^(?:i have )?no internet$|^(?:check|test|fix) (?:my |the )?(?:wi-?fi|internet|network|connection)$|^(?:am i|is it) online$/.test(l)) return fact("network_check", "Checking the connection", () => network());
        if (/^do i need (?:a )?(?:jacket|coat|sweater|umbrella)\b|^what should i wear\b/.test(l)) return fact("checkroom", "Weather", () => {
            const w = Halo.weather(0), t = Weather.now ? (Weather.now.feels ?? Weather.now.temp) : null;
            tell(w.icon, w.title, (t === null ? "" : t < 12 ? "Take a warm jacket. " : t < 20 ? "Take a light jacket. " : "No jacket needed. ") + (w.text ?? ""));
        });
        if (/^(?:close|quit) (?:everything|all(?: (?:the|my|of))?(?: (?:windows|apps))?)(?: here)?$/.test(l)) {
            const all = Hyprland.focusedWorkspace?.toplevels?.values ?? [];
            if (!all.length) return { glyph: "select_all", title: "No windows are open here", already: true };
            return { glyph: "close", title: "Close " + all.length + (all.length === 1 ? " window" : " windows") + " on this workspace", ask: true,
                     run: () => { for (const w of all) Hypr.closeWindow("0x" + String(w.address).replace(/^0x/, "")); } };
        }
        return null;
    }
    function later(...cmd) { Quickshell.execDetached(["sh", "-c", 'sleep 0.6; exec "$@"', "sh"].concat(cmd)); }

    // Quiet for a while; survives a reload (Persist)
    function quietFor(mins) { Notifications.setDnd(true, true); Persist.data.haloQuietUntil = Date.now() + mins * 60000; }
    Timer {
        interval: 10000; repeat: true; triggeredOnStart: true
        running: Persist.automates && (Persist.data.haloQuietUntil ?? 0) > 0
        onTriggered: if (Date.now() >= Persist.data.haloQuietUntil) { Persist.data.haloQuietUntil = 0; if (Notifications.dnd) Notifications.setDnd(false, false); }
    }

    // "I can't hear anything": look before touching
    function noSound() {
        const more = [chip("Sound settings", "tune", () => SettingsState.launch("sound")), chip("Restart audio", "healing", () => HaloExtras.restartAudio())];
        const where = Audio.deviceName ? "Sound goes to " + Audio.deviceName + "." : "";
        if (!Audio.ready) return fact("volume_off", "No sound", () => tell("volume_off", "The audio service isn't answering", "Restarting it usually helps.", { actions: more, tone: "concerned" }));
        if (Audio.muted) return act("volume_up", "It was muted — sound is on", () => Audio.toggleMute(), { text: where });
        if (Audio.volume < 0.35) return Object.assign(nudge("volume", 0.5 - Audio.volume), { text: where });
        const g = Audio.appGroups.find ? Audio.appGroups.find(x => Audio.groupMuted(x)) : null;
        if (g) return act("volume_up", g.name + " was muted — it's on now", () => Audio.toggleGroupMute(g), { text: where });
        return fact("volume_up", "No sound", () => tell("volume_up", "Volume is " + Math.round(Audio.volume * 100) + "% and nothing is muted", where + " Is that where you're listening?", { actions: more }));
    }

    // ── looks that take a moment ──
    function look(what) {
        looker.running = false; looker.what = what;
        looker.command = ["sh", "-c", ({
            disk: 'df -h --output=avail,size,pcent "$HOME" | tail -1; df -h --output=avail,size,pcent / | tail -1',
            ip: 'ip -4 -o route get 1.1.1.1 2>/dev/null | sed -n "s/.* dev \\([^ ]*\\).* src \\([^ ]*\\).*/\\2 \\1/p"',
            shot: 'd="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots"; f=$(ls -t "$d" 2>/dev/null | head -1); [ -n "$f" ] && echo "$d/$f"',
            // the router first, then the outside, then names: the first that fails is the fault
            net: 'g=$(ip route | awk "/^default/{print \\$3; exit}"); [ -n "$g" ] && ping -c2 -W1 "$g" >/dev/null 2>&1 && echo router; t=$(ping -c3 -i0.3 -W2 1.1.1.1 2>/dev/null | sed -n "s|.*= [^/]*/\\([0-9]*\\).*|\\1|p"); [ -n "$t" ] && echo "out $t"; timeout 4 getent hosts fedoraproject.org >/dev/null && echo names'
        })[what]];
        looker.running = true;
    }
    Process {
        id: looker
        property string what: ""
        stdout: StdioCollector { onStreamFinished: root.seen(looker.what, text.trim()) }
    }
    function seen(what, out) {
        if (what === "disk") {
            const rows = out.split("\n").map(r => r.trim().split(/\s+/)), h = rows[0] ?? [], used = parseInt(h[2]);
            tell("hard_drive", h[0] ? h[0] + " free of " + h[1] : "I couldn't read the disk", used >= 90 ? "That's " + used + "% full; clearing Downloads and the trash helps most." : h[0] ? used + "% used" : "",
                 { tone: used >= 90 ? "concerned" : "normal", actions: used >= 80 ? [chip("Tidy downloads", "folder_managed", () => Halo.handle("tidy downloads"))] : [] });
        } else if (what === "ip") {
            const [ip, dev] = out.split(" ");
            tell("lan", ip || "Not connected", ip ? "On this network (" + dev + ")" : "", { speak: false, actions: ip ? [chip("Copy", "content_copy", () => Quickshell.execDetached(["wl-copy", "--", ip]))] : [] });
        } else if (what === "shot") {
            tell("image", out ? out.replace(/.*\//, "") : "No screenshots yet", "", { actions: out ? [chip("Open", "open_in_new", () => Quickshell.execDetached(["xdg-open", out])), chip("Copy", "content_copy", () => Quickshell.execDetached(["sh", "-c", 'wl-copy --type image/png < "$1"', "sh", out])), chip("All captures", "photo_library", () => DesktopTools.show("screenshots"))] : [] });
        } else if (what === "net") {
            const router = /router/.test(out), ms = +(/out (\d+)/.exec(out)?.[1] ?? -1), names = /names/.test(out), open = chip("Wi-Fi", "wifi", () => Sidebar.showDetail("wifi"));
            const weak = Network.connected && Network.strength > 0 && Network.strength < 0.4;
            if (ms >= 0 && names) tell("network_check", ms > 200 || weak ? "Connected, but slow" : "The connection is fine", "Reply time " + ms + " ms" + (weak ? "; the Wi-Fi signal is weak here, so moving closer helps." : ms > 200 ? "." : ". If one site is slow, it's likely the site."), { actions: weak ? [open] : [] });
            else if (ms >= 0) tell("dns", "Online, but website names don't load", "The network's name server (DNS) isn't answering. Reconnecting usually fixes it.", { tone: "concerned", actions: [open] });
            else tell("wifi_off", router ? "Your Wi-Fi works, the internet behind it doesn't" : "I can't reach the router", router ? "Restart the router, or sign in if this network has a login page." : "Reconnect to the Wi-Fi, or move closer.", { tone: "concerned", actions: [open] });
        }
    }
    function network() {
        if (!Network.wired && !Network.wifiEnabled) { tell("wifi_off", "Wi-Fi is off", "", { actions: [chip("Turn it on", "wifi", () => Network.setWifiEnabled(true))] }); return; }
        if (!Network.wired && !Network.connected) { tell("wifi_find", "Not connected to any Wi-Fi", "", { actions: [chip("Choose one", "wifi", () => Sidebar.showDetail("wifi"))] }); return; }
        look("net");
    }

    // ── phrases you taught it: "when I say study time, turn on do not disturb and volume 20" ──
    readonly property var phrases: Persist.data.haloPhrases ?? []       // [{ say, does: [..] }]
    function plain(t) { return t.toLowerCase().replace(/["“”.,!?]/g, "").replace(/\s+/g, " ").trim(); }
    function parts(t) { return t.split(/\s*[,;]\s*(?:and\s+)?(?:then\s+)?|\s+and\s+(?:then\s+)?|\s+then\s+/i).map(x => x.trim()).filter(x => x); }
    function taught(q, l) {
        let m;
        if ((m = /^when(?:ever)? i say ["“']?(.+?)["”']?(?:\s*[,:]\s*|\s+then\s+|["”']\s+)(?:then |please |you should )?(.+)$/i.exec(q))) {
            const say = plain(m[1]), whole = Halo.known(m[2]), does = whole ? [m[2]] : parts(m[2]);
            const bad = does.find(d => !Halo.known(d));
            if (bad) return fact("school", "I can't do that yet", () => tell("school", "I don't know how to “" + bad + "”", "Use things I can do on their own, like “volume 20” or “open files”."));
            return act("school", "Learned: “" + say + "”", () => { Persist.data.haloPhrases = phrases.filter(p => p.say !== say).concat([{ say, does }]).slice(-40); }, { text: does.join(" · ") });
        }
        if (/^(?:what have (?:i|you) (?:taught you|learned)|(?:show |list )?my (?:phrases|routines))$/.test(l))
            return fact("school", "Your phrases", () => tell("school", phrases.length ? "What you taught me" : "Nothing yet", phrases.length ? phrases.map(p => "“" + p.say + "” → " + p.does.join(", ")).join("\n") : "Say “when I say study time, turn on do not disturb and volume 20”.", { duration: 15000 }));
        if ((m = /^(?:forget|delete|remove|unlearn) (?:the )?(?:phrase|routine) (.+)$/.exec(l))) {
            const say = plain(m[1]), hit = phrases.some(p => p.say === say);
            return hit ? act("school", "Forgotten: “" + say + "”", () => { Persist.data.haloPhrases = phrases.filter(p => p.say !== say); }) : { glyph: "school", title: "No phrase “" + say + "”", already: true };
        }
        const p = phrases.find(x => x.say === plain(q));
        if (!p) return null;
        const its = p.does.map(d => Halo.known(d)).filter(x => x), asks = its.some(x => x.ask);
        return { glyph: "school", title: asks ? its.map(x => x.title).join(", ") : p.say.charAt(0).toUpperCase() + p.say.slice(1), plain: true, ask: asks, text: asks ? "" : p.does.join(" · "),
                 run: () => { for (const x of its) if (!x.already) (x.run ?? x.own)(); } };
    }

    function before(q) {
        const l = q.toLowerCase().replace(/[‘’]/g, "'").replace(/\s+/g, " ");
        const t = taught(q, l) ?? follow(l);
        if (t) return t;
        const r = reminder(q);
        if (r) return r;
        if (forModel.test(l) && !/^how (much|long)/.test(l) || l.split(" ").length > 12) return null;
        return meaning(l);
    }

    // ── slips of the fingers: only for short requests, only when the result is something Halo knows ──
    readonly property var words: ("turn switch open close launch start stop play pause resume set mute unmute enable disable show hide lock take record next previous skip dim brighten remind wake volume brightness bluetooth wifi night light dark theme mode screen screenshot music timer alarm disturb notifications caffeine workspace window fullscreen "
        + "settings files browser terminal calculator weather battery wallpaper keyboard airplane saver focus minutes tomorrow").split(" ")
    // letters changed, missing, extra or swapped
    function apart(a, b) {
        const d = [];
        for (let i = 0; i <= a.length; i++) { d.push([i]); for (let j = 1; j <= b.length; j++) d[i][j] = i === 0 ? j : Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1), i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1] ? d[i - 2][j - 2] + 1 : 99); }
        return d[a.length][b.length];
    }
    function mend(q) {
        const out = q.replace(/^(turn|switch) of /i, "$1 off ").split(/\s+/).map(w => {
            const l = w.toLowerCase();
            if (l.length < 4 || !/^[a-z-]+$/.test(l) || words.includes(l)) return w;
            const hits = words.filter(k => Math.abs(k.length - l.length) <= 1 && apart(l, k) <= (l.length >= 7 ? 2 : 1));
            return hits.length === 1 ? hits[0] : w;
        }).join(" ");
        return out === q ? "" : out;
    }
    function after(q) {
        if (q.split(/\s+/).length > 8 || forModel.test(q)) return null;
        const fixed = mend(q);
        if (!fixed || !words.includes(fixed.split(/\s+/)[0].toLowerCase())) {
            if (/^remind me\b/i.test(q)) return fact("alarm", "When?", () => tell("alarm", "When should I remind you?", "Say it with a time, like “" + q + " at 6” or “… tomorrow morning”."));
            return null;
        }
        return before(fixed) ?? Halo.known(fixed);
    }

    // ── for the model ──
    // How things are now, only what the question is about. Your to-dos, events, song and app
    // only go to a model on this computer.
    function facts(q) {
        const l = " " + (q ?? "").toLowerCase() + " ", f = [];
        const about = re => re.test(l);
        const desk = about(/\b(screen|display|dark|bright\w*|gloomy|dim|light|theme|eyes|read|see)\b/), sound = about(/\b(loud\w*|quiet\w*|volume|sound|hear|audio|blaring|noise|noisy)\b/);
        if (desk) f.push(Theme.tokens.theme + " theme", ...(Brightness.available ? ["brightness " + Math.round(Brightness.value * 100) + "%"] : []));
        if (sound) f.push("volume " + (Audio.muted ? "muted" : Math.round(Audio.volume * 100) + "%"));
        if (Battery.available && about(/\b(battery|charge\w*|charging|plug\w*|power|last)\b/))
            f.push("battery " + Math.round(Battery.percentage * 100) + "% " + (Battery.pluggedIn ? "plugged in" : "on battery, " + (Battery.forecastText ? "about " + Battery.forecastText + " left" : "time left not known yet, so say you can't tell")));
        if (about(/\b(wi-?fi|internet|online|network|connect\w*)\b/)) f.push(Network.connected || Network.wired ? "online" : "not connected");
        if (about(/\b(notification\w*|interrupt\w*|pop ?-?ups?|distract\w*|disturb)\b/)) f.push("Do Not Disturb " + (Notifications.dnd ? "on" : "off"));
        if (Ai.local) {
            if (Media.present && about(/\b(song|music|playing|track|artist|listening|album)\b/)) f.push((Media.playing ? "playing " : "paused: ") + "\"" + Media.title + "\"" + (Media.artist ? " by " + Media.artist : ""));
            if (Context.cls && about(/\b(this|current) (app|window|program)\b/)) f.push("focused app " + Context.cls);
            if (about(/\b(to-?dos?|tasks?|have to do|left to do|need to do|should i do|busy|free|schedule|plans?|agenda|events?|today|tomorrow|week)\b/)) {
                const todo = (Planner.todos ?? []).filter(t => !t.done).slice(0, 8).map(t => t.text), next = Planner.upcoming.slice(0, 4).map(e => e.title + " (" + Planner.whenLabel(e.when, e.allDay) + ")");
                f.push(todo.length ? "to-dos: " + todo.join("; ") : "no to-dos", next.length ? "next events: " + next.join("; ") : "no upcoming events");
            }
        }
        return f.length ? "Live facts about this computer (use them only if the question needs them): " + f.join(", ") + ".\n" : "";
    }
    // Only when you're telling it something: small models otherwise add a button to every answer
    function mayDo(q) {
        q = (q ?? "").trim();
        return q !== "" && !q.startsWith("/") && q.split(/\s+/).length <= 18 && !/[?`{]/.test(q) && !forModel.test(q)
            && !/^(what|when|where|which|whose|will|is|are|am|do|does|did|has|have|calculate|translate|command|code|list|give|define|fix|a train)\b/i.test(q);
    }
    readonly property string canDo: "You can't change this computer yourself, but you can offer actions as a button. Only if the user wants something done on the computer, finish with a last line for each action (at most four): DO: followed by exactly one of: "
        + "volume N | brightness N | open APP | dark theme | light theme | turn on night light | turn off night light | turn on do not disturb | turn off do not disturb | timer N min | play SONG | pause music | take a screenshot | to-do: TEXT | add event DAY TIME TITLE | remind me in N min to TEXT. Never write DO: for ordinary questions. Never say you did it.\n"
        + "Example: \"this room is gloomy, I can barely read the display\" -> \"A brighter screen should help.\nDO: brightness 90\". \"put on something calm\" -> \"Something calm it is.\nDO: play calm piano\". \"I am about to give a presentation\" -> \"Good luck! I can get the screen ready.\nDO: brightness 100\nDO: turn on do not disturb\". \"what is a kernel?\" -> just the answer."
    // Halo shows Markdown, not LaTeX: "$1300 \div 60 \approx 21.7$" → "1300 ÷ 60 ≈ 21.7". Code and prices ("$5") stay.
    function plainMaths(text) {
        const signs = { times: "×", cdot: "·", div: "÷", approx: "≈", ge: "≥", geq: "≥", le: "≤", leq: "≤", ne: "≠", neq: "≠", pm: "±", Rightarrow: "⇒", implies: "⇒", rightarrow: "→", to: "→", quad: " ", left: "", right: "" };
        const plain = m => m.replace(/\\(?:text|mathrm|mathbf|boxed)\{([^{}]*)\}/g, "$1").replace(/\\d?frac\{([^{}]*)\}\{([^{}]*)\}/g, "($1)/($2)")
            .replace(/\\sqrt\{([^{}]*)\}/g, "√($1)").replace(/\\([A-Za-z]+)/g, (all, w) => signs[w] ?? all).replace(/\\([%$,;])/g, (all, c) => /[,;]/.test(c) ? " " : c).trim();
        return text.split(/(```[\s\S]*?(?:```|$)|`[^`\n]*`)/).map((part, i) => i % 2 ? part
            : part.replace(/\$\$([\s\S]+?)\$\$|\\\[([\s\S]+?)\\\]|\\\(([\s\S]+?)\\\)/g, (all, a, b, c) => plain(a ?? b ?? c))
                  .replace(/\$([^\s$](?:[^$\n]*[^\s$])?)\$(?!\d)/g, (all, m) => /[\\=+×^]|^[A-Za-z]$|^[\d.,]+$/.test(m) ? plain(m) : all)).join("");
    }
    // the last line only, so an answer that happens to contain "Do:" is left alone
    readonly property var offered: /(?:(?:^|\n)\s*[-*`]*\s*DO:[^\n]*)+\s*$/i
    function clean(text) { return text.replace(offered, "").replace(/\s+$/, ""); }
    function offer(text) {
        const m = offered.exec(text);
        if (!m) return null;
        const steps = [], seen = [];
        for (const line of m[0].split("\n")) {
            const d = /DO:\s*[*`]*\s*(.+?)[\s*`.]*$/i.exec(line)?.[1];
            if (!d) continue;
            // the answer may quote a page or a file: a short list of harmless things, and you press the button
            if (d.length > 80 || /\b(SONG|APP|TEXT|TITLE|DAY|TIME|N)\b/.test(d) || !/^(volume \d|brightness \d|open [\w .-]+$|(dark|light) theme|turn (on|off) (night light|do not disturb)|timer \d|play \S|pause music|take a screenshot|to-?do: \S|add event \S|remind me (in|at|tomorrow)\b)/i.test(d)) continue;
            const it = before(d) ?? Halo.known(d);
            if (!it || it.already || it.ask || (it.own && !it.run) || seen.includes(it.title)) continue;
            seen.push(it.title);
            steps.push({ said: d, title: HaloPlan.ahead(it.title), glyph: it.glyph, run: it.run });
        }
        if (!steps.length) return null;
        if (steps.length === 1) return { icon: steps[0].glyph, title: steps[0].title, text: "", tone: "normal", actions: [chip("Do it", "check", () => Halo.handle(steps[0].said, "panel"))] };
        return HaloPlan.card(steps.slice(0, 4));
    }
}

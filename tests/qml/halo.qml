// Halo's text-only baseline, against the real Ai service and scripts/ai.sh,
// with tests/mock_ollama.py standing in for Ollama (LUMEN_OLLAMA_URL).
// Run by tests/test_halo_baseline.py; prints LUMEN_QA_* markers.
import QtQuick
import Quickshell
import qs.services

Scope {
    id: qa
    property bool failed: false
    property int index: -1
    property real stepStarted: 0
    property var phases: []
    function expect(condition, label) {
        if (!condition) { failed = true; console.warn("LUMEN_QA_FAIL: " + label); }
    }
    function last() { return Ai.messages[Ai.messages.length - 1] ?? {}; }
    function finish() {
        if (!ticker.running) return;
        ticker.running = false;
        console.warn(failed ? "LUMEN_QA_FAILURE" : "LUMEN_QA_SUCCESS");
        Qt.exit(failed ? 1 : 0);
    }
    Connections {
        target: Ai
        function onPhaseChanged() { if (Ai.phase && !qa.phases.includes(Ai.phase)) qa.phases = qa.phases.concat([Ai.phase]); }
    }

    // Each step: run() once, then wait until done() is true (or `limit` ms pass)
    readonly property var steps: [
        { name: "local setup is detected", limit: 8000,
          run: () => { Persist.data.aiProvider = "ollama"; Persist.data.aiModel = "auto"; Ai.refreshStatus(); },
          done: () => Ai.statusKnown && Ai.configured,
          check: () => {
              expect(Ai.model === "tiny:1b", "auto picks the smallest text model, got " + Ai.model);
              expect(Ai.visionModel === "seeing:4b", "auto knows the model that reads images");
              const names = ["gemma3:4b", "qwen3.5:9b", "qwen2.5-coder:3b", "mistral:latest"].map(Ai.modelName).join(", ");
              expect(names === "Gemma 3, Qwen 3.5, Qwen 2.5 Coder, Mistral", "models have plain names, got " + names);
          } },
        { name: "Halo understands plain speech without a model", limit: 3000,
          run: () => {
              const does = q => { const it = Halo.intent(q); return it ? (it.ask ? "asks: " : "") + it.title : ""; };
              const same = (q, re) => expect(re.test(does(q)), "“" + q + "” → " + (does(q) || "nothing"));
              same("my eyes hurt", /Warmer/); same("i'm going to sleep", /Good night/); same("shut down", /^asks: Shut down/);
              same("trun on do not distrub", /Do Not Disturb|Disturb/i); same("take a screenshot", /screenshot/i);
              same("remind me to call mum tomorrow at 5", /tomorrow at (5:00 PM|17:00).* — call mum$/);
              same("remind me in half an hour to check the oven", /in 30 min — check the oven/);
              same("wake me in 20 minutes", /in 20 min/); same("stop notifications for an hour", /60 min/);
              same("remind me to buy milk", /When/);
              // the model's, whatever words they contain
              for (const q of ["why is the sky blue", "write a poem about rain", "explain bright stars", "what do you think of dark mode", "make it louder than bombs lyrics meaning please", "start a fire"])
                  expect(does(q) === "", "“" + q + "” belongs to the model, got " + does(q));
              // follow-ups go with what was just done
              expect(HaloSense.follow("a bit more") === null, "nothing to follow yet");
              HaloSense.did("volume 40", "Volume at 40%");
              same("a bit more", /Volume/); same("too much", /Volume/);
              HaloSense.did("turn on night light", "Night light on");
              same("turn it off", /Night light/);
              same("when i say party, open the pod bay doors", /can't do that/);
              Halo.intent("when I say study time, turn on do not disturb and timer 25 min").run();
              // a model's offer: harmless things only, and never by itself
              expect(HaloSense.offer("Sure.\nDO: timer 5 min")?.actions.length === 1, "an offer becomes a button");
              for (const bad of ["DO: shut down", "DO: open foo; rm -rf ~", "DO: message Sam: hi", "DO: play SONG", "DO: open APP", "no action here"])
                  expect(HaloSense.offer("x\n" + bad) === null, "never offered: " + bad);
              expect(HaloSense.facts("what is the capital of France?") === "", "nothing about you goes along unless it's asked about");
              expect(/no to-dos/.test(HaloSense.facts("what do I still have to do today?")), "your to-dos when you ask about them");
              expect(HaloSense.mayDo("this room is so gloomy") && !HaloSense.mayDo("explain recursion") && !HaloSense.mayDo("will it last?"), "buttons only when you're telling it something");
              expect(HaloSense.clean("Brighter helps.\nDO: brightness 90") === "Brighter helps.", "the line itself isn't shown");
          },
          done: () => HaloSense.phrases.length === 1,
          check: () => {
              expect(HaloSense.phrases[0].does.length === 2, "two things learned");
              expect(/^Study time/.test(Halo.intent("Study time").title), "a taught phrase is known");
          } },
        { name: "a taught phrase can be forgotten", limit: 3000,
          run: () => Halo.intent("forget the phrase study time").run(),
          done: () => HaloSense.phrases.length === 0,
          check: () => expect(!/^Study time/.test(Halo.intent("study time")?.title ?? ""), "it no longer means anything") },
        { name: "maths reads as text", limit: 3000,
          run: () => {},
          done: () => true,
          check: () => {
              const is = (from, to) => expect(HaloSense.plainMaths(from) === to, from + " → " + HaloSense.plainMaths(from));
              is("So $1,300 \\div 60 \\approx 21.67 \\text{ minutes}$.", "So 1,300 ÷ 60 ≈ 21.67  minutes.");
              is("\\[ x = \\frac{3}{4} \\]", "x = (3)/(4)");
              is("It costs $5 or $10, not $15.", "It costs $5 or $10, not $15.");
              is("Run `echo $A=$B` or\n```sh\nx=$a+$b\n```", "Run `echo $A=$B` or\n```sh\nx=$a+$b\n```");
              is("Set $HOME and $PATH first", "Set $HOME and $PATH first");
          } },
        { name: "a question is answered", limit: 10000,
          run: () => { phases = []; Ai.send("What does the mock say?"); expect(Ai.busy, "busy while answering"); },
          done: () => !Ai.busy,
          check: () => {
              expect(Ai.error === "", "no error, got: " + Ai.error);
              expect(last().role === "assistant" && last().text === "Hello from mock.", "answer stored once, got: " + JSON.stringify(last()));
              expect(phases.includes("thinking") && phases.includes("writing"), "loading states shown, got " + phases);
              expect(Ai.phase === "", "phase clears");
              expect(Ai.messages.length === 2, "one question, one answer");
          } },
        { name: "Think harder asks the careful model, once", limit: 10000,
          run: () => { expect(Ai.canThink(Ai.messages.length - 1), "offered under an answer"); Ai.harder(); },
          done: () => !Ai.busy,
          check: () => {
              expect(last().deep === true && last().text === "Hello from mock.", "the careful answer is kept, got: " + JSON.stringify(last()));
              expect(Ai.messages.length === 2, "in place of the quick one, got " + Ai.messages.length);
              expect(!Ai.canThink(Ai.messages.length - 1), "not offered twice");
              expect(!Ai.deep, "the next question is back on the everyday model");
          } },
        { name: "a dropped answer is reported", limit: 10000,
          run: () => Ai.send("CUT this short"),
          done: () => !Ai.busy,
          check: () => {
              expect(/incomplete/.test(Ai.error), "says the answer is incomplete, got: " + Ai.error);
              expect(last().text === "The first half", "keeps what arrived, got: " + last().text);
          } },
        { name: "stop ends the answer", limit: 10000,
          run: () => Ai.send("STALL forever"),
          done: () => Ai.phase === "writing",
          check: () => {
              Ai.stop();
              console.warn("LUMEN_QA_STOPPED " + Date.now());
              expect(!Ai.busy && Ai.phase === "", "stop is immediate");
          } },
        { name: "stop stays stopped", limit: 1500,
          run: () => {}, done: () => false,
          check: () => {
              expect(!Ai.busy, "nothing restarts after stop");
              expect(Ai.error === "", "stop is not an error, got: " + Ai.error);
          } },
        { name: "no context unless asked", limit: 10000,
          run: () => { Ai.clear(); Ai.useSystem = false; Ai.useClipboard = false; Ai.useWindow = false; Ai.useProject = false; Ai.send("NOCONTEXT question"); },
          done: () => !Ai.busy,
          check: () => expect((Ai.messages[0]?.chips ?? []).length === 0, "no context chips, got " + Ai.messages[0]?.chips) },
        { name: "context when the chip is on", limit: 20000,
          run: () => { Ai.clear(); Ai.useSystem = true; phases = []; Ai.send("WITHCONTEXT question"); },
          done: () => !Ai.busy,
          check: () => {
              expect((Ai.messages[0]?.chips ?? []).includes("system"), "system chip shown, got " + Ai.messages[0]?.chips);
              expect(phases.includes("reading"), "reading state shown while collecting context");
              Ai.useSystem = false;
          } },
        { name: "Ollama stops", limit: 8000,
          run: () => { Quickshell.execDetached(["touch", Quickshell.env("LUMEN_QA_MOCK_DOWN")]); Ai.clear(); stopPoll.start(); },
          done: () => Ai.statusKnown && !Ai.status.ollama,
          check: () => { stopPoll.stop(); expect(!Ai.configured, "not ready once Ollama stops"); } },
        { name: "clear errors when not ready", limit: 4000,
          run: () => Ai.send("NOTREADY question"),
          done: () => Ai.messages.length > 0,
          check: () => {
              const offers = () => Ai.messages[Ai.messages.length - 1].card?.actions?.map(a => a.label) ?? [];
              expect(!Ai.busy && Ai.error === "", "nothing sent, no bare error");
              expect(offers().includes("Search the web"), "offers the web instead, got: " + offers());
              Persist.data.aiProvider = "off";
              Ai.send("OFF question");
              expect(offers().length === 2, "and a model, got: " + offers());
          } },
    ]

    Timer { id: stopPoll; interval: 300; repeat: true; onTriggered: Ai.refreshStatus() }
    Timer {
        id: ticker
        running: true; repeat: true; interval: 50
        onTriggered: {
            try {
                const s = qa.steps[qa.index];
                if (s && !s.done() && Date.now() - qa.stepStarted < s.limit) return;
                if (s) {
                    if (s.done() || s.limit <= 1500) s.check();
                    else qa.expect(false, s.name + ": timed out");
                    console.info("LUMEN_QA_STEP " + qa.index + " " + s.name);
                }
                qa.index++;
                if (qa.index >= qa.steps.length) { qa.finish(); return; }
                qa.stepStarted = Date.now();
                qa.steps[qa.index].run();
            } catch (e) { qa.expect(false, "step " + qa.index + " threw: " + e); qa.finish(); }
        }
    }
}

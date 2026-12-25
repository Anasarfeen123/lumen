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

pragma Singleton
// Quick translations for search ("tr good morning to tamil") and Halo ("how do you say
// thank you in Japanese"): Google Translate through translate-shell. The words are sent
// to Google, and only when you ask for a translation.
import QtQuick
import Quickshell
import qs.theme

Singleton {
    id: root
    readonly property var codes: ({ english: "en", hindi: "hi", tamil: "ta", telugu: "te", malayalam: "ml", kannada: "kn", bengali: "bn", marathi: "mr",
        gujarati: "gu", punjabi: "pa", urdu: "ur", odia: "or", sanskrit: "sa", nepali: "ne", french: "fr", german: "de", spanish: "es", italian: "it",
        portuguese: "pt", dutch: "nl", russian: "ru", ukrainian: "uk", polish: "pl", turkish: "tr", arabic: "ar", persian: "fa", hebrew: "he",
        japanese: "ja", korean: "ko", chinese: "zh-CN", thai: "th", vietnamese: "vi", indonesian: "id", greek: "el", swedish: "sv", latin: "la" })
    readonly property var languages: Object.keys(codes)
    // "good morning to tamil" → { text, language, code } (English when no language is named)
    function parse(t) {
        const m = new RegExp("^(.+?)\\s+(?:in|into|to)\\s+(" + languages.join("|") + ")$", "i").exec(t.trim());
        const text = (m ? m[1] : t).trim().replace(/^["“']|["”']$/g, ""), language = m ? m[2].toLowerCase() : "english";
        return text ? { text, language, code: codes[language], title: language.charAt(0).toUpperCase() + language.slice(1) } : null;
    }
    property string key: ""             // what `result` answers
    property string result: ""
    property string error: ""
    property var then: null
    function keyOf(p) { return p.code + ":" + p.text; }
    // callback(result, error), or read `result` once `key` matches
    function ask(p, callback) {
        const k = keyOf(p);
        then = callback ?? null;
        if (key === k && result !== "") { then?.(result, ""); then = null; return; }
        key = k; result = ""; error = "";
        run.start(["translate", p.text, p.code], k);
    }
    ToolsRequest {
        id: run
        helper: Theme.lumenRoot + "/scripts/lens.py"
        onAnswered: (value, token) => {
            if (token !== root.key) return;
            root.result = value.text ?? ""; root.error = value.error ?? "";
            const f = root.then; root.then = null;
            f?.(root.result, root.error);
        }
    }
    // while typing: only once you pause
    property var waiting: null
    function soon(p) { if (keyOf(p) === key) return; waiting = p; pause.restart(); }
    Timer { id: pause; interval: 700; onTriggered: if (root.waiting) root.ask(root.waiting) }
}

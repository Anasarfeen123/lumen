// The island's glance tier: small confirmations are an icon beside the clock,
// not a card; warnings, errors and notices stay cards. Run by test_qml_popup.py.
import QtQuick
import Quickshell
import qs.services
import qs.modules.island

Scope {
    property bool failed: false
    function expect(condition, label) {
        if (!condition) { failed = true; console.warn("LUMEN_QA_FAIL: " + label); }
    }
    function finish() {
        if (!ticker.running) return;
        ticker.running = false;
        console.warn(failed ? "LUMEN_QA_FAILURE" : "LUMEN_QA_SUCCESS");
        Qt.exit(failed ? 1 : 0);
    }
    Timer {
        id: ticker
        running: true; repeat: true; interval: 100
        property int step: 0
        onTriggered: {
            step++;
            try {
                // the first 6 s after a load are quiet by design; the singleton's
                // clock starts when it's first used, so use it now
                if (step === 1) console.info("island loaded " + Island.loadedAt);
                if (step === 66) {
                    Island.ready = true;
                    Island.system("wifi", "Wi-Fi on", "");
                    expect(Island.active === null, "a confirmation does not take the island over");
                    expect(Island.glance?.title === "Wi-Fi on", "it is a glance instead");
                    expect(Island.recent.some(e => e.title === "Wi-Fi on"), "the Now timeline keeps it");
                    Island.system("content_paste_go", "Clipboard sent", "Phone", "success");
                    expect(Island.glance?.title === "Clipboard sent", "a new glance replaces the old one");
                    Island.system("wifi_off", "Couldn't join Home", "Check the password", "error");
                    expect(Island.active?.data?.title === "Couldn't join Home", "an error is a card");
                    Island.dismiss();
                    Island.notice("event", "Standup", "In 10 min");
                    expect(Island.active?.data?.title === "Standup", "a notice is a card");
                    Island.dismiss();
                    for (const path of ["modules/island/content/Idle.qml", "modules/island/content/IdlePeek.qml", "modules/island/content/System.qml"]) {
                        const component = Qt.createComponent(path);
                        expect(component.status === Component.Ready, path + ": " + component.errorString());
                    }
                }
                if (step === 66 + 30) {
                    expect(Island.glance === null, "a glance goes away on its own");
                    finish();
                }
                if (step > 120) { expect(false, "overran"); finish(); }
            } catch (e) { expect(false, "step " + step + " threw: " + e); finish(); }
        }
    }
}

import QtQuick
import Quickshell
import qs.components
import qs.theme
import qs.services
import qs.modules.tools
import qs.modules.widgets
import qs.modules.sidebar
import qs.modules.settings
import qs.modules.ai
import qs.modules.bar

Scope {
    property bool failed: false
    function expect(condition, label) {
        if (!condition) { failed = true; console.warn("LUMEN_QA_FAIL: " + label); }
    }
    // Always end with a verdict and an exit code. An exception inside a step
    // must fail the check, not leave the timer ticking until the harness's
    // timeout hides what went wrong.
    function finish() {
        if (!ticker.running) return;
        ticker.running = false;
        console.warn(failed ? "LUMEN_QA_FAILURE" : "LUMEN_QA_SUCCESS");
        Qt.exit(failed ? 1 : 0);
    }
    FloatingWindow {
        id: host
        visible: true
        implicitWidth: 500; implicitHeight: 400
        LField { id: trigger; width: 100; placeholder: "Return focus" }
        LumenPopup {
            id: pop
            anchor.window: host
            contentWidth: 200; contentHeight: 100
            initialFocus: entry.input
            returnFocus: trigger.input
            LField { id: entry; width: 180; placeholder: "Popup input" }
        }
        LumenPopup {
            id: other
            anchor.window: host
            contentWidth: 100; contentHeight: 80
        }
    }
    Timer {
        id: ticker
        running: true; repeat: true; interval: 80
        property int step: 0
        onTriggered: {
            step++;
            console.info("LUMEN_QA_STEP " + step);
            try { run(step); } catch (e) { expect(false, "step " + step + " threw: " + e); finish(); }
            if (step > 30) { expect(false, "script overran its last step"); finish(); }
        }
        function run(step) {
            if (step === 1) pop.open();
            if (step === 2) pop.close(true);
            if (step === 3) pop.open();
            if (step === 6) {
                expect(pop.visible && pop.shown, "quick reopen stays mapped");
                expect(entry.input.focus, "initial focus enters the popup input");
                other.open();
                expect(!pop.shown && other.shown, "new surface dismisses the old one");
                expect(SurfaceState.active === other, "old close cannot release the new owner");
            }
            if (step === 9) {
                expect(!pop.visible, "dismissed popup finishes its animation");
                other.visible = false; // Native outside-click dismissal.
                expect(!other.shown && SurfaceState.active === null, "native dismissal resets state");
                Sidebar.show("controls");
                expect(Sidebar.open && SurfaceState.active === Sidebar, "sidebar claims focus ownership");
                pop.open();
                expect(!Sidebar.open, "opening a bar menu dismisses the sidebar");
            }
            if (step === 10) { trigger.input.focus = false; pop.close(true); other.open(); }
            if (step === 12) {
                expect(SurfaceState.active === other && !trigger.input.focus, "old Escape close cannot steal focus from the new surface");
                other.visible = false; pop.open(); pop.visible = false; pop.open();
            }
            if (step === 15) {
                expect(pop.shown && pop.visible, "reopen after native dismissal");
                Theme.tokens = Object.assign({}, Theme.tokens, { motion: { reduced: true } });
                pop.close();
            }
            if (step === 18) {
                expect(!pop.shown && !pop.visible, "reduced-motion close releases the window");
                for (const path of ["modules/ai/AiPanel.qml", "modules/bar/AppMenu.qml", "modules/bar/Tray.qml", "modules/bar/FolderPortals.qml", "modules/sidebar/ControlCenter.qml", "modules/settings/pages/UpdatesPage.qml", "modules/settings/pages/AppearancePage.qml", "modules/settings/pages/AiPage.qml", "modules/settings/pages/BarPage.qml", "modules/settings/pages/BackupPage.qml", "modules/settings/pages/PhonePage.qml", "modules/settings/pages/UpdatesPage.qml"]) {
                    const component = Qt.createComponent(path);
                    expect(component.status === Component.Ready, path + ": " + component.errorString());
                }
                finish();
            }
        }
    }
}

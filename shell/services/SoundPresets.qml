pragma Singleton
// Sound presets, one per output (Settings → Sound): your headphones can have more
// bass and the laptop its own tuning, and each comes back with its device.
// scripts/sound-preset.py puts PipeWire's own equaliser in front of that output and
// nothing runs while the current output has none.
import QtQuick
import Quickshell
import qs.theme
import qs.components

Singleton {
    id: root
    // (kept in step with PRESETS in scripts/sound-preset.py, tests/test_new_helpers.py checks)
    readonly property var options: [{ id: "off", label: "Plain" }, { id: "bass", label: "More bass" }, { id: "voice", label: "Clear voices" },
                                    { id: "warm", label: "Warm" }, { id: "speakers", label: "Laptop speakers" }]
    readonly property string output: Audio.sink?.name ?? ""
    readonly property string current: of(output)
    function of(name) { const p = (Persist.data.soundPresets ?? {})[name] ?? "off"; return options.some(o => o.id === p) ? p : "off"; }
    function label(id) { return options.find(o => o.id === id)?.label ?? ""; }
    function set(id) {
        if (!output) return;
        const all = Object.assign({}, Persist.data.soundPresets ?? {});
        if (id === "off") delete all[output]; else all[output] = id;
        Persist.data.soundPresets = all;
    }

    // one filter at a time, for the output in use; changing it starts it afresh
    readonly property string want: Persist.automates && Audio.ready && output !== "" && current !== "off" ? current + "|" + output : ""
    onWantChanged: { filter.wanted = false; settle.restart(); }
    Timer {
        id: settle
        interval: 400           // devices come and go in bursts when headphones connect
        onTriggered: {
            if (root.want === "") return;
            if (filter.running) { restart(); return; }
            const cut = root.want.indexOf("|");
            filter.command = [Theme.lumenRoot + "/scripts/sound-preset.py", "run", root.want.slice(0, cut), root.want.slice(cut + 1)];
            filter.wanted = true;
        }
    }
    SupervisedProcess { id: filter }
}

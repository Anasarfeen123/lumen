// System: what this computer is, how full its disks are, and the versions it
// runs. Live figures (CPU, memory, GPU) belong to Monitor. scripts/inspect.sh.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page

    property var info: ({ cpu: {}, system: {}, swap: {}, gpus: [], disks: [] })
    Process {
        running: true
        command: [Theme.lumenRoot + "/scripts/inspect.sh"]
        stdout: StdioCollector { onStreamFinished: { try { page.info = JSON.parse(text); } catch (e) {} } }
    }

    function gb(bytes) { return bytes >= 1e12 ? (bytes / 1e12).toFixed(1) + " TB" : (bytes / 1e9).toFixed(bytes >= 1e11 ? 0 : 1) + " GB"; }
    function dur(s) { const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
                      return d > 0 ? d + "d " + h + "h" : h > 0 ? h + "h " + m + "m" : m + "m"; }
    // "NVIDIA Corporation GA107M [GeForce RTX 3050 Mobile] (rev a1)" → "GeForce RTX 3050 Mobile"
    function gpu(g) {
        const n = g.name.replace(/^(NVIDIA Corporation|Advanced Micro Devices, Inc\. \[AMD\/ATI\]|Intel Corporation) /, "").replace(/ \(rev .*\)$/, "");
        const m = n.match(/\[(.+)\]/);
        const maker = g.vendor === "0x10de" ? "NVIDIA " : g.vendor === "0x1002" ? "AMD " : g.vendor === "0x8086" ? "Intel " : "";
        return maker + (m ? m[1] : n);
    }

    component Value: LText { property bool mono: false; color: Theme.textSecondary; font.features: { "tnum": 1 } }

    Group {
        SetRow {
            icon: "computer"
            title: page.info.system.host ?? ""
            description: page.info.system.os ? page.info.system.os + " · up " + page.dur(page.info.system.uptime ?? 0) : ""
            Button { text: "Open Monitor"; onActivated: Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen-monitor", "performance"]) }
        }
        SetRow {
            icon: "developer_board"
            title: "Processor"
            description: page.info.cpu.model ? page.info.cpu.model + " · " + page.info.cpu.cores + " cores" : ""
        }
        SetRow {
            icon: "memory_alt"
            title: "Memory"
            description: (page.info.mem?.total ?? 0) > 0 ? Math.round(page.info.mem.total / 1073741824) + " GB" + ((page.info.swap.total ?? 0) > 0 ? " · " + page.gb(page.info.swap.total) + " swap" : "") : ""
        }
        SetRow {
            visible: (page.info.gpus ?? []).length > 0
            icon: "speed"
            title: "Graphics"
            description: (page.info.gpus ?? []).map(g => page.gpu(g)).join("\n")
        }
        SetRow {
            visible: (UPower.displayDevice?.isLaptopBattery ?? false) && (UPower.displayDevice?.healthSupported ?? false)
            icon: "battery_full"
            title: "Battery health"
            Value { text: Math.round(UPower.displayDevice?.healthPercentage ?? 0) + "%" }
        }
    }

    Group {
        title: "Storage"
        visible: (page.info.disks ?? []).length > 0
        Repeater {
            // btrfs mounts several folders from one disk: say each disk once,
            // and leave out the small start-up partitions
            model: (page.info.disks ?? []).filter((d, i, all) => !d.mount.startsWith("/boot") && all.findIndex(o => o.source === d.source) === i)
            delegate: SetRow {
                required property var modelData
                icon: "hard_drive"
                title: modelData.mount === "/" ? "This computer" : modelData.mount
                description: page.gb(modelData.used) + " of " + page.gb(modelData.size) + " used"
                Rectangle {
                    width: 180; height: 6; radius: height / 2
                    color: Theme.withAlpha(Theme.text, 0.1)
                    readonly property real f: modelData.size > 0 ? modelData.used / modelData.size : 0
                    Rectangle { height: parent.height; radius: height / 2; width: parent.width * parent.f
                                color: parent.f > 0.9 ? Theme.error : parent.f > 0.75 ? Theme.warning : Theme.withAlpha(Theme.text, 0.5) }
                }
            }
        }
    }

    Group {
        title: "Versions"
        SetRow { minHeight: 44; title: "Linux"; Value { text: page.info.system.kernel ?? "" } }
        SetRow { minHeight: 44; title: "Hyprland"; Value { text: page.info.system.hyprland ?? "" } }
        SetRow { minHeight: 44; title: "Quickshell"; Value { text: page.info.system.quickshell ?? "" } }
    }

    Group {
        SetRow {
            icon: "waving_hand"
            title: "Welcome tour"
            Button { text: "Show"; onActivated: SettingsState.shellCall("welcome", "show") }
        }
    }
}

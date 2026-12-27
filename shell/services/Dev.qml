pragma Singleton
// Tools → Dev: what you have running for development, what it holds, and a way to stop it
// (scripts/dev-list.py). Looks only while the page is open.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property bool watching: DesktopTools.open && DesktopTools.page === "dev"
    property var servers: []            // [{ pid, born, name, dir, ports, open, mb, since, unit }]
    property var groups: []             // [{ name, tool, project, running, total, ports, mb }]
    property bool looked: false
    property var busy: ({})             // key → "stop" | "start" while it's happening
    property var stuck: ({})            // servers that didn't stop when asked
    readonly property int total: servers.concat(groups).reduce((n, x) => n + x.mb, 0)
    function keyOf(x) { return x.pid ? "s" + x.pid + "-" + x.born : x.tool + "/" + x.name; }
    function size(mb) { return mb >= 1000 ? (mb / 1024).toFixed(1) + " GB" : mb + " MB"; }
    function mark(name, key, value) { const m = Object.assign({}, root[name]); if (value) m[key] = value; else delete m[key]; root[name] = m; }

    function refresh() { if (!list.running) list.running = true; }
    Process {
        id: list
        command: [Theme.lumenRoot + "/scripts/dev-list.py", "overview"]
        stdout: StdioCollector { onStreamFinished: { try { const d = JSON.parse(text); root.servers = d.servers; root.groups = d.groups; root.looked = true; } catch (e) {} } }
    }
    Timer { interval: 4000; running: root.watching; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    function stop(s) { act(s, "stop", ["stop", String(s.pid), String(s.born)].concat(stuck[keyOf(s)] ? ["force"] : [])); }
    function toggle(g) { const what = g.running ? "stop" : "start"; act(g, what, ["group", what, g.tool, g.name]); }
    function act(x, what, args) {
        const key = keyOf(x);
        if (busy[key]) return;
        mark("busy", key, what);
        DesktopTools.message = "";
        job.createObject(root, { key, name: x.name, command: [Theme.lumenRoot + "/scripts/dev-list.py"].concat(args) }).running = true;
    }
    Component {
        id: job
        Process {
            id: one
            property string key
            property string name
            stdout: StdioCollector {
                onStreamFinished: {
                    let r = {}; try { r = JSON.parse(text); } catch (e) { r = { error: "It didn't work" }; }
                    root.mark("busy", one.key, ""); root.mark("stuck", one.key, !!r.stuck);
                    if (r.stuck) DesktopTools.message = one.name + " didn't stop when asked. Force it only if nothing in it still needs saving.";
                    else if (r.error) DesktopTools.message = one.name + ": " + r.error;
                    root.refresh();
                    one.destroy(1000);
                }
            }
        }
    }
}

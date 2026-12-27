// Dev: your servers and containers, most memory first. Stop is one click; a stopped
// container project can be started again here.
import QtQuick
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    property bool showStopped: false
    readonly property var resting: Dev.groups.filter(g => !g.running)
    readonly property var rows: Dev.servers.map(s => ({ head: "Servers", server: true, it: s }))
        .concat(Dev.groups.filter(g => g.running).map(g => ({ head: "Containers", server: false, it: g })))
        .concat(showStopped ? resting.map(g => ({ head: "Stopped", server: false, it: g })) : [])
    function ago(t) {
        const m = Math.max(0, Math.floor((Date.now() / 1000 - t) / 60));
        return m < 1 ? "just started" : m < 60 ? "for " + m + " min" : m < 1440 ? "for " + Math.floor(m / 60) + " h" : "for " + Math.floor(m / 1440) + (m < 2880 ? " day" : " days");
    }
    function portText(p) { return p.length ? p.slice(0, 4).map(x => ":" + x).join(" ") + (p.length > 4 ? " +" + (p.length - 4) : "") : ""; }

    Item {
        id: sum
        width: parent.width; height: 32
        visible: root.rows.length > 0 || root.resting.length > 0
        LText { anchors.verticalCenter: parent.verticalCenter; role: "body"; color: Theme.textSecondary; text: Dev.total > 0 ? Dev.size(Dev.total) + " of memory in use" : "Nothing is running" }
        ToolButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } height: 32; flat: true; visible: root.resting.length > 0
                     label: root.showStopped ? "Hide stopped" : root.resting.length + " stopped"; onClicked: root.showStopped = !root.showStopped }
    }

    ListView {
        id: list
        anchors { top: sum.bottom; topMargin: Theme.space.s3; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.rows.length
        delegate: Column {
            id: row
            required property int index
            readonly property var entry: root.rows[index] ?? ({ head: "", server: true, it: { name: "", ports: [], mb: 0 } })
            readonly property var it: entry.it
            readonly property bool runs: entry.server || it.running > 0
            readonly property string doing: Dev.busy[Dev.keyOf(it)] ?? ""
            width: list.width
            LText { visible: row.index === 0 || root.rows[row.index - 1]?.head !== row.entry.head
                    role: "caption"; color: Theme.textMuted; text: row.entry.head; topPadding: row.index ? Theme.space.s4 : 0; bottomPadding: Theme.space.s1 }
            Item {
                width: parent.width; height: 60
                LIcon { id: glyph; anchors.verticalCenter: parent.verticalCenter; icon: row.entry.server ? "terminal" : "deployed_code"; size: 22; color: row.runs ? Theme.textSecondary : Theme.textMuted }
                Column {
                    anchors { left: glyph.right; leftMargin: Theme.space.s3; right: mem.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    LText { width: parent.width; role: "bodyStrong"; elide: Text.ElideRight; textFormat: Text.PlainText; text: row.it.name; color: row.runs ? Theme.text : Theme.textSecondary }
                    LText {
                        width: parent.width; role: "caption"; color: Theme.textSecondary; elide: Text.ElideRight; textFormat: Text.PlainText
                        text: (row.entry.server
                            ? [root.portText(row.it.ports), root.ago(row.it.since), row.it.unit ? "starts by itself at login" : "", row.it.open ? "others on your network can reach it" : ""]
                            : [!row.runs ? "Stopped" : row.it.running === row.it.total ? row.it.total + (row.it.total === 1 ? " container" : " containers") : row.it.running + " of " + row.it.total + " containers", root.portText(row.it.ports)]
                        ).filter(x => x).join("  ·  ")
                    }
                }
                LText { id: mem; anchors { right: acts.left; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter } role: "bodyStrong"; color: Theme.textSecondary; text: row.runs ? Dev.size(row.it.mb) : "" }
                Row {
                    id: acts
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: Theme.space.s1
                    IconButton { anchors.verticalCenter: parent.verticalCenter; visible: row.entry.server && row.it.ports.length > 0; icon: "open_in_new"; Accessible.name: "Open " + row.it.name + " in the browser"
                                 onActivated: { DesktopTools.hide(); Qt.openUrlExternally("http://localhost:" + row.it.ports[0]); } }
                    ToolButton {
                        readonly property bool force: !!Dev.stuck[Dev.keyOf(row.it)]
                        width: 104
                        leftPadding: Math.max(Theme.space.s2, (width - contentItem.implicitWidth) / 2)
                        enabled: row.doing === ""
                        label: row.doing === "stop" ? "Stopping…" : row.doing === "start" ? "Starting…" : force ? "Force stop" : row.runs ? "Stop" : "Start"
                        Accessible.name: label + " " + row.it.name
                        onClicked: row.entry.server ? Dev.stop(row.it) : Dev.toggle(row.it)
                    }
                }
            }
        }
    }
    EmptyState { anchors.centerIn: parent; width: Math.min(360, parent.width); visible: Dev.looked && !root.rows.length && !root.resting.length; icon: "terminal"; title: "Nothing is running"; detail: "Dev servers and containers show up here" }
}

// Events & buses: what's on around campus (VTOP's events, through your
// AmazeCC API) and which bus stops where.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services

AppPage {
    id: page
    property var events: Study.events
    property var buses: []
    property string kind: ""
    property string query: ""
    property string when: ""                 // "" | week | month | free
    title: "Events & buses"
    Component.onCompleted: {
        Study.run(["events"], r => { if (r.ok) { page.events = r.events; Study.events = r.events; } });
        Study.run(["buses"], r => { if (r.ok) page.buses = r.buses; });
    }
    readonly property var kinds: [...new Set(events.map(e => e.type).filter(x => x))].slice(0, 6)

    Card {
        width: parent.width; title: "Events"; icon: "event"
        Column {
            width: parent.width; spacing: Theme.space.s3
            Row {
                spacing: Theme.space.s2
                bottomPadding: Theme.space.s2
                LField { width: 280; icon: "search"; placeholder: "Search events"; clearOnAccept: false; input.onTextEdited: page.query = text }
                LDropdown { width: 200; options: [{ id: "", label: "Every kind" }].concat(page.kinds.map(k => ({ id: k, label: k }))); current: page.kind; onPicked: id => page.kind = id }
                LDropdown { width: 150; options: [{ id: "", label: "Any time" }, { id: "week", label: "This week" }, { id: "month", label: "This month" }, { id: "free", label: "Free" }]
                            current: page.when; onPicked: id => page.when = id }
            }
            LText { visible: page.events.length === 0; color: Theme.textMuted; text: "No upcoming events (or the API couldn't be reached)." }
            Repeater {
                model: page.events.filter(e => {
                    const days = (new Date(e.date + "T12:00") - Date.now()) / 86400000, q = page.query.trim().toLowerCase();
                    return (!page.kind || e.type === page.kind) && (!q || (e.title + " " + e.where + " " + e.type).toLowerCase().includes(q))
                        && (page.when === "" || (page.when === "week" && days <= 7) || (page.when === "month" && days <= 31) || (page.when === "free" && (!e.price || /^(0|free)$/i.test(e.price))));
                }).slice(0, 40)
                Row {
                    required property var modelData
                    width: parent.width; spacing: Theme.space.s3
                    Column {
                        width: 58
                        LText { role: "caption"; color: Theme.textSecondary; text: Qt.formatDate(new Date(modelData.date + "T12:00"), "MMM") }
                        LText { role: "heading"; text: Qt.formatDate(new Date(modelData.date + "T12:00"), "d") }
                    }
                    Column {
                        width: parent.width - 58 - Theme.space.s3
                        LText { width: parent.width; wrapMode: Text.Wrap; role: "bodyStrong"; text: modelData.title }
                        LText { width: parent.width; elide: Text.ElideRight; role: "caption"; color: Theme.textMuted
                                text: [modelData.where, modelData.type, !modelData.price || /^(0|free)$/i.test(modelData.price) ? "free" : "₹" + modelData.price].filter(x => x).join(" · ") }
                    }
                }
            }
        }
    }

    Card {
        width: parent.width; title: "Buses"; icon: "directions_bus"
        Column {
            width: parent.width; spacing: Theme.space.s2
            LField { id: stop; width: 320; icon: "search"; placeholder: "A stop, e.g. Vadapalani"; clearOnAccept: false }
            Repeater {
                model: page.buses.filter(b => !stop.text.trim() || (b.route + " " + b.stops.join(" ")).toLowerCase().includes(stop.text.trim().toLowerCase())).slice(0, 20)
                Column {
                    required property var modelData
                    width: parent.width
                    LText { role: "bodyStrong"; text: modelData.route + (modelData.type ? " · " + modelData.type : "") }
                    LText { width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted; text: modelData.stops.join(" → ") }
                }
            }
        }
    }
}

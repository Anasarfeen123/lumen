// halo — Halo speaking up: what it has to say, and what you
// can do about it. Also the live view of a spoken question:
//   listening → "Listening…"
//   thinking  → what you said
//   writing   → the answer as it arrives, then the answer with Open in Halo
//   info: { key, icon, image?, title, text, tone, actions: [{ label, icon, run }], live? }
//   image: a picture (a chat's profile photo) shown round beside the title
import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    required property var info
    readonly property bool live: info.live === true
    readonly property var actions: live ? liveActions : (info.actions ?? [])
    readonly property var liveActions: Voice.listening ? [{ label: "Done talking", icon: "stop_circle", run: () => Voice.stopListening() },
                                                         { label: "Cancel", icon: "close", run: () => Voice.cancel() }]
                                     : Ai.busy ? [{ label: "Stop", icon: "stop", run: () => { Ai.stop(); Halo.session = false; } },
                                                  { label: "Open in Halo", icon: "open_in_full", run: () => Ai.show() }] : []
    readonly property string heading: !live ? (info.title ?? "")
        : Voice.listening ? (Voice.heardSpeech ? "Listening…" : "Listening — go ahead")
        : Voice.transcribing ? "Got it…"
        : Halo.heard ? "“" + Halo.heard + "”" : Halo.name
    readonly property string words: !live ? (info.text ?? "")
        : Voice.listening ? "I'll stop when you pause."
        : Ai.busy ? (Ai.streamText ? tail(Voice.speakable(Ai.streamText) || Ai.streamText) : (Ai.slow ? "Still thinking — the first answer takes a moment…" : "Thinking…"))
        : ""
    function tail(t) { return t.length > 260 ? "…" + t.slice(-260) : t; }
    readonly property color tone: info.tone === "concerned" ? Theme.warning : Theme.accent

    readonly property bool fits: !live
    implicitWidth: tile.width + Theme.space.s3 + Math.max(mTitle.implicitWidth + 2 + (pic.shown ? 28 : 0), mBody.implicitWidth + 2, acts.visible ? actsRow.wide : 0)
    implicitHeight: Math.max(tile.height, col.implicitHeight)

    // Clicking the card (not a button): an answer opens in Halo
    TapHandler { enabled: !!root.info.answer; onTapped: { Island.dismiss(); Ai.show(); } }

    // Words arrive just after the shape: a short rise and fade, again for each new card
    property real arrive: 1
    onInfoChanged: if (!root.live && !Theme.reducedMotion) { arrive = 0; arriveAnim.restart(); }
    NumberAnimation { id: arriveAnim; target: root; property: "arrive"; to: 1; duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
    Component.onCompleted: if (!root.live && !Theme.reducedMotion) { arrive = 0; arriveAnim.restart(); }

    Measure { id: mTitle; role: "heading"; of: root.heading }
    Measure { id: mBody; role: "body"; of: root.words }

    Rectangle {
        id: tile
        width: 40; height: 40; radius: Theme.radius.sm
        color: root.info.tone === "concerned" ? Theme.withAlpha(root.tone, 0.14) : Theme.withAlpha(Theme.text, 0.06)
        LIcon { anchors.centerIn: parent; icon: Voice.listening && root.live ? "mic" : root.info.icon ?? "auto_awesome"; size: 22; fill: 1
                color: root.live || root.info.tone === "concerned" ? root.tone : Theme.text }
    }

    Column {
        id: col
        anchors { left: tile.right; leftMargin: Theme.space.s3; right: parent.right; top: parent.top; topMargin: Math.max(0, (tile.height - implicitHeight) / 2) }
        spacing: 2
        opacity: root.arrive
        transform: Translate { y: (1 - root.arrive) * 6 }
        Row {
            spacing: 6
            width: parent.width
            ClippingRectangle {
                id: pic
                readonly property bool shown: !root.live && (root.info.image ?? "") !== "" && picImg.status === Image.Ready
                visible: shown
                width: 22; height: 22; radius: height / 2; color: "transparent"
                anchors.verticalCenter: parent.verticalCenter
                Image { id: picImg; anchors.fill: parent; source: root.live ? "" : (root.info.image ?? ""); sourceSize: Qt.size(44, 44); fillMode: Image.PreserveAspectCrop; asynchronous: true }
            }
            LText {
                id: title
                width: parent.width - (pic.shown ? 28 : 0)
                role: "heading"; text: root.heading; textFormat: Text.PlainText
                elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap
            }
        }
        LText {
            id: body
            visible: text !== ""
            width: parent.width
            role: "body"; color: Theme.textSecondary; textFormat: Text.PlainText
            text: root.words
            wrapMode: Text.Wrap; maximumLineCount: root.live ? 5 : 4; elide: Text.ElideRight
        }
        Item { width: 1; height: root.actions.length ? 6 : 0 }
        Flow {
            id: acts
            visible: root.actions.length > 0
            width: parent.width
            spacing: Theme.space.s2
            Repeater {
                id: actsRow
                // what they'd need on one line (a Flow's own implicit width follows its width)
                readonly property real wide: { let w = 0; for (let i = 0; i < count; i++) w += (itemAt(i)?.width ?? 0) + (i ? Theme.space.s2 : 0); return w; }
                model: root.actions
                CardButton {
                    required property var modelData
                    required property int index
                    icon: modelData.icon ?? ""; label: modelData.label ?? ""; primary: index === 0; tone: root.tone
                    onClicked: { const a = modelData; if (!root.live) Island.dismiss(); a.run?.(); }
                }
            }
        }
    }
}

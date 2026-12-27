// Lumen Halo (Super+Shift+Space): drops from under the island.
//   header        Halo · where answers come from (click to switch the model)
//   empty state   a greeting and six skills to start from
//   transcript    Markdown answers, streamed, as plain text on the panel; the last one shows
//                 Copy · Read aloud · Insert · Save to notes · Try again, older ones when pointed at;
//                 code blocks: Copy · Run (asks first; risky commands say so)
//   context       Selection · Clipboard · Screen · Window · System · Project
//   prompt        "/" lists skills (↑/↓, Tab or Enter picks) · ↑ recalls what you asked
// The halo — a slow ring of light around the panel — turns while Halo works.
//   Enter sends · Shift+Enter new line · Esc closes · Ctrl+L new chat · Ctrl+R retry
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import QtQuick.Controls.Basic as QQC
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services
import "markdown.js" as Md

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    // Colours for answers (solid: Qt rich text ignores alpha in CSS colours)
    readonly property var mdColors: ({
        accent: Theme.accent.toString(), muted: Theme.textMuted.toString(), mono: Theme.fontMono,
        codeBg: Qt.tint(Theme.surfaceElevated, Theme.withAlpha(Theme.text, 0.10)).toString(),
        blockBg: Qt.tint(Theme.surface, Theme.withAlpha(Theme.bg, 0.55)).toString()
    })

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool isFocused: Quickshell.screens.length <= 1
                                      || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? "")
    readonly property bool showing: Ai.open && isFocused

    visible: panel.retained
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-ai"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    // Everywhere takes clicks from the moment it appears (no mask), nothing while it leaves.
    mask: showing ? null : nothing
    Region { id: nothing }

    property bool attaching: false          // the + in the prompt box: what Halo may look at

    onShowingChanged: {
        if (!showing) { modelMenu.open = false; attaching = false; return; }
        Qt.callLater(() => { if (win.showing) prompt.forceActiveFocus(Qt.PopupFocusReason); });
        if (!Voice.canListen) Voice.refresh();    // whisper.cpp may have been set up since
    }

    function dismiss() {
        if (modelMenu.open) modelMenu.open = false;
        else if (Voice.listening) Voice.cancel();
        else if (Voice.speaking) Voice.stop();
        else if (Ai.busy) Ai.stop();
        else Ai.open = false; // Keep an unsent draft when dismissing the panel.
    }

    // Click outside the panel closes it
    Connections { target: Ai; function onPickModel() { modelMenu.open = !modelMenu.open; } }
    MouseArea { id: catcher; anchors.fill: parent; onClicked: { modelMenu.open = false; Ai.open = false; } }

    readonly property int ringW: 2
    readonly property real panelRadius: Theme.radius.lg

    // ── The halo: a ring of light around the panel ─────────────────────────
    // A rotating two-tone gradient, clipped to a rounded rect a little larger
    // than the panel; a blurred copy behind it is the glow. Resting: a faint
    // static rim. Working: it turns and brightens.
    Item {
        id: halo
        x: panel.x - win.ringW; y: panel.y - win.ringW
        width: panel.width + win.ringW * 2; height: panel.height + win.ringW * 2
        opacity: panel.opacity * (Ai.busy ? 1 : 0)
        scale: panel.scale
        transformOrigin: Item.Top
        Behavior on opacity { NumberAnimation { duration: Theme.motion.large } }

        component Sweep: ClippingRectangle {
            anchors.fill: parent
            radius: win.panelRadius + win.ringW
            color: "transparent"
            Rectangle {
                id: sweep
                anchors.centerIn: parent
                width: Math.hypot(parent.width, parent.height); height: width
                rotation: spin.angle
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.withAlpha(Theme.accent, 0.0) }
                    GradientStop { position: 0.3; color: Theme.accent }
                    GradientStop { position: 0.5; color: Theme.withAlpha(Theme.accentHover, 0.15) }
                    GradientStop { position: 0.7; color: Qt.tint(Theme.accent, Theme.withAlpha("#ffffff", 0.35)) }
                    GradientStop { position: 1.0; color: Theme.withAlpha(Theme.accent, 0.0) }
                }
            }
        }
        QtObject {
            id: spin
            property real angle: 0
            NumberAnimation on angle { from: 0; to: 360; duration: 4800; loops: Animation.Infinite; running: win.showing && Ai.busy && !Theme.reducedMotion }
        }
        // Glow: an accent frame blurred ONCE (its source never changes), that
        // only breathes through its opacity — compositing, not re-blurring.
        // (A blurred copy of the turning gradient re-rendered the blur every
        // frame and cost a large share of a core on the iGPU.)
        Rectangle {
            id: glow
            anchors.fill: parent
            anchors.margins: -6
            radius: win.panelRadius + 8
            color: "transparent"
            border.width: 7
            border.color: Theme.accent
            layer.enabled: true
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 32 }
            opacity: Ai.busy ? 0.42 : 0.18
            SequentialAnimation on opacity {
                running: win.visible && Ai.busy && !Theme.reducedMotion
                loops: Animation.Infinite
                alwaysRunToEnd: true
                NumberAnimation { to: 0.55; duration: 1400; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.3; duration: 1400; easing.type: Easing.InOutSine }
            }
        }
        // Rim: a thin turning light (no blur)
        Sweep {}
    }

    MotionSurface {
        id: panel
        shown: win.showing
        motionStyle: "sheet"
        offsetY: 0
        Keys.onEscapePressed: win.dismiss()
        level: "panel"
        // ── Arriving and leaving: the panel grows out of the island ──
        // It starts as the island's own pill, then stretches down and out on a
        // spring (a touch past full size); the words fade in once there's room.
        // Leaving, it pulls back up into the island and is gone.
        readonly property real fullW: Math.max(1, Math.min(760, win.width - Theme.edgeGap * 2))
        property real fullH: Math.min(content.implicitHeight + Theme.space.s4 * 2, win.height * 0.82)
        readonly property real startW: Math.max(120, Island.shapeWidth)
        readonly property real startH: Theme.island.height
        readonly property real startY: Island.shapeY
        readonly property real targetY: Theme.edgeGap + Theme.barHeight + Theme.space.s3
        readonly property real grow: progress
        readonly property real g: Math.max(0, grow)
        radius: Math.min(height / 2, win.panelRadius + (1 - Math.min(1, g)) * 20)
        width: startW + (fullW - startW) * g
        height: Math.max(startH, startH + (fullH - startH) * g)
        x: (win.width - width) / 2
        y: startY + (targetY - startY) * Math.min(1, g)
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.withAlpha(Theme.bg, 0.55) }
        MouseArea { anchors.fill: parent; onClicked: modelMenu.open = false }   // swallow clicks so they don't reach the catcher
        // Drop files on Halo to ask about them (up to 5)
        DropArea {
            id: drop
            anchors.fill: parent
            keys: ["text/uri-list"]
            onDropped: d => {
                const paths = (d.urls ?? []).map(u => decodeURIComponent(String(u).replace(/^file:\/\//, ""))).filter(p => p.startsWith("/"));
                for (const p of paths) if (!Ai.files.includes(p) && Ai.files.length < 5) Ai.files = Ai.files.concat([p]);
                d.accept();
                prompt.forceActiveFocus();
            }
        }
        Rectangle {
            anchors.fill: parent; anchors.margins: 6; z: 50
            radius: win.panelRadius - 6
            visible: opacity > 0.01
            opacity: drop.containsDrag ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
            color: Theme.withAlpha(Theme.accent, 0.10)
            border.width: 2; border.color: Theme.withAlpha(Theme.accent, 0.6)
            Column {
                anchors.centerIn: parent
                spacing: Theme.space.s2
                LText { anchors.horizontalCenter: parent.horizontalCenter; role: "bodyStrong"; text: "Drop to ask " + Halo.name + " about it" }
                LText { anchors.horizontalCenter: parent.horizontalCenter; role: "caption"; color: Theme.textMuted; text: "PDFs, documents, code, pictures — up to 5" }
            }
        }

        // keeps the words inside the glass while it grows and shrinks
        Item { id: clipper; anchors.fill: parent; anchors.margins: 1; clip: panel.g < 0.999 }
        Column {
            id: content
            enabled: win.showing
            parent: clipper
            // laid out at full width from the start (no reflowing while it grows)
            x: (clipper.width - width) / 2; y: Theme.space.s4 - 1
            width: panel.fullW - Theme.space.s4 * 2
            spacing: Theme.space.s3
            // the words arrive once there's room, rising a little
            opacity: win.showing ? Math.max(0, Math.min(1, (panel.g - 0.55) / 0.4)) : Math.max(0, (panel.g - 0.75) / 0.25)
            transform: Translate { y: (1 - Math.min(1, panel.g)) * -14 }

            // ── Header ──
            Item {
                width: parent.width; height: 30
                Row {
                    spacing: Theme.space.s2
                    anchors.verticalCenter: parent.verticalCenter
                    LText { role: "heading"; text: Halo.name; anchors.verticalCenter: parent.verticalCenter }
                    // Model: click to switch
                    HoverTarget {
                        id: modelChip
                        visible: Ai.provider !== "off"
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24; width: modelRow.implicitWidth + 18
                        activeFocusOnTab: true
                        Accessible.role: Accessible.ButtonMenu
                        Accessible.name: "Answers from " + modelLabel.text
                        Keys.onReturnPressed: clicked(null)
                        Keys.onSpacePressed: clicked(null)
                        onClicked: modelMenu.open = !modelMenu.open
                        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.withAlpha(Theme.text, modelMenu.open ? 0.12 : 0.06); border.width: 1; border.color: modelChip.activeFocus ? Theme.accent : Theme.border }
                        Row {
                            id: modelRow
                            anchors.centerIn: parent
                            spacing: 4
                            LIcon { icon: Ai.local ? "shield_lock" : Ai.smart ? "alt_route" : "cloud"; size: 14; fill: 1; color: Theme.textMuted; anchors.verticalCenter: parent.verticalCenter }
                            LText { id: modelLabel; role: "caption"; color: Theme.textSecondary; text: Ai.smart ? "Smart" + (Ai.routed ? " · " + Ai.routed.label : "") : Ai.provider === "ollama" ? (Ai.modelName(Ai.model) || "On this computer") : Ai.local ? "On this computer" : Ai.providerLabel; anchors.verticalCenter: parent.verticalCenter }
                            LIcon { icon: "expand_more"; size: 14; color: Theme.textMuted; anchors.verticalCenter: parent.verticalCenter; rotation: modelMenu.open ? 180 : 0
                                    Behavior on rotation { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.OutCubic } } }
                        }
                    }
                }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    HeadButton { visible: Ai.messages.length > 0; icon: "add_comment"; onClicked: Ai.clear() }
                    HeadButton { icon: "settings"; onClicked: { Ai.open = false; SettingsState.launch("ai"); } }
                    HeadButton { icon: "close"; onClicked: Ai.open = false }
                }
            }

            // ── Not set up ──
            Item {
                visible: !Ai.configured && Ai.messages.length === 0
                width: parent.width
                height: setupCol.implicitHeight + Theme.space.s2
                Column {
                    id: setupCol
                    width: parent.width
                    spacing: Theme.space.s2
                    LText { role: "bodyStrong"
                            text: Ai.provider === "off" ? "Choose where Halo's answers come from"
                                : Ai.provider === "ollama" ? (Ai.status.ollama ? "No local model yet" : "Ollama isn't running")
                                : "Add your " + Ai.providerLabel + " key" }
                    LText { width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary
                            text: Ai.localReady ? Ai.textModel.replace(/:latest$/, "") + " is already on this computer. What you ask stays here."
                                : Ai.provider === "ollama" ? (Ai.status.ollama ? "Gemma 3 4B is a good start, and it can read your screen."
                                                                               : "Start it with “systemctl start ollama”, or pick Claude instead.")
                                : "A model on this computer keeps everything here; a cloud one needs your own key." }
                    Row {
                        spacing: Theme.space.s2
                        PillButton { visible: Ai.localReady; primary: true; text: "Use it"; onClicked: Ai.setModel("ollama", "auto") }
                        PillButton { primary: !Ai.localReady; text: Ai.localReady ? "Other models" : "Set up"; onClicked: { Ai.open = false; SettingsState.launch("ai-models"); } }
                        PillButton { visible: Ai.provider === "ollama"; text: "Check again"; onClicked: Ai.refreshStatus() }
                    }
                }
            }

            // ── Empty state: a greeting and where to start ──
            Column {
                visible: Ai.messages.length === 0 && !Ai.busy
                width: parent.width
                spacing: Theme.space.s3
                topPadding: Theme.space.s2
                LText {
                    width: parent.width; wrapMode: Text.Wrap
                    font.pixelSize: Theme.size.title; font.weight: Font.DemiBold
                    text: Halo.greeting().replace(/[.!]$/, "")
                }
                // Where to start: about what you've selected, else about your day
                Grid {
                    width: parent.width
                    columns: 2
                    columnSpacing: Theme.space.s2
                    readonly property bool late: new Date().getHours() >= 17
                    readonly property var skills: (Ai.selection ? ["explain", "summarize", "fix", "translate"] : [Ai.vision ? "screen" : "", Ai.projectDir ? "commit" : ""])
                        .filter(x => x && Ai.configured).map(x => Ai.skills.find(s => s.id === x)).filter(x => x)
                        .map(x => ({ icon: x.icon, label: Ai.selection ? x.label + " the selection" : x.id === "screen" ? "What's on my screen?" : x.label, q: "/" + x.id }))
                    Repeater {
                        model: Ai.selection && Ai.configured
                            ? parent.skills.map(k => k.q === "/fix" ? Object.assign(k, { label: "Fix the writing" }) : k)
                            : [{ icon: "inbox", label: "What did I miss?", q: "what did I miss" },
                               { icon: parent.late ? "nights_stay" : "wb_sunny", label: parent.late ? "Wrap up my day" : "Brief me", q: parent.late ? "wrap up my day" : "brief me" },
                               { icon: "stethoscope", label: "How's my computer?", q: "how's my computer" }]
                              .concat(parent.skills)
                              .concat(HaloCollege.on && Amazecc.next ? [{ icon: "school", label: "Next class", q: "what's my next class" }] : [])
                              .concat(Halo.reminders.length ? [{ icon: "alarm", label: Halo.reminders.length === 1 ? "1 reminder" : Halo.reminders.length + " reminders", reminders: true }] : [])
                        delegate: HoverTarget {
                            id: start
                            required property var modelData
                            width: (parent.width - Theme.space.s2) / 2; height: 40
                            radius: Theme.radius.sm
                            activeFocusOnTab: true
                            highlighted: activeFocus
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.label
                            function go() {
                                if (modelData.reminders) Ai.note({ icon: "alarm", title: "Your reminders", text: Halo.reminders.map(r => "• " + Halo.whenText(r.at) + " — " + r.text).join("\n") });
                                else Ai.send(modelData.q);
                            }
                            onClicked: go()
                            Keys.onReturnPressed: go()
                            Keys.onEnterPressed: go()
                            Keys.onSpacePressed: go()
                            LIcon { id: startIco; x: Theme.space.s2; anchors.verticalCenter: parent.verticalCenter; icon: start.modelData.icon; size: 18; color: Theme.textSecondary }
                            LText { anchors { left: startIco.right; leftMargin: Theme.space.s3; right: parent.right; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideRight; text: start.modelData.label }
                        }
                    }
                }
                // What Halo noticed lately (what you missed, things held while you were busy)
                Column {
                    readonly property var recent: Halo.log.filter(c => Date.now() - (c.time ?? 0) < 6 * 3600000 && c.key !== "live" && c.key !== "act").slice(-3).reverse()
                    visible: recent.length > 0
                    width: parent.width
                    spacing: 6
                    LText { role: "caption"; color: Theme.textMuted; text: "Lately" }
                    Repeater {
                        model: parent.recent
                        delegate: Rectangle {
                            id: noticed
                            required property var modelData
                            width: parent.width
                            height: nCol.implicitHeight + Theme.space.s3 * 2
                            color: "transparent"
                            LIcon { id: nIco; x: Theme.space.s3; y: Theme.space.s3 + 1; icon: noticed.modelData.icon ?? "auto_awesome"; size: 18; fill: 1
                                    color: noticed.modelData.tone === "concerned" ? Theme.warning : Theme.textSecondary }
                            Column {
                                id: nCol
                                anchors { left: nIco.right; leftMargin: Theme.space.s3; right: parent.right; rightMargin: Theme.space.s3; top: parent.top; topMargin: Theme.space.s3 }
                                spacing: 4
                                Row {
                                    width: parent.width
                                    LText { role: "bodyStrong"; text: noticed.modelData.title ?? ""; elide: Text.ElideRight; width: parent.width - when.width - forget.width; textFormat: Text.PlainText }
                                    LText { id: when; role: "caption"; color: Theme.textMuted; text: win.ago(Math.round((noticed.modelData.time ?? Date.now()) / 1000)); anchors.verticalCenter: parent.verticalCenter }
                                    HoverTarget { id: forget; width: 28; height: 28; anchors.verticalCenter: parent.verticalCenter; onClicked: Halo.forget(noticed.modelData.key)
                                                  LIcon { anchors.centerIn: parent; icon: "close"; size: 13; color: Theme.textMuted } }
                                }
                                LText { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textSecondary
                                        text: noticed.modelData.text ?? ""; maximumLineCount: 3; elide: Text.ElideRight; textFormat: Text.PlainText }
                                Flow {
                                    visible: (noticed.modelData.actions ?? []).length > 0
                                    width: parent.width; spacing: 4
                                    Repeater {
                                        model: (noticed.modelData.actions ?? []).filter(a => a)
                                        delegate: ActionPill { required property var modelData; outlined: true; icon: modelData.icon ?? ""; text: modelData.label
                                                               onClicked: { const key = noticed.modelData.key; modelData.run?.(); Halo.forget(key); } }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Transcript ──
            ListView {
                id: transcript
                visible: Ai.messages.length > 0
                width: parent.width
                // what the rest leaves (the skills list and attachments push it, never the panel's edge)
                readonly property real others: {
                    let h = 0;
                    for (const c of content.children) if (c !== transcript && c.visible && c.height > 0) h += c.height + content.spacing;
                    return h;
                }
                height: Math.min(contentHeight, Math.max(80, win.height * 0.82 - Theme.space.s4 * 2 - others))
                // grows smoothly, and the panel with it (so the prompt is never cut off on the way)
                Behavior on height { enabled: panel.grow >= 1 && !palette.visible && !Theme.reducedMotion
                                     NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }
                clip: true
                spacing: Theme.space.s4
                cacheBuffer: 6000                 // built ahead, so its length is known and the end is really the end
                model: Ai.messages
                boundsBehavior: Flickable.StopAtBounds
                property bool stick: true         // at the end, and staying there until you scroll up
                onCountChanged: { stick = true; Qt.callLater(glideToEnd); }
                onMovementEnded: stick = atYEnd
                // Follow the answer as it grows — gliding, never jumping (once per batch, not per token)
                Connections { target: Ai; function onStreamTextChanged() { if (transcript.stick && !transcript.moving) transcript.glideToEnd(); } }
                function glideToEnd() {
                    const to = Math.max(originY, originY + contentHeight - height);
                    if (Theme.reducedMotion) { positionViewAtEnd(); return; }
                    if (Math.abs(to - contentY) < 1) return;
                    glide.to = to;
                    glide.restart();
                }
                // (the list only knows its real length once it's there: settle on it at the end)
                NumberAnimation { id: glide; target: transcript; property: "contentY"; duration: 340; easing.type: Easing.OutCubic
                                  onFinished: if (transcript.stick) transcript.positionViewAtEnd() }
                onMovingChanged: if (moving) glide.stop()
                // an answer that shrinks when its Markdown settles: don't stay past the end
                onContentHeightChanged: if (!moving && stick) glideToEnd(); else if (!moving && contentY > originY + Math.max(0, contentHeight - height) + 1) glideToEnd()
                onHeightChanged: if (!moving && stick) { glide.stop(); Qt.callLater(positionViewAtEnd); } else if (!moving && contentY > originY + Math.max(0, contentHeight - height) + 1) glideToEnd()
                QQC.ScrollBar.vertical: QQC.ScrollBar { policy: transcript.contentHeight > transcript.height ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }
                // Scrolled up while it writes: a way back to the latest
                HoverTarget {
                    parent: transcript
                    z: 10
                    readonly property bool want: !transcript.stick && !transcript.atYEnd && transcript.contentHeight > transcript.height + 40
                    opacity: want ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                    width: jumpRow.implicitWidth + 22; height: 28
                    onClicked: { transcript.stick = true; transcript.glideToEnd(); }
                    Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: Theme.surfaceElevated; border.width: 1; border.color: Theme.border }
                    Row { id: jumpRow; anchors.centerIn: parent; spacing: 4
                          LIcon { icon: "arrow_downward"; size: 14; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                          LText { role: "caption"; text: Ai.busy ? "Latest" : "Jump to the end"; anchors.verticalCenter: parent.verticalCenter } }
                }
                delegate: Item {
                    id: msg
                    required property var modelData
                    required property int index
                    readonly property bool mine: modelData.role === "user"
                    readonly property bool last: index === Ai.messages.length - 1
                    // The answer being written: cheap plain text from Ai.streamText,
                    // Markdown once it's done (re-parsing Markdown per token was the lag)
                    readonly property bool live: last && !mine && Ai.busy
                    readonly property var blocks: mine || live ? [] : Ai.codeBlocks(modelData.text)
                    width: transcript.width
                    height: modelData.hidden ? 0 : mine ? userBubble.height : answerCol.height
                    visible: !modelData.hidden
                    // Arrives with a small rise and fade (only when it's new)
                    //   yours slides in from the right; Halo's rises and settles from a touch smaller
                    opacity: 0
                    transform: [
                        Translate { id: rise; y: msg.mine ? 4 : 12; x: msg.mine ? 22 : 0 },
                        Scale { id: settle; origin.x: msg.mine ? msg.width : 0; origin.y: 0; xScale: msg.mine ? 1 : 0.97; yScale: xScale }
                    ]
                    Component.onCompleted: if (Theme.reducedMotion || index < Ai.messages.length - 2) { opacity = 1; rise.y = 0; rise.x = 0; settle.xScale = 1; } else enter.start()
                    ParallelAnimation {
                        id: enter
                        NumberAnimation { target: msg; property: "opacity"; to: 1; duration: Theme.motion.normal }
                        NumberAnimation { target: rise; property: "y"; to: 0; duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
                        NumberAnimation { target: rise; property: "x"; to: 0; duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
                        NumberAnimation { target: settle; property: "xScale"; to: 1; duration: Theme.motion.large; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                    }

                    // You: hover for Edit (back into the prompt) and Copy
                    HoverHandler { id: msgHover }
                    Row {
                        visible: msg.mine && msgHover.hovered && !Ai.busy
                        anchors { right: userBubble.left; rightMargin: 4; verticalCenter: userBubble.verticalCenter }
                        spacing: 2
                        HeadButton { icon: "edit"; onClicked: { prompt.text = msg.modelData.shown ?? msg.modelData.text; prompt.cursorPosition = prompt.length; prompt.forceActiveFocus(); } }
                        HeadButton { icon: "content_copy"; onClicked: Ai.copy(msg.modelData.shown ?? msg.modelData.text) }
                    }
                    Rectangle {
                        id: userBubble
                        visible: msg.mine
                        anchors.right: parent.right
                        width: Math.min(parent.width * 0.8, Math.max(userText.implicitWidth, chipsRow.implicitWidth, (msg.modelData.fileNames ?? []).length ? 260 : 0) + Theme.space.s3 * 2)
                        height: userCol.implicitHeight + Theme.space.s3 * 2
                        radius: Theme.radius.md
                        color: Theme.withAlpha(Theme.accent, 0.16)
                        Column {
                            id: userCol
                            x: Theme.space.s3; y: Theme.space.s3
                            width: parent.width - Theme.space.s3 * 2
                            spacing: 6
                            ClippingRectangle {
                                visible: !!msg.modelData.image
                                width: 160; height: 90; radius: Theme.radius.sm
                                Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; source: msg.modelData.image ? "file://" + msg.modelData.image : ""; sourceSize.width: 320 }
                            }
                            LText { id: userText; width: Math.min(implicitWidth, transcript.width * 0.8 - Theme.space.s3 * 2); wrapMode: Text.Wrap
                                    text: msg.modelData.shown ?? msg.modelData.text }
                            // Attached files, by name
                            Repeater {
                                model: msg.modelData.fileNames ?? []
                                delegate: Row {
                                    required property string modelData
                                    spacing: 4
                                    LIcon { icon: win.fileIcon(modelData); size: 12; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                    LText { role: "caption"; color: Theme.textSecondary; text: modelData; elide: Text.ElideMiddle
                                            width: Math.min(implicitWidth, transcript.width * 0.8 - Theme.space.s3 * 2 - 16); anchors.verticalCenter: parent.verticalCenter }
                                }
                            }
                            Row {
                                id: chipsRow
                                visible: (msg.modelData.chips ?? []).length > 0
                                spacing: 4
                                Repeater {
                                    model: msg.modelData.chips ?? []
                                    delegate: Rectangle {
                                        required property string modelData
                                        height: 18; width: chipLbl.implicitWidth + chipIco.width + 14; radius: height / 2
                                        color: Theme.withAlpha(Theme.text, 0.08)
                                        Row { anchors.centerIn: parent; spacing: 3
                                              LIcon { id: chipIco; icon: win.ctxIcon(modelData); size: 11; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                              LText { id: chipLbl; role: "caption"; color: Theme.textSecondary; text: win.ctxLabel(modelData); anchors.verticalCenter: parent.verticalCenter } }
                                    }
                                }
                            }
                        }
                    }

                    // Halo
                    Column {
                        id: answerCol
                        visible: !msg.mine
                        width: parent.width
                        spacing: Theme.space.s2
                        Rectangle {
                            visible: !msg.modelData.renames && msg.modelData.kind !== "wa" && msg.modelData.kind !== "act" && msg.modelData.kind !== "term"
                            width: parent.width
                            color: "transparent"
                            readonly property Item shown: waiting.visible ? waiting : msg.live ? liveAnswer : answer
                            height: visible ? shown.implicitHeight : 0
                            Behavior on height { enabled: msg.live; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }
                            // The finished answer: text, with code blocks as cards (Copy / Run)
                            Column {
                                id: answer
                                width: parent.width
                                spacing: 8
                                visible: !msg.live && msg.modelData.text !== ""
                                Repeater {
                                    model: msg.live || msg.mine ? [] : Md.segments(msg.modelData.text)
                                    delegate: Loader {
                                        id: seg
                                        required property var modelData
                                        width: answer.width
                                        sourceComponent: modelData.code ? codeSeg : textSeg
                                        Component {
                                            id: textSeg
                                            TextEdit {
                                                readOnly: true
                                                selectByMouse: true
                                                wrapMode: Text.Wrap
                                                textFormat: TextEdit.RichText
                                                width: seg.width
                                                text: Md.toHtml(seg.modelData.text.replace(/^\n+|\n+$/g, ""), win.mdColors)
                                                onLinkActivated: link => Ai.openLink(link)
                                                color: Theme.text
                                                selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                                                font.family: Theme.fontUi
                                                font.pixelSize: Theme.size.body
                                            }
                                        }
                                        Component { id: codeSeg; CodeActions { width: seg.width; block: ({ lang: seg.modelData.lang, code: seg.modelData.text }) } }
                                    }
                                }
                            }
                            // While it's being written: plain text and a soft cursor
                            Text {
                                id: liveAnswer
                                visible: msg.live && Ai.streamText !== ""
                                width: parent.width
                                wrapMode: Text.Wrap
                                textFormat: Text.RichText
                                text: msg.live ? Md.toHtml(HaloSense.clean(Ai.streamText), win.mdColors) + '<span style="color:' + win.mdColors.accent + ';">▍</span>' : ""
                                color: Theme.text
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.size.body
                            }
                            // Before the first words: what Halo is doing, over three shimmering
                            // lines where the answer will appear
                            Column {
                                id: waiting
                                visible: msg.live ? Ai.streamText === "" : msg.modelData.text === ""
                                width: parent.width
                                spacing: 8
                                Row {
                                    spacing: Theme.space.s2
                                    LIcon { icon: "progress_activity"; size: 16; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter
                                            RotationAnimation on rotation { running: waiting.visible && !Theme.reducedMotion; from: 0; to: 360; duration: 1000; loops: Animation.Infinite } }
                                    LText {
                                        role: "caption"; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter
                                        text: Ai.phase === "searching" ? "Looking it up…" : Ai.phase === "opening" ? "Looking through your notes…"
                                            : Ai.phase === "reading" ? "Reading what you attached…"
                                            : Ai.phase === "looking" ? "Looking at your screen…"
                                            : msg.modelData.deep ? "Thinking harder — up to a minute, longer on battery…"
                                            : Ai.slow ? (Ai.local ? "Still working — the first answer loads the model (images take longer on this computer)…" : "Still waiting for " + Ai.providerLabel + "…")
                                            : Ai.local && !Ai.modelLoaded ? "Loading " + Ai.model + "…" : "Thinking…"
                                    }
                                }
                                Repeater {
                                    model: [0.92, 0.78, 0.55]
                                    delegate: Rectangle {
                                        required property real modelData
                                        required property int index
                                        width: waiting.width * modelData; height: 9; radius: height / 2
                                        color: Theme.withAlpha(Theme.text, 0.07)
                                        clip: true
                                        Rectangle {
                                            width: parent.width * 0.45; height: parent.height
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0; color: "transparent" }
                                                GradientStop { position: 0.5; color: Theme.withAlpha(Theme.accent, 0.22) }
                                                GradientStop { position: 1; color: "transparent" }
                                            }
                                            NumberAnimation on x {
                                                running: waiting.visible && win.visible && !Theme.reducedMotion
                                                from: -waiting.width * 0.45; to: waiting.width; duration: 1400; loops: Animation.Infinite
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        // Halo did (or offers to do) something itself: an action, a brief, a check
                        Rectangle {
                            id: actCard
                            visible: msg.modelData.kind === "act"
                            readonly property var c: msg.modelData.card ?? ({})
                            readonly property bool asking: msg.modelData.state === "ask"
                            readonly property color tone: c.tone === "concerned" ? Theme.warning : Theme.accent
                            width: answerCol.width
                            height: visible ? actCol.implicitHeight + Theme.space.s3 * 2 : 0
                            radius: Theme.radius.md
                            color: Theme.withAlpha(Theme.surfaceElevated, 0.7)
                            border.width: 1; border.color: Theme.border
                            Rectangle {
                                id: actTile
                                x: Theme.space.s3; y: Theme.space.s3
                                width: 32; height: 32; radius: Theme.radius.sm
                                color: Theme.withAlpha(actCard.tone, 0.14)
                                LIcon { anchors.centerIn: parent; icon: actCard.c.icon ?? "auto_awesome"; size: 18; fill: 1; color: actCard.tone }
                                scale: 0.7
                                Component.onCompleted: scale = 1
                                Behavior on scale { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
                            }
                            Column {
                                id: actCol
                                anchors { left: actTile.right; leftMargin: Theme.space.s3; right: parent.right; rightMargin: Theme.space.s3; top: parent.top; topMargin: Theme.space.s3 }
                                spacing: 4
                                LText { width: parent.width; wrapMode: Text.Wrap; role: "bodyStrong"; text: actCard.c.title ?? ""; textFormat: Text.PlainText }
                                LText { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; color: Theme.textSecondary; text: actCard.c.text ?? ""; textFormat: Text.PlainText }
                                LText { visible: !actCard.asking && (msg.modelData.chose ?? "") !== ""; role: "caption"; color: Theme.textMuted; text: "✓ " + (msg.modelData.chose ?? "") }
                                Flow {
                                    visible: actCard.asking
                                    width: parent.width; spacing: 4; topPadding: 2
                                    Repeater {
                                        model: (actCard.c.actions ?? []).filter(a => a)
                                        delegate: ActionPill { required property var modelData; required property int index; outlined: true
                                                               icon: modelData.icon ?? ""; text: modelData.label; onClicked: Ai.actDecide(msg.index, index) }
                                    }
                                }
                            }
                        }
                        // Your own command in Halo's terminal
                        TermBlock { visible: msg.modelData.kind === "term"; width: answerCol.width; termId: msg.modelData.termId ?? "" }
                        // /rename: check the new names, then apply (and undo)
                        RenamePlan { visible: !!msg.modelData.renames; width: answerCol.width; msgIndex: msg.index; msgData: msg.modelData }
                        // WhatsApp: a draft you confirm; Send opens WhatsApp pre-filled, you press Enter there
                        Rectangle {
                            id: waCard
                            visible: msg.modelData.kind === "wa"
                            readonly property var d: msg.modelData.draft ?? ({})
                            readonly property string st: msg.modelData.state ?? "ask"
                            width: answerCol.width
                            height: visible ? waCol.implicitHeight + Theme.space.s4 * 2 : 0
                            radius: Theme.radius.md
                            color: Theme.withAlpha(Theme.surfaceElevated, 0.7)
                            border.width: 1; border.color: st === "ask" ? Theme.withAlpha(Theme.accent, 0.4) : Theme.border
                            Column {
                                id: waCol
                                x: Theme.space.s4; y: Theme.space.s4
                                width: parent.width - Theme.space.s4 * 2
                                spacing: Theme.space.s2
                                Row {
                                    spacing: Theme.space.s2
                                    LIcon { icon: "chat"; size: 18; fill: 1; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                                    LText { role: "bodyStrong"; anchors.verticalCenter: parent.verticalCenter
                                            text: waCard.st === "sent" ? "Opened in WhatsApp — press Enter there to send"
                                                : waCard.st === "cancelled" ? "Not sent" : "Send WhatsApp message?" }
                                }
                                LText { role: "caption"; color: Theme.textMuted; text: "To: " + (waCard.d.title ?? "") }
                                Rectangle {
                                    width: parent.width; height: waText.implicitHeight + Theme.space.s3 * 2
                                    radius: Theme.radius.sm; color: Theme.withAlpha(Theme.accent, 0.1)
                                    LText { id: waText; x: Theme.space.s3; y: Theme.space.s3; width: parent.width - Theme.space.s3 * 2
                                            wrapMode: Text.Wrap; text: "“" + (waCard.d.text ?? "") + "”" }
                                }
                                LText {
                                    visible: waCard.st === "ask" && (msg.modelData.needsNumber ?? false)
                                    width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.textMuted
                                    text: "No number saved for this chat, so WhatsApp's own chat picker opens with the text ready (add numbers in Settings → WhatsApp)."
                                }
                                Row {
                                    visible: waCard.st === "ask"
                                    spacing: Theme.space.s2
                                    ActionPill { icon: "close"; text: "Cancel"; onClicked: Ai.waDecide(msg.index, false) }
                                    HoverTarget {
                                        width: sendLbl.implicitWidth + 36; height: 28
                                        onClicked: Ai.waDecide(msg.index, true)
                                        Rectangle { anchors.fill: parent; radius: height / 2; color: Theme.accent; z: -1 }
                                        Row { anchors.centerIn: parent; spacing: 5
                                              LIcon { icon: "send"; size: 14; fill: 1; color: Theme.accentInk; anchors.verticalCenter: parent.verticalCenter }
                                              LText { id: sendLbl; role: "bodyStrong"; color: Theme.accentInk; text: "Send"; anchors.verticalCenter: parent.verticalCenter } }
                                    }
                                }
                            }
                        }
                        // Where it's from, when it looked things up: the pages it named, else all
                        Flow {
                            id: from
                            readonly property var w: msg.modelData.web ?? null
                            readonly property var list: {
                                const all = (w?.sources ?? []).map((s, i) => Object.assign({ mark: "¹²³⁴⁵"[i] }, s));
                                const named = all.filter(s => msg.modelData.text.includes("[" + s.mark + "]("));
                                return named.length ? named : all;
                            }
                            visible: !!w && msg.modelData.text !== "" && !msg.live
                            width: parent.width - (msg.last ? 0 : 150)   // an older answer's buttons come up there
                            spacing: 4
                            Repeater {
                                model: from.visible ? from.list : []
                                ActionPill { required property var modelData; icon: from.w.notes ? "menu_book" : "public"; text: modelData.mark + " " + modelData.site; Accessible.name: modelData.title; onClicked: Ai.openLink(modelData.url) }
                            }
                            LText { visible: !!from.w?.note; height: 26; verticalAlignment: Text.AlignVCenter; leftPadding: 6; role: "caption"; color: Theme.textMuted; text: "The full search wasn't available" }
                        }
                        // What you can do with it: under the last answer, always
                        AnswerActions { visible: msg.last && msg.modelData.text !== "" && !msg.live; m: msg }
                    }
                    // … and over the end of an older one, when you point at it
                    Rectangle {
                        visible: !msg.mine && !msg.last && msg.modelData.text !== "" && msgHover.hovered
                        anchors { right: parent.right; bottom: parent.bottom; bottomMargin: -10 }
                        width: older.width + 8; height: 34; radius: height / 2
                        color: Theme.surfaceElevated; border.width: 1; border.color: Theme.border
                        AnswerActions { id: older; anchors.centerIn: parent; m: msg }
                    }
                }
            }

            LText { visible: Ai.error !== ""; width: parent.width; wrapMode: Text.Wrap; role: "caption"; color: Theme.error; text: Ai.error }

            // ── Context chips ──
            Flow {
                width: parent.width
                spacing: Theme.space.s2
                visible: Ai.configured && (win.attaching || Ai.selection !== "" || Ai.useClipboard || Ai.useScreen || Ai.useWindow || Ai.useSystem || Ai.useProject || Ai.useWeb || Ai.useNotes || Ai.files.length > 0 || Ai.pickerOpen)
                ContextChip { visible: Ai.selection !== "" && Ai.messages.length === 0; kind: "selection"; on: Ai.useSelection
                              label: "Selection · " + Ai.selection.split(/\s+/).length + " words"; onClicked: Ai.useSelection = !Ai.useSelection }
                ContextChip { visible: Ai.webMode !== "off" && (win.attaching || on); kind: "web"; on: Ai.useWeb; onClicked: { Ai.useWeb = !Ai.useWeb; if (Ai.useWeb) Ai.useNotes = false; } }
                ContextChip { visible: Study.on && (win.attaching || on); kind: "books"; on: Ai.useNotes; onClicked: { Ai.useNotes = !Ai.useNotes; if (Ai.useNotes) Ai.useWeb = false; } }
                ContextChip { visible: win.attaching || on; kind: "clipboard"; on: Ai.useClipboard; onClicked: Ai.useClipboard = !Ai.useClipboard }
                ContextChip { visible: win.attaching || on; kind: "screen"; on: Ai.useScreen; enabled: Ai.vision; opacity: enabled ? 1 : 0.45
                              label: Ai.vision ? "Screen" : "Screen · needs a vision model"; onClicked: Ai.useScreen = !Ai.useScreen }
                ContextChip { visible: win.attaching || on; kind: "window"; on: Ai.useWindow; onClicked: Ai.useWindow = !Ai.useWindow }
                ContextChip { visible: win.attaching || on; kind: "system"; on: Ai.useSystem; onClicked: Ai.useSystem = !Ai.useSystem }
                ContextChip { visible: Ai.projectDir !== "" && (win.attaching || on); kind: "project"; on: Ai.useProject
                              label: "Project · " + Ai.projectDir.replace(/.*\//, ""); onClicked: Ai.useProject = !Ai.useProject }
                ContextChip { visible: win.attaching || on; kind: "file"; on: Ai.files.length > 0 || Ai.pickerOpen
                              label: Ai.files.length ? "Files · " + Ai.files.length : "Files"
                              onClicked: { Ai.pickerOpen = !Ai.pickerOpen; if (Ai.pickerOpen) Ai.loadDownloads(); } }
            }

            // ── Files: attached, and a picker of your newest downloads ──
            Flow {
                visible: Ai.files.length > 0
                width: parent.width
                spacing: 6
                Repeater {
                    model: Ai.files
                    delegate: Rectangle {
                        required property string modelData
                        height: 26; radius: height / 2
                        width: fRow.implicitWidth + 16
                        color: Theme.withAlpha(Theme.accent, 0.12)
                        border.width: 1; border.color: Theme.withAlpha(Theme.accent, 0.35)
                        Row {
                            id: fRow
                            anchors.centerIn: parent
                            spacing: 4
                            LIcon { icon: win.fileIcon(modelData); size: 14; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                            LText { role: "caption"; text: modelData.replace(/.*\//, ""); elide: Text.ElideMiddle; width: Math.min(implicitWidth, 220); anchors.verticalCenter: parent.verticalCenter }
                            HoverTarget { width: 26; height: 26; anchors.verticalCenter: parent.verticalCenter; onClicked: Ai.toggleFile(modelData)
                                          LIcon { anchors.centerIn: parent; icon: "close"; size: 12; color: Theme.textMuted } }
                        }
                    }
                }
            }
            Rectangle {
                id: picker
                visible: Ai.pickerOpen
                width: parent.width
                height: visible ? pickCol.implicitHeight + 12 : 0
                radius: Theme.radius.md
                color: Theme.withAlpha(Theme.surfaceElevated, 0.9)
                border.width: 1; border.color: Theme.border
                Column {
                    id: pickCol
                    x: 6; y: 6
                    width: parent.width - 12
                    Item {
                        width: parent.width; height: 26
                        LText { x: 8; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.textMuted
                                text: "Newest in Downloads · pick up to 5" + (Ai.local ? "" : " · they'll be sent to Claude") }
                        HoverTarget { anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                      width: doneLbl.implicitWidth + 16; height: 22; onClicked: Ai.pickerOpen = false
                                      LText { id: doneLbl; anchors.centerIn: parent; role: "caption"; color: Theme.accent; text: "Done" } }
                    }
                    Repeater {
                        model: Ai.downloads.slice(0, 8)
                        delegate: HoverTarget {
                            id: dl
                            required property var modelData
                            readonly property bool picked: Ai.files.includes(modelData.path)
                            width: pickCol.width; height: 32
                            radius: Theme.radius.sm
                            onClicked: Ai.toggleFile(modelData.path)
                            LIcon { id: box; x: 8; anchors.verticalCenter: parent.verticalCenter; icon: dl.picked ? "check_box" : "check_box_outline_blank"; fill: dl.picked ? 1 : 0; size: 18
                                    color: dl.picked ? Theme.accent : Theme.textMuted }
                            LIcon { id: kindIco; anchors { left: box.right; leftMargin: 8; verticalCenter: parent.verticalCenter } icon: win.fileIcon(dl.modelData.name); size: 16; color: Theme.textSecondary }
                            LText { anchors { left: kindIco.right; leftMargin: 8; right: meta.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideMiddle; text: dl.modelData.name }
                            LText { id: meta; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } role: "caption"; color: Theme.textMuted
                                    text: win.size(dl.modelData.size) + " · " + win.ago(dl.modelData.mtime) }
                        }
                    }
                    LText { visible: Ai.downloads.length === 0; x: 8; height: 28; role: "caption"; color: Theme.textMuted
                            text: "Nothing in Downloads. Drop files on the Drop Zone's “Ask Halo”, or run: qs ipc call ai files <path>" }
                }
            }

            // ── Skills (type "/") ──
            Rectangle {
                id: palette
                readonly property var matches: Ai.skillMatches(prompt.text)
                property int current: 0
                onMatchesChanged: current = 0
                visible: matches.length > 0 && prompt.activeFocus
                width: parent.width
                height: visible ? Math.min(6, matches.length) * 34 + 8 : 0
                radius: Theme.radius.md
                color: Theme.withAlpha(Theme.surfaceElevated, 0.9)
                border.width: 1; border.color: Theme.border
                function pick(i) {
                    const s = matches[i];
                    if (!s) return;
                    prompt.text = "/" + s.id + " ";
                    prompt.cursorPosition = prompt.length;
                }
                ListView {
                    id: paletteList
                    anchors { fill: parent; margins: 4 }
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: palette.current
                    highlightMoveDuration: 0
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                    model: palette.matches
                    delegate: HoverTarget {
                        id: prow
                        required property var modelData
                        required property int index
                        width: paletteList.width; height: 34
                        radius: Theme.radius.sm
                        highlighted: palette.current === index
                        onClicked: { palette.pick(index); prompt.forceActiveFocus(); }
                        Row {
                            anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                            spacing: Theme.space.s3
                            LIcon { icon: prow.modelData.icon; size: 16; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                            LText { role: "bodyStrong"; text: "/" + prow.modelData.id; anchors.verticalCenter: parent.verticalCenter }
                            LText { role: "caption"; color: Theme.textMuted; text: prow.modelData.hint; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
            }

            // ── Prompt ──
            Rectangle {
                width: parent.width
                height: Math.max(46, Math.min(150, prompt.contentHeight + 24))
                radius: Theme.radius.lg
                color: Theme.withAlpha(Theme.text, 0.05)
                border.width: 1
                border.color: prompt.activeFocus ? Theme.withAlpha(Theme.accent, 0.6) : Theme.border
                property int histIdx: -1
                QQC.ScrollView {
                    anchors { left: addBtn.visible ? addBtn.right : parent.left; right: micBtn.visible ? micBtn.left : sendBtn.left; top: parent.top; bottom: parent.bottom; leftMargin: addBtn.visible ? Theme.space.s1 : Theme.space.s4; topMargin: 12; bottomMargin: 8 }
                    QQC.TextArea {
                        id: prompt
                        wrapMode: TextEdit.Wrap
                        color: Theme.text
                        placeholderText: Voice.listening ? "Listening…" : Voice.transcribing ? "Writing down what you said…"
                                       : Ai.busy ? ({ reading: "Reading context…", looking: "Looking at your screen…" })[Ai.phase] ?? "Thinking…"
                                       : Ai.messages.length ? "Ask a follow-up" : "Ask " + Halo.name + " anything, or type / for skills"
                        placeholderTextColor: Theme.textMuted
                        selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.size.body
                        background: null
                        padding: 0
                        function submit() { Ai.send(text); text = ""; parent.parent.parent.histIdx = -1; }
                        Keys.onPressed: event => {
                            const box = parent.parent.parent;
                            const ctrl = event.modifiers & Qt.ControlModifier;
                            if (palette.visible && (event.key === Qt.Key_Down || event.key === Qt.Key_Up)) {
                                const n = palette.matches.length;
                                palette.current = (palette.current + (event.key === Qt.Key_Down ? 1 : n - 1)) % n;
                                event.accepted = true;
                            } else if (palette.visible && (event.key === Qt.Key_Tab || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                // Enter on a skill that needs no argument sends it at once
                                const s = palette.matches[palette.current];
                                if (event.key !== Qt.Key_Tab && s && !/<|\//.test(s.hint.replace(/^\/\w+/, ""))) { text = "/" + s.id; submit(); }
                                else palette.pick(palette.current);
                                event.accepted = true;
                            } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                submit(); event.accepted = true;
                            } else if (event.key === Qt.Key_Up && (text === "" || box.histIdx >= 0) && Ai.history.length) {
                                box.histIdx = box.histIdx < 0 ? Ai.history.length - 1 : Math.max(0, box.histIdx - 1);
                                text = Ai.history[box.histIdx]; cursorPosition = length; event.accepted = true;
                            } else if (event.key === Qt.Key_Down && box.histIdx >= 0) {
                                box.histIdx++;
                                if (box.histIdx >= Ai.history.length) { box.histIdx = -1; text = ""; } else { text = Ai.history[box.histIdx]; cursorPosition = length; }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                win.dismiss();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_V && ctrl) {
                                Ai.pasteImage();            // a picture on the clipboard is attached; text pastes as usual
                            } else if (event.key === Qt.Key_L && ctrl) { Ai.clear(); event.accepted = true; }
                            else if (event.key === Qt.Key_R && ctrl) { Ai.retry(); event.accepted = true; }
                        }
                    }
                }
                // Let Halo see something: the clipboard, the screen, files…
                HoverTarget {
                    id: addBtn
                    visible: Ai.configured
                    anchors { left: parent.left; leftMargin: 7; verticalCenter: parent.verticalCenter }
                    width: 32; height: 32; radius: height / 2
                    activeFocusOnTab: true
                    highlighted: activeFocus
                    Accessible.role: Accessible.Button
                    Accessible.name: "Add something for " + Halo.name + " to look at"
                    onClicked: win.attaching = !win.attaching
                    Keys.onReturnPressed: win.attaching = !win.attaching
                    Keys.onSpacePressed: win.attaching = !win.attaching
                    LIcon { anchors.centerIn: parent; icon: "add"; size: 20; color: Theme.textSecondary
                            rotation: win.attaching ? 45 : 0; Behavior on rotation { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } } }
                }
                // Talk instead of typing (whisper.cpp, on this computer)
                HoverTarget {
                    id: micBtn
                    visible: Voice.canListen
                    anchors { right: sendBtn.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    width: 32; height: 32
                    onClicked: Voice.toggle()
                    Rectangle { anchors.fill: parent; radius: height / 2; color: Voice.listening ? Theme.withAlpha(Theme.accent, 0.22) : "transparent"
                                border.width: Voice.listening ? 1 : 0; border.color: Theme.withAlpha(Theme.accent, 0.5)
                                scale: 1 + (Voice.listening ? Voice.level * 0.25 : 0)
                                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } } }
                    LIcon { anchors.centerIn: parent; icon: Voice.transcribing ? "hourglass_top" : "mic"; size: 18; fill: Voice.listening ? 1 : 0
                            color: Voice.listening ? Theme.accent : Theme.textMuted }
                }
                HoverTarget {
                    id: sendBtn
                    anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                    width: 32; height: 32
                    onClicked: { if (Ai.busy) Ai.stop(); else prompt.submit(); }
                    readonly property bool lit: Ai.busy || prompt.text !== ""
                    Rectangle { anchors.fill: parent; radius: height / 2; color: sendBtn.lit ? Theme.accent : Theme.surfaceHover
                                scale: sendBtn.pressed ? 0.88 : sendBtn.lit ? 1 : 0.92
                                Behavior on color { ColorAnimation { duration: Theme.motion.normal } }
                                Behavior on scale { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.OutBack } } }
                    // send ↔ stop: the arrow turns away as the square grows in
                    LIcon { anchors.centerIn: parent; icon: "arrow_upward"; size: 18; fill: 1
                            color: sendBtn.lit ? Theme.accentInk : Theme.textMuted
                            opacity: Ai.busy ? 0 : 1; rotation: Ai.busy ? 90 : 0; scale: Ai.busy ? 0.4 : 1
                            Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
                            Behavior on rotation { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                            Behavior on scale { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } } }
                    Rectangle { anchors.centerIn: parent; width: 11; height: 11; radius: 2.5; color: Theme.accentInk
                                opacity: Ai.busy ? 1 : 0; scale: Ai.busy ? 1 : 0.3
                                Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
                                Behavior on scale { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.OutBack; easing.overshoot: 2 } } }
                    // while Halo works: a thin arc circling the button
                    Shape {
                        anchors.centerIn: parent
                        width: 40; height: 40
                        visible: opacity > 0.01
                        opacity: Ai.busy ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
                        preferredRendererType: Shape.CurveRenderer
                        RotationAnimation on rotation { running: Ai.busy && win.showing && !Theme.reducedMotion; from: 0; to: 360; duration: 1100; loops: Animation.Infinite }
                        ShapePath {
                            strokeColor: Theme.accent; strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: 20; centerY: 20; radiusX: 19; radiusY: 19; startAngle: 0; sweepAngle: 100 }
                        }
                    }
                }
            }
        }
    }

    // ── Model menu (under the model chip) ──
    Rectangle {
        id: modelMenu
        property bool open: false
        // a refresh that finds the same models leaves the rows (and the one you're on) alone
        readonly property string modelsKey: JSON.stringify(Ai.localInfo.slice().sort((a, b) => Ai.modelRank(a.name) - Ai.modelRank(b.name)))
        readonly property var models: JSON.parse(modelsKey)
        visible: open || opacity > 0.01
        enabled: open
        opacity: open ? 1 : 0
        scale: open || Theme.reducedMotion ? 1 : 0.96
        transformOrigin: Item.TopLeft
        Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
        Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.OutCubic } }
        // mapToItem alone is worked out once, before the panel is in place: follow the panel
        readonly property point at: { panel.x; panel.y; panel.width; panel.height; win.width; open; return modelChip.mapToItem(win.contentItem, 0, modelChip.height + 6); }
        x: Math.max(Theme.edgeGap, Math.min(at.x, win.width - width - Theme.edgeGap))
        y: Math.max(Theme.edgeGap, Math.min(at.y, win.height - height - Theme.edgeGap))
        width: Math.max(1, Math.min(320, win.width - Theme.edgeGap * 2))
        height: Math.min(menuCol.implicitHeight + 8, win.height - Theme.edgeGap * 2)
        radius: Theme.radius.md
        color: Theme.surfaceElevated
        border.width: 1; border.color: Theme.border
        function focusRow(delta, edge = "") {
            const rows = menuCol.children.filter(c => c.visible && c.enabled && typeof c.choose === "function");
            if (!rows.length) return;
            const current = rows.findIndex(c => c.activeFocus);
            const index = edge === "current" ? Math.max(0, rows.findIndex(c => c.current)) : edge === "first" ? 0 : edge === "last" ? rows.length - 1 : (current + delta + rows.length) % rows.length;
            const row = rows[index];
            row.forceActiveFocus(Qt.PopupFocusReason);
            menuFlick.contentY = Math.max(0, Math.min(row.y, menuFlick.contentHeight - menuFlick.height));
        }
        onOpenChanged: {
            if (open) { Ai.refreshStatus(); Qt.callLater(() => { if (modelMenu.open) modelMenu.focusRow(0, "current"); }); }
            else Qt.callLater(() => { if (win.showing && !modelMenu.open) prompt.forceActiveFocus(Qt.PopupFocusReason); });
        }
        Keys.onEscapePressed: open = false
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Down) focusRow(1);
            else if (e.key === Qt.Key_Up) focusRow(-1);
            else if (e.key === Qt.Key_Tab) focusRow(e.modifiers & Qt.ShiftModifier ? -1 : 1);
            else if (e.key === Qt.Key_Backtab) focusRow(-1);
            else if (e.key === Qt.Key_Home) focusRow(0, "first");
            else if (e.key === Qt.Key_End) focusRow(0, "last");
            else return;
            e.accepted = true;
        }
        MouseArea { anchors.fill: parent }
        Flickable {
            id: menuFlick
            anchors.fill: parent; anchors.margins: 4
            contentHeight: menuCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
        Column {
            id: menuCol
            width: parent.width
            MenuRow {
                visible: Ai.localInfo.length > 1
                icon: "auto_awesome"; title: "Automatic"
                sub: "Picks the best you have: " + Ai.modelName(Ai.textModel)
                current: Ai.auto
                onClicked: { Ai.setModel("ollama", "auto"); modelMenu.open = false; }
            }
            Repeater {
                model: modelMenu.models
                delegate: MenuRow {
                    required property var modelData
                    icon: Ai.modelIcon(modelData.name)
                    title: Ai.modelName(modelData.name)
                    sub: Ai.modelNote(modelData)
                    current: Ai.provider === "ollama" && Ai.model === modelData.name && (!Ai.auto || Ai.localInfo.length === 1)
                    onClicked: { Ai.setModel("ollama", modelData.name); modelMenu.open = false; }
                }
            }
            LText { visible: Ai.status.anthropic; leftPadding: 10; topPadding: 6; bottomPadding: 4; role: "caption"; color: Theme.textMuted; text: "Claude · questions leave this computer" }
            Repeater {
                model: Ai.status.anthropic ? [{ id: "claude-haiku-5-5", label: "Haiku 5.5", sub: "Fastest" }, { id: "claude-sonnet-5-6", label: "Sonnet 5.6", sub: "Balanced" }, { id: "claude-opus-5-6", label: "Opus 5.6", sub: "Most capable" }] : []
                delegate: MenuRow {
                    required property var modelData
                    icon: "cloud"; title: modelData.label; sub: modelData.sub
                    current: Ai.provider === "anthropic" && Ai.model === modelData.id
                    onClicked: { Ai.setModel("anthropic", modelData.id); modelMenu.open = false; }
                }
            }
            Item { width: parent.width; height: 9; Rectangle { anchors.verticalCenter: parent.verticalCenter; x: 10; width: parent.width - 20; height: 1; color: Theme.border } }
            MenuRow { height: 36; icon: "tune"; title: "Get or remove models…"; onClicked: { modelMenu.open = false; Ai.open = false; SettingsState.launch("ai"); } }
        }
        }
    }

    // ── pieces ──
    function ctxIcon(k) { return ({ selection: "format_quote", clipboard: "content_paste", screen: "screenshot_monitor", window: "select_window", system: "monitor_heart", project: "commit", file: "attach_file", college: "school", notes: "edit_note", lens: "gesture", web: "travel_explore", books: "local_library", mail: "mail" })[k] ?? "attach_file"; }
    function ctxLabel(k) { return ({ selection: "Selection", clipboard: "Clipboard", screen: "Screen", window: "Window", system: "System", project: "Project", file: "Files", college: "Classes & marks", notes: "Notes", lens: "Circled", web: "Web", books: "My notes", mail: "Your inbox" })[k] ?? k; }
    function fileIcon(name) {
        const e = (name.match(/\.([^.\/]+)$/)?.[1] ?? "").toLowerCase();
        if (e === "pdf") return "picture_as_pdf";
        if (["png", "jpg", "jpeg", "webp", "gif", "heic", "avif"].includes(e)) return "image";
        if (["mp4", "mkv", "webm", "avi", "mov"].includes(e)) return "movie";
        if (["mp3", "flac", "ogg", "wav", "m4a"].includes(e)) return "music_note";
        if (["zip", "tar", "gz", "xz", "zst", "7z", "rar"].includes(e)) return "folder_zip";
        if (["doc", "docx", "odt", "rtf"].includes(e)) return "article";
        if (["ppt", "pptx", "odp", "key"].includes(e)) return "slideshow";
        if (["xls", "xlsx", "ods", "csv"].includes(e)) return "table_chart";
        if (["py", "js", "ts", "qml", "sh", "c", "cpp", "rs", "go", "java", "json", "lua"].includes(e)) return "code";
        return "description";
    }
    function size(b) { return b >= 1e9 ? (b / 1e9).toFixed(1) + " GB" : b >= 1e6 ? (b / 1e6).toFixed(1) + " MB" : Math.max(1, Math.round(b / 1e3)) + " KB"; }
    function ago(t) {
        const s = Date.now() / 1000 - t;
        return s < 3600 ? Math.max(1, Math.round(s / 60)) + " min ago" : s < 86400 ? Math.round(s / 3600) + " h ago" : Math.round(s / 86400) + " d ago";
    }

    component AnswerActions: Row {
        id: aa
        property var m
        spacing: 2
        IconAction { icon: copied.running ? "check" : "content_copy"; text: copied.running ? "Copied" : "Copy"; onClicked: { Ai.copy(aa.m.modelData.text); copied.restart(); } Timer { id: copied; interval: 1400 } }
        IconAction { visible: Voice.canSpeak; icon: Voice.speaking && aa.m.last ? "stop" : "volume_up"; text: Voice.speaking && aa.m.last ? "Stop" : "Read aloud"
                     onClicked: Voice.speaking ? Voice.stop() : Voice.say(aa.m.modelData.text, true, true) }
        IconAction { icon: "keyboard_return"; text: "Insert where you were typing"
                     onClicked: Ai.insert(aa.m.blocks.length === 1 && aa.m.modelData.text.trim().startsWith("```") ? aa.m.blocks[0].code : aa.m.modelData.text) }
        IconAction { icon: "note_add"; text: "Save to notes"; onClicked: Ai.saveToNotes(aa.m.modelData.text) }
        IconAction { visible: aa.m.last; icon: "refresh"; text: "Try again"; onClicked: Ai.retry() }
        ActionPill { visible: aa.m.last && Ai.canLook(aa.m.index); anchors.verticalCenter: parent.verticalCenter; icon: "travel_explore"; text: "Look it up"; onClicked: Ai.lookAgain() }
        ActionPill { visible: aa.m.last && Ai.canThink(aa.m.index); anchors.verticalCenter: parent.verticalCenter; icon: "psychology"; text: "Think harder"; onClicked: Ai.harder() }
        LText { visible: !!aa.m.modelData.deep; leftPadding: 6; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.textMuted; text: "Thought harder" }
    }
    // A small icon that says what it does when you point at it
    component IconAction: HoverTarget {
        id: ia
        property string icon
        property string text
        width: 30; height: 30; radius: width / 2
        activeFocusOnTab: true
        highlighted: activeFocus
        Accessible.role: Accessible.Button
        Accessible.name: text
        Keys.onReturnPressed: clicked(null)
        Keys.onSpacePressed: clicked(null)
        LIcon { anchors.centerIn: parent; icon: ia.icon; size: 16; color: ia.containsMouse || ia.activeFocus ? Theme.text : Theme.textMuted }
        Rectangle {
            visible: ia.containsMouse
            z: 20
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: 2 }
            width: iaTip.implicitWidth + 14; height: 22; radius: Theme.radius.sm
            color: Theme.surfaceElevated; border.width: 1; border.color: Theme.border
            LText { id: iaTip; anchors.centerIn: parent; role: "caption"; text: ia.text }
        }
    }
    component HeadButton: HoverTarget {
        property string icon
        width: 28; height: 28
        LIcon { anchors.centerIn: parent; icon: parent.icon; size: 18; color: Theme.textMuted }
    }
    component PillButton: HoverTarget {
        id: pb
        property string text
        property bool primary: false
        highlighted: activeFocus
        activeFocusOnTab: true
        acceptedButtons: Qt.LeftButton
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: if (enabled && visible) clicked(null)
        Keys.onReturnPressed: clicked(null)
        Keys.onEnterPressed: clicked(null)
        Keys.onSpacePressed: clicked(null)
        width: pbl.implicitWidth + 28; height: 32
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1; color: pb.primary ? Theme.accent : "transparent"; border.width: pb.primary ? 0 : 1; border.color: Theme.border }
        LText { id: pbl; anchors.centerIn: parent; role: "bodyStrong"; color: pb.primary ? Theme.accentInk : Theme.text; text: pb.text }
    }
    // A command in Halo's terminal: the line, what it looks like it does, Allow/Deny
    // while it waits, then its output live (dark, monospace, scrolls)
    component TermBlock: Rectangle {
        id: tb
        property string termId: ""
        property bool compact: false
        readonly property var e: HaloTerm.entries.find(x => x.id === termId) ?? null
        readonly property bool waiting: e?.state === "waiting"
        readonly property color hint: e?.kind === "read" ? Theme.success : e?.kind === "secret" || e?.kind === "root" ? Theme.error : Theme.warning
        visible: e !== null
        height: visible ? tbCol.implicitHeight + 16 : 0
        radius: Theme.radius.sm
        color: Qt.tint(Theme.bg, Theme.withAlpha("#000000", 0.35))
        border.width: 1; border.color: waiting ? Theme.withAlpha(hint, 0.6) : Theme.withAlpha(Theme.text, 0.08)
        Column {
            id: tbCol
            x: 10; y: 8
            width: parent.width - 20
            spacing: 6
            Row {
                width: parent.width
                spacing: 8
                LText { id: dollar; text: "$"; color: Theme.accent; font.family: Theme.fontMono; font.pixelSize: Theme.size.body }
                LText { width: parent.width - dollar.width - status.width - 16; text: tb.e?.cmd ?? ""; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.size.body
                        wrapMode: Text.WrapAnywhere; textFormat: Text.PlainText }
                Row {
                    id: status
                    spacing: 4
                    LIcon { anchors.verticalCenter: parent.verticalCenter; size: 13; fill: 1
                            icon: tb.e?.state === "done" ? "check_circle" : tb.e?.state === "failed" ? "error" : tb.e?.state === "running" ? "progress_activity"
                                : tb.e?.state === "waiting" ? "front_hand" : tb.e?.state === "denied" ? "block" : "stop_circle"
                            color: tb.e?.state === "done" ? Theme.success : tb.e?.state === "failed" || tb.e?.state === "denied" ? Theme.error : tb.e?.state === "waiting" ? tb.hint : Theme.textMuted
                            RotationAnimation on rotation { running: tb.e?.state === "running" && !Theme.reducedMotion; from: 0; to: 360; duration: 1000; loops: Animation.Infinite } }
                    LText { anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.textMuted
                            text: tb.e?.state === "running" ? "running" : tb.e?.state === "waiting" ? "needs your OK" : tb.e?.code !== null && tb.e?.code !== undefined && tb.e.code >= 0 ? "exit " + tb.e.code + " · " + (tb.e.ms / 1000).toFixed(1) + " s" : (tb.e?.state ?? "") }
                }
            }
            // what it looks like it does (a hint, not a permission)
            Row {
                visible: tb.waiting
                spacing: 6
                Rectangle { width: hintText.implicitWidth + 14; height: 20; radius: height / 2; color: Theme.withAlpha(tb.hint, 0.15)
                            LText { id: hintText; anchors.centerIn: parent; role: "caption"; color: tb.hint
                                    text: tb.e?.kind === "read" ? "looks read-only" : tb.e?.kind === "secret" ? "touches private files" : "may change things" } }
                LText { anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.textMuted; text: tb.e?.why ? "· " + tb.e.why : ""; elide: Text.ElideRight; width: Math.min(implicitWidth, 300) }
            }
            Row {
                visible: tb.waiting
                spacing: 6
                ActionPill { outlined: true; icon: "check"; text: "Run it"; onClicked: HaloTerm.allow(tb.termId) }
                ActionPill { outlined: true; icon: "close"; text: "Don't"; onClicked: HaloTerm.deny(tb.termId) }
                ActionPill { outlined: true; icon: "open_in_new"; text: "Run in a terminal"; onClicked: HaloTerm.inTerminal(tb.termId) }
            }
            Flickable {
                visible: (tb.e?.out ?? "") !== ""
                width: parent.width
                height: Math.min(outText.implicitHeight, tb.compact ? 110 : 260)
                contentHeight: outText.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                onContentHeightChanged: if (tb.e?.state === "running") contentY = Math.max(0, contentHeight - height)
                TextEdit {
                    id: outText
                    width: parent.width
                    readOnly: true; selectByMouse: true
                    text: (tb.e?.out ?? "").replace(/\n$/, "")
                    color: Theme.textSecondary; selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                    font.family: Theme.fontMono; font.pixelSize: Theme.size.panelCaption
                    wrapMode: Text.WrapAnywhere; textFormat: TextEdit.PlainText
                }
            }
            Row {
                visible: !tb.compact && (tb.e?.state === "done" || tb.e?.state === "failed" || tb.e?.state === "running")
                spacing: 4
                ActionPill { visible: tb.e?.state === "running"; icon: "stop"; text: "Stop"; onClicked: HaloTerm.stop() }
                ActionPill { visible: tb.e?.state !== "running"; icon: "content_copy"; text: "Copy output"; onClicked: Ai.copy(tb.e?.out ?? "") }
                ActionPill { visible: tb.e?.state !== "running" && Ai.configured; icon: "auto_awesome"; text: "Explain"
                             onClicked: Ai.send("Explain this command's output briefly, and what (if anything) I should do:\n$ " + tb.e.cmd + "\n```\n" + (tb.e.out ?? "").slice(-4000) + "\n```") }
            }
        }
    }
    component ActionPill: HoverTarget {
        id: ap
        property string icon
        property string text
        property bool outlined: false
        highlighted: activeFocus
        activeFocusOnTab: true
        acceptedButtons: Qt.LeftButton
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: if (enabled && visible) clicked(null)
        Keys.onReturnPressed: clicked(null)
        Keys.onEnterPressed: clicked(null)
        Keys.onSpacePressed: clicked(null)
        width: apRow.implicitWidth + (outlined ? 22 : 16); height: outlined ? 30 : 26
        Rectangle { visible: ap.outlined; anchors.fill: parent; radius: height / 2; z: -1; color: Theme.withAlpha(Theme.text, 0.04)
                    border.width: 1; border.color: ap.containsMouse ? Theme.withAlpha(Theme.accent, 0.45) : Theme.border }
        Row { id: apRow; anchors.centerIn: parent; spacing: ap.outlined ? 6 : 4
              LIcon { visible: ap.icon !== ""; icon: ap.icon; size: ap.outlined ? 15 : 14; color: ap.outlined ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
              LText { role: "caption"; color: ap.outlined ? Theme.text : Theme.textSecondary; text: ap.text; anchors.verticalCenter: parent.verticalCenter } }
    }
    component ContextChip: HoverTarget {
        id: chip
        property string kind
        property string label: win.ctxLabel(kind)
        property bool on: false
        readonly property bool checked: on
        activeFocusOnTab: true
        acceptedButtons: Qt.LeftButton
        highlighted: activeFocus
        Accessible.role: Accessible.CheckBox
        Accessible.name: label
        Accessible.checkable: true
        Accessible.checked: on
        Accessible.focusable: enabled
        Accessible.focused: activeFocus
        Accessible.onPressAction: if (enabled && visible) clicked(null)
        Accessible.onToggleAction: if (enabled && visible) clicked(null)
        Keys.onReturnPressed: clicked(null)
        Keys.onEnterPressed: clicked(null)
        Keys.onSpacePressed: clicked(null)
        width: chipRow.implicitWidth + 22; height: 30
        Rectangle { anchors.fill: parent; radius: height / 2; z: -1
                    color: chip.on ? Theme.withAlpha(Theme.accent, 0.18) : "transparent"
                    border.width: 1; border.color: chip.on ? Theme.withAlpha(Theme.accent, 0.5) : Theme.border
                    Behavior on color { ColorAnimation { duration: Theme.motion.micro } } }
        Row { id: chipRow; anchors.centerIn: parent; spacing: 6
              LIcon { icon: win.ctxIcon(chip.kind); size: 15; fill: chip.on ? 1 : 0; color: chip.on ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
              LText { role: "caption"; text: chip.label; color: chip.on ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter } }
    }
    component MenuRow: HoverTarget {
        id: mr
        property string icon
        property string title
        property string sub
        property bool current: false
        function choose() { if (enabled && visible) clicked(null); }
        activeFocusOnTab: true
        acceptedButtons: Qt.LeftButton
        highlighted: activeFocus
        Accessible.role: Accessible.MenuItem
        Accessible.name: title
        Accessible.description: sub
        Accessible.focusable: enabled
        Accessible.focused: activeFocus
        Accessible.checkable: true
        Accessible.checked: current
        Accessible.onPressAction: choose()
        Keys.onReturnPressed: choose()
        Keys.onEnterPressed: choose()
        Keys.onSpacePressed: choose()
        width: parent ? parent.width : 0; height: 46
        radius: Theme.radius.sm
        LIcon { id: mrIcon; x: 10; anchors.verticalCenter: parent.verticalCenter; icon: mr.icon; size: 16; color: mr.current ? Theme.accent : Theme.textSecondary }
        Column {
            anchors { left: mrIcon.right; leftMargin: 10; right: mrCheck.left; verticalCenter: parent.verticalCenter }
            LText { role: mr.current ? "bodyStrong" : "body"; text: mr.title; width: parent.width; elide: Text.ElideRight }
            LText { role: "caption"; color: Theme.textMuted; text: mr.sub; visible: text !== ""; width: parent.width; elide: Text.ElideRight }
        }
        LIcon { id: mrCheck; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                icon: "check"; size: 16; color: Theme.accent; visible: mr.current }
    }
    // A code block's actions: Copy, and Run for shell (a second press confirms)
    // A code block in an answer: a card with its language, Copy, and Run for
    // short shell commands (a second press runs; risky ones say so in red)
    component CodeActions: Rectangle {
        id: ca
        property var block
        property bool confirming: false
        readonly property bool shell: Ai.isShell(block.lang) && block.code.split("\n").length <= 12
        readonly property bool risky: Ai.risky(block.code)
        implicitHeight: caHead.height + caBody.implicitHeight + 16
        height: implicitHeight
        radius: Theme.radius.sm
        color: Theme.withAlpha(Theme.bg, 0.55)
        border.width: 1
        border.color: ca.confirming ? Theme.withAlpha(ca.risky ? Theme.error : Theme.accent, 0.5) : Theme.border
        Behavior on border.color { ColorAnimation { duration: Theme.motion.micro } }
        Timer { id: confirmTimer; interval: 5000; onTriggered: ca.confirming = false }
        Item {
            id: caHead
            width: parent.width; height: 30
            Row {
                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 6
                LIcon { icon: ca.shell ? "terminal" : "code"; size: 14; color: Theme.textMuted; anchors.verticalCenter: parent.verticalCenter }
                LText {
                    anchors.verticalCenter: parent.verticalCenter
                    role: "caption"
                    color: ca.confirming ? (ca.risky ? Theme.error : Theme.accent) : Theme.textMuted
                    text: ca.confirming ? (ca.risky ? "This can delete or change things — run anyway?" : "Run it in a terminal?")
                                        : (ca.block.lang || (ca.shell ? "shell" : "code"))
                }
            }
            Row {
                anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                spacing: 2
                ActionPill { icon: caCopied.running ? "check" : "content_copy"; text: caCopied.running ? "Copied" : "Copy"; onClicked: { Ai.copy(ca.block.code); caCopied.restart(); } Timer { id: caCopied; interval: 1400 } }
                ActionPill {
                    visible: ca.shell
                    icon: "play_arrow"; text: ca.confirming ? "Run" : "Run…"
                    onClicked: { if (ca.confirming) { ca.confirming = false; Ai.run(ca.block.code); } else { ca.confirming = true; confirmTimer.restart(); } }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
        }
        TextEdit {
            id: caBody
            x: 12; y: caHead.height + 8
            width: parent.width - 24
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.WrapAnywhere
            text: ca.block.code
            color: Theme.text
            selectionColor: Theme.withAlpha(Theme.accent, 0.4)
            font.family: Theme.fontMono
            font.pixelSize: Theme.size.body
        }
    }

    // /rename's answer: each suggestion with a checkbox, then Apply (and Undo)
    component RenamePlan: Rectangle {
        id: rp
        property int msgIndex: -1
        property var msgData: ({})
        readonly property var renames: msgData.renames ?? []
        readonly property string stage: msgData.renameState ?? "plan"
        height: rpCol.implicitHeight + Theme.space.s3 * 2
        radius: Theme.radius.md
        color: Theme.withAlpha(Theme.surfaceElevated, 0.7)
        border.width: 1; border.color: Theme.border
        Column {
            id: rpCol
            x: Theme.space.s3; y: Theme.space.s3
            width: parent.width - Theme.space.s3 * 2
            spacing: 4
            LText { role: "bodyStrong"; text: rp.stage === "applied" ? "Renamed" : rp.stage === "undone" ? "Names put back" : "Suggested names"; bottomPadding: 4 }
            Repeater {
                model: rp.renames
                delegate: HoverTarget {
                    id: rr
                    required property var modelData
                    required property int index
                    readonly property var result: (rp.msgData.renameResults ?? []).find(r => r.from === modelData.from) ?? null
                    width: rpCol.width; height: 30
                    radius: Theme.radius.sm
                    enabled: rp.stage === "plan"
                    onClicked: Ai.toggleRename(rp.msgIndex, index)
                    LIcon { id: rbox; x: 4; anchors.verticalCenter: parent.verticalCenter; size: 18
                            icon: rp.stage === "plan" ? (rr.modelData.on ? "check_box" : "check_box_outline_blank")
                                : rr.result?.status === "renamed" ? "check_circle" : "block"
                            fill: rr.modelData.on ? 1 : 0
                            color: rr.result?.status === "skipped" ? Theme.warning : rr.modelData.on ? Theme.accent : Theme.textMuted }
                    LText { id: oldName; anchors { left: rbox.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            width: (rpCol.width - 60) * 0.42; elide: Text.ElideMiddle; role: "caption"; color: Theme.textMuted
                            text: rr.modelData.from.replace(/.*\//, "") }
                    LIcon { id: arrow; anchors { left: oldName.right; leftMargin: 6; verticalCenter: parent.verticalCenter } icon: "arrow_forward"; size: 14; color: Theme.textMuted }
                    LText { anchors { left: arrow.right; leftMargin: 6; right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                            elide: Text.ElideMiddle
                            color: rr.modelData.on ? Theme.text : Theme.textMuted
                            text: rr.result?.status === "skipped" ? rr.modelData.to + "  (skipped: " + rr.result.why + ")" : rr.modelData.to }
                }
            }
            Row {
                spacing: 6
                topPadding: 6
                PillButton { visible: rp.stage === "plan"; primary: true; text: "Apply renames"; enabled: rp.renames.some(r => r.on); onClicked: Ai.applyRenames(rp.msgIndex) }
                PillButton { visible: rp.stage === "applied" && (rp.msgData.renameResults ?? []).some(r => r.status === "renamed"); text: "Undo"; onClicked: Ai.undoRenames(rp.msgIndex) }
                LText { visible: rp.stage === "plan"; anchors.verticalCenter: parent.verticalCenter; role: "caption"; color: Theme.textMuted
                        text: "Nothing changes until you press Apply. Existing files are never overwritten." }
            }
        }
    }
}

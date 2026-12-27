// Your games (Ctrl+Super+Alt+G, or "games" in search): the one you're on fills the sheet with its
// own picture; the covers under it are the rest. Pictures are the ones Steam, Heroic and
// Lutris already keep on this computer (scripts/games.py).
//
// ←/→, scroll or a click: choose · Enter, or a click on the chosen one: play · Esc: close
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property bool isFocused: Quickshell.screens.length <= 1
                                      || (Hyprland.focusedMonitor?.name ?? "") === (Hyprland.monitorFor(screen)?.name ?? "")
    readonly property bool showing: Games.open && isFocused
    readonly property var game: Games.list[covers.currentIndex] ?? null
    onShowingChanged: if (showing) { covers.currentIndex = 0; sheet.forceActiveFocus(); }

    visible: sheet.retained
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-games"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function hide() { Games.open = false; }
    function play() { if (!game) return; const g = game; hide(); Games.play(g); }
    function url(p) { return p ? "file://" + p.split("/").map(encodeURIComponent).join("/") : ""; }
    function facts(g) {
        if (!g) return "";
        const m = Games.minutes(g);
        return [g.store, m > 0 ? GameMode.spell(m) + " played" : "", g.last > 0 ? "last on " + Qt.formatDate(new Date(g.last * 1000), "d MMMM") : "not played yet"].filter(x => x).join("  ·  ");
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.withAlpha(Theme.scrim, 0.45)
        opacity: sheet.alpha
        MouseArea { anchors.fill: parent; onClicked: win.hide() }
    }

    MotionSurface {
        id: sheet
        shown: win.showing
        motionStyle: "sheet"
        level: "panel"
        radius: Theme.radius.lg
        width: Math.min(win.width - 2 * Theme.space.s8, 1080)
        height: Math.min(win.height - 2 * Theme.space.s8, Games.list.length ? 600 : 260)
        anchors.centerIn: parent

        MouseArea { anchors.fill: parent; onWheel: w => { if (w.angleDelta.y > 0 || w.angleDelta.x > 0) covers.decrementCurrentIndex(); else covers.incrementCurrentIndex(); } }
        Keys.onEscapePressed: win.hide()
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Left || e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) covers.decrementCurrentIndex();
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_Down || e.key === Qt.Key_Tab) covers.incrementCurrentIndex();
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) win.play();
            else return;
            e.accepted = true;
        }

        // ── the chosen game's picture ──
        ClippingRectangle {
            anchors.fill: parent
            radius: Theme.radius.lg
            color: "transparent"
            visible: Games.list.length > 0
            property bool second: false
            id: stage
            readonly property string want: win.url(win.game?.hero || win.game?.cover)
            onWantChanged: { const back = second ? one : two; back.source = want; if (!want) { one.source = ""; two.source = ""; } }
            component Hero: Image {
                required property bool front
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 1600
                opacity: front && status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.large } }
            }
            Hero { id: one; front: !stage.second; onStatusChanged: if (status === Image.Ready && stage.second && source == stage.want) stage.second = false }
            Hero { id: two; front: stage.second; onStatusChanged: if (status === Image.Ready && !stage.second && source == stage.want) stage.second = true }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.withAlpha(Theme.scrim, 0.10) }
                    GradientStop { position: 0.42; color: Theme.withAlpha(Theme.scrim, 0.45) }
                    GradientStop { position: 1; color: Theme.withAlpha(Theme.scrim, 0.90) }
                }
            }
        }

        Column {
            id: words
            visible: Games.list.length > 0
            anchors { left: parent.left; right: parent.right; bottom: covers.top; margins: Theme.space.s6; bottomMargin: Theme.space.s5 }
            spacing: Theme.space.s2
            LText { width: parent.width; elide: Text.ElideRight; role: "title"; font.pixelSize: 32; color: Theme.onMedia; text: win.game?.name ?? "" }
            Row {
                spacing: Theme.space.s4
                HoverTarget {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool now: Games.going && Games.playing?.name === win.game?.name
                    width: label.width + 2 * Theme.space.s5; height: 40; radius: height / 2
                    onClicked: win.play()
                    Accessible.role: Accessible.Button
                    Accessible.name: "Play " + (win.game?.name ?? "")
                    Rectangle { anchors.fill: parent; z: -1; radius: height / 2; color: Theme.accent }
                    Row {
                        id: label
                        anchors.centerIn: parent
                        spacing: Theme.space.s1
                        LIcon { anchors.verticalCenter: parent.verticalCenter; icon: "play_arrow"; fill: 1; size: 22; color: Theme.accentInk }
                        LText { anchors.verticalCenter: parent.verticalCenter; role: "bodyStrong"; color: Theme.accentInk; text: parent.parent.now ? "Playing" : "Play" }
                    }
                }
                LText { anchors.verticalCenter: parent.verticalCenter; color: Theme.withAlpha(Theme.onMedia, 0.85); text: win.facts(win.game) }
            }
        }

        ListView {
            id: covers
            visible: Games.list.length > 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.space.s6; rightMargin: Theme.space.s6; bottomMargin: Theme.space.s6 }
            height: 186
            orientation: ListView.Horizontal
            spacing: Theme.space.s3
            model: Games.list
            highlightMoveDuration: Theme.reducedMotion ? 0 : Theme.motion.normal
            preferredHighlightBegin: 0; preferredHighlightEnd: width - 124
            highlightRangeMode: ListView.ApplyRange
            delegate: Item {
                id: one
                required property var modelData
                required property int index
                readonly property bool chosen: ListView.isCurrentItem
                width: 124; height: 186
                ClippingRectangle {
                    anchors.fill: parent
                    radius: Theme.radius.md
                    color: Theme.surfaceElevated
                    opacity: one.chosen || hover.hovered ? 1 : 0.72
                    Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
                    Image { id: pic; anchors.fill: parent; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.height: 372; source: win.url(one.modelData.cover) }
                    Column {                         // no cover kept: its icon and name
                        visible: pic.status !== Image.Ready
                        anchors.centerIn: parent
                        width: parent.width - Theme.space.s4
                        spacing: Theme.space.s2
                        IconImage { anchors.horizontalCenter: parent.horizontalCenter; visible: one.modelData.icon !== ""; implicitSize: 48; source: win.url(one.modelData.icon) }
                        LText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; role: "caption"; text: one.modelData.name }
                    }
                }
                Rectangle { anchors.fill: parent; radius: Theme.radius.md; color: "transparent"; border.width: one.chosen ? 2 : 1; border.color: one.chosen ? Theme.accent : Theme.withAlpha(Theme.onMedia, 0.18) }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: one.chosen ? win.play() : covers.currentIndex = one.index }
            }
        }

        Column {
            visible: Games.list.length === 0
            anchors.centerIn: parent
            spacing: Theme.space.s2
            LIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: "sports_esports"; size: 40; color: Theme.textMuted }
            LText { anchors.horizontalCenter: parent.horizontalCenter; role: "bodyStrong"; text: "No games yet" }
            LText { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textMuted; text: "Games installed with Steam, Heroic or Lutris show up here" }
        }
    }
}

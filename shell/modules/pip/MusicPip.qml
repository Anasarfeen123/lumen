// Music picture-in-picture (services/MusicApp.qml): a small player that stays
// on top in a corner, across workspaces, for whatever's playing — ytm-rs or
// any other player (MPRIS).
//   Opens: hide the music scratchpad while music plays (Settings → Sound),
//   Ctrl+Super+P on the music app, Halo "mini player".
//   double-click or ⤢: the full app (the music scratchpad) · ×: close
//   drag: move (snaps to a corner) · scroll: volume · the line: seek
// The song's current lyric line shows under the title when lyrics are on.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.components
import qs.services
import qs.modules.island.content

PanelWindow {
    id: win
    required property var modelData          // its monitor (components/OnDemand.qml)
    screen: modelData
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool mine: Quickshell.screens.length <= 1 || (Hyprland.focusedMonitor?.name ?? "") === (monitor?.name ?? "")
    readonly property bool showing: MusicApp.pipVisible && mine
    property real shown: showing ? 1 : 0
    Behavior on shown { NumberAnimation { duration: Theme.reducedMotion ? 0 : Theme.motion.normal; easing.type: win.showing ? Easing.OutBack : Easing.InQuad } }

    visible: showing || shown > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "lumen-music-pip"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: card }

    readonly property var player: Media.active
    readonly property string lyric: (Lyrics.enabled && Lyrics.state === "synced") ? Lyrics.current : ""

    // corner geometry (clear of the bar at the top)
    readonly property string corner: MusicApp.pipCorner
    readonly property int gap: 20
    readonly property int topGap: 58
    function homeX(c) { return c[1] === "l" ? gap : width - card.width - gap; }
    function homeY(c) { return c[0] === "t" ? topGap : height - card.height - gap; }

    Item {
        id: card
        width: 360; height: win.lyric ? 126 : 108
        x: win.homeX(win.corner); y: win.homeY(win.corner)
        Behavior on x { enabled: !drag.drag.active; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        Behavior on y { enabled: !drag.drag.active; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        Behavior on height { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
        opacity: win.shown
        scale: 0.86 + 0.14 * win.shown
        transformOrigin: win.corner === "br" ? Item.BottomRight : win.corner === "bl" ? Item.BottomLeft : win.corner === "tl" ? Item.TopLeft : Item.TopRight

        RectangularShadow { anchors.fill: parent; radius: Theme.radius.lg; blur: 28; spread: 0; color: Theme.withAlpha(Theme.scrim, 0.45); offset.y: 6 }
        // the cover, far out of focus (as in the island)
        Rectangle { anchors.fill: parent; radius: Theme.radius.lg; color: Theme.surface }
        MediaGlow { anchors.fill: parent; radius: Theme.radius.lg; active: win.visible }
        Rectangle { anchors.fill: parent; radius: Theme.radius.lg; color: "transparent"; border.width: 1; border.color: Theme.border }

        // drag to move · double-click: the full app · scroll: volume
        MouseArea {
            id: drag
            anchors.fill: parent
            cursorShape: drag.drag.active ? Qt.ClosedHandCursor : Qt.ArrowCursor
            drag.target: card
            drag.threshold: 6
            onDoubleClicked: MusicApp.openPlayer()
            onReleased: if (drag.drag.active || Math.abs(card.x - win.homeX(win.corner)) > 2 || Math.abs(card.y - win.homeY(win.corner)) > 2) {
                MusicApp.pipCorner = (card.y + card.height / 2 < win.height / 2 ? "t" : "b") + (card.x + card.width / 2 < win.width / 2 ? "l" : "r");
                card.x = Qt.binding(() => win.homeX(win.corner));
                card.y = Qt.binding(() => win.homeY(win.corner));
            }
            onWheel: w => { if (win.player?.volumeSupported) win.player.volume = Math.max(0, Math.min(1, win.player.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05))); }
        }

        // cover
        Item {
            id: cover
            x: 12; y: 12; width: 84; height: 84
            Image { id: art; anchors.fill: parent; source: Media.artUrl; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(152, 152); asynchronous: true; visible: false }
            Item { id: artMask; anchors.fill: parent; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: Theme.radius.md } }
            Rectangle { anchors.fill: parent; radius: Theme.radius.md; color: Theme.withAlpha(Theme.text, 0.08)
                        LIcon { anchors.centerIn: parent; visible: !Media.artUrl; icon: "music_note"; size: 30; color: Theme.textMuted } }
            MultiEffect { anchors.fill: parent; source: art; maskEnabled: true; maskSource: artMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1; visible: !!Media.artUrl }
        }

        // what's playing
        Column {
            anchors { left: cover.right; leftMargin: 12; right: tools.left; rightMargin: 4; top: parent.top; topMargin: 12 }
            spacing: 1
            LText { width: parent.width; elide: Text.ElideRight; role: "bodyStrong"; text: Media.title }
            LText { width: parent.width; elide: Text.ElideRight; role: "caption"; color: Theme.textSecondary; text: Media.artist || Media.playerName(win.player) }
            LText { visible: win.lyric !== ""; width: parent.width; elide: Text.ElideRight; role: "caption"; color: track.ink; topPadding: 2; text: win.lyric }
        }
        // the full app · close
        Row {
            id: tools
            anchors { right: parent.right; rightMargin: 6; top: parent.top; topMargin: 6 }
            Btn { icon: "open_in_full"; size: 15; tip: "Open " + Media.playerName(win.player); onClicked: { MusicApp.closePip(); MusicApp.openPlayer(); } }
            Btn { icon: "close"; size: 16; tip: "Close"; onClicked: MusicApp.closePip() }
        }

        Transport { id: buttons; dot: 32; anchors { left: cover.right; leftMargin: 8; bottom: track.top; bottomMargin: 3 } }
        LText {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: buttons.verticalCenter }
            visible: Media.length > 0
            role: "caption"; color: Theme.textSecondary; font.features: ({ "tnum": 1 })
            text: Media.formatTime(track.position) + " / " + Media.formatTime(Media.length)
        }
        SeekLine { id: track; times: false; live: win.showing; anchors { left: cover.right; leftMargin: 12; right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 8 } }
    }

    component Btn: MouseArea {
        id: b
        property string icon
        property int size: 18
        property bool fill: false
        property string tip: ""
        width: size + 12; height: size + 12
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        opacity: enabled ? 1 : 0.35
        Rectangle { anchors.fill: parent; radius: width / 2; color: b.containsMouse ? Theme.withAlpha(Theme.text, 0.1) : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.motion.micro } } }
        LIcon { anchors.centerIn: parent; icon: b.icon; size: b.size; color: Theme.text; fill: b.fill ? 1 : 0 }
        scale: pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
        Rectangle {
            visible: b.containsMouse && b.tip !== ""
            anchors { top: parent.bottom; topMargin: 2; horizontalCenter: parent.horizontalCenter }
            width: bt.implicitWidth + 10; height: 18; radius: height / 2; z: 10
            color: Theme.withAlpha(Theme.scrim, 0.75)
            LText { id: bt; anchors.centerIn: parent; role: "caption"; color: Theme.onMedia; text: b.tip }
        }
    }
}

// Captures: every screenshot and recording, newest first, and what you can do with one.
import QtQuick
import Quickshell.Widgets
import QtMultimedia
import qs.theme
import qs.components
import qs.services

Item {
    id: root
    readonly property var shot: DesktopTools.selectedShot
    readonly property bool video: shot?.video ?? false
    Flow {
        id: capture
        width: parent.width; spacing: Theme.space.s2
        ToolButton { glyph: "screenshot_region"; label: "Take a picture"; onClicked: DesktopTools.capture("region") }
        ToolButton { glyph: "videocam"; label: Island.recording ? "Recording…" : "Record"; enabled: !Island.recording; onClicked: DesktopTools.record() }
    }
    Item {
        anchors { top: capture.bottom; topMargin: Theme.space.s4; left: parent.left; right: parent.right; bottom: parent.bottom }
        ListView {
            id: history
            width: DesktopTools.shots.length ? Math.min(180, parent.width * .3) : 0; height: parent.height
            clip: true; spacing: Theme.space.s2
            model: DesktopTools.shots
            delegate: HoverTarget {
                id: cell
                required property var modelData
                readonly property bool on: root.shot?.path === modelData.path
                width: history.width; height: 100; radius: Theme.radius.md
                Accessible.role: Accessible.Button; Accessible.name: (modelData.video ? "Recording " : "Screenshot ") + modelData.name
                onClicked: DesktopTools.selectedShot = modelData
                ClippingRectangle {
                    anchors { fill: parent; margins: 3 }
                    radius: Theme.radius.md - 3; color: Theme.surfaceElevated
                    Image { id: thumb; anchors.fill: parent; source: cell.modelData.video ? "" : cell.modelData.uri; sourceSize: Qt.size(360, 200); fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop; asynchronous: true
                            opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } } }
                    // a recording's own picture, made once (scripts/capture.py clip)
                    ToolsRequest { id: still; helper: DesktopTools.captureHelper; onResult: v => { if (v.thumb) { thumb.source = "file://" + v.thumb; time.text = Capture.length(v.seconds); } } }
                    Component.onCompleted: if (cell.modelData.video) still.start(["clip", cell.modelData.path])
                    Rectangle {
                        visible: cell.modelData.video
                        anchors { right: parent.right; bottom: parent.bottom; margins: 6 }
                        width: badge.implicitWidth + 12; height: 20; radius: height / 2; color: Theme.withAlpha(Theme.scrim, 0.7)
                        Row { id: badge; anchors.centerIn: parent; spacing: 3
                              LIcon { icon: "play_arrow"; fill: 1; size: 13; color: Theme.onMedia; anchors.verticalCenter: parent.verticalCenter }
                              LText { id: time; role: "caption"; color: Theme.onMedia; anchors.verticalCenter: parent.verticalCenter } }
                    }
                }
                Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 2; border.color: Theme.accent; opacity: cell.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } } }
            }
        }
        Item {
            id: detail
            anchors { left: history.right; leftMargin: Theme.space.s4; right: parent.right; top: parent.top; bottom: parent.bottom }
            visible: root.shot !== null
            ClippingRectangle {
                id: stage
                anchors { top: parent.top; left: parent.left; right: parent.right; bottom: cutter.visible ? cutter.top : filename.top; bottomMargin: Theme.space.s3 }
                radius: Theme.radius.md; color: Theme.bg
                AnimatedImage {
                    id: moving
                    anchors.fill: parent; fillMode: Image.PreserveAspectFit
                    visible: /\.gif$/i.test(root.shot?.path ?? "")
                    source: visible ? root.shot.uri : ""
                }
                Image {
                    id: picture
                    anchors { fill: parent; margins: Theme.space.s2 }
                    visible: !root.video && !moving.visible
                    source: visible && root.shot ? root.shot.uri : ""
                    sourceSize: Qt.size(1600, 1200)
                    fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false
                    LText { anchors.centerIn: parent; visible: parent.status === Image.Error; text: "This picture can't be opened"; color: Theme.textSecondary }
                }
                Loader { id: player; anchors.fill: parent; active: root.video && DesktopTools.open; sourceComponent: Component {
                    Item {
                        id: pl
                        readonly property alias media: media
                        MediaPlayer {
                            id: media
                            source: root.shot?.uri ?? ""
                            videoOutput: view
                            audioOutput: AudioOutput {}
                            onDurationChanged: { cutter.from = 0; cutter.to = duration; }
                            onMediaStatusChanged: if (mediaStatus === MediaPlayer.LoadedMedia) media.pause()      // shows the first frame, silently
                            // only what the trim keeps
                            onPositionChanged: if (playing && cutter.to > 0 && position >= cutter.to) { media.pause(); position = cutter.from; }
                        }
                        VideoOutput { id: view; anchors.fill: parent }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pl.toggle() }
                        function toggle() {
                            if (media.playing) { media.pause(); return; }
                            if (media.position < cutter.from || media.position >= cutter.to - 50) media.position = cutter.from;
                            media.play();
                        }
                        Rectangle {
                            anchors.centerIn: parent; width: 60; height: 60; radius: width / 2; color: Theme.withAlpha(Theme.scrim, 0.6)
                            opacity: media.playing ? 0 : 1; scale: media.playing && !Theme.reducedMotion ? 1.25 : 1
                            Behavior on opacity { NumberAnimation { duration: Theme.motion.normal } }
                            Behavior on scale { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized } }
                            LIcon { anchors.centerIn: parent; icon: "play_arrow"; fill: 1; size: 34; color: Theme.onMedia }
                        }
                    }
                } }
            }

            // ── trim: drag either end; the bright part is kept ──
            Item {
                id: cutter
                visible: root.video && total > 0
                anchors { left: parent.left; right: parent.right; bottom: filename.top; bottomMargin: Theme.space.s3 }
                height: 34
                readonly property var media: player.item?.media ?? null
                readonly property real total: media?.duration ?? 0
                property real from: 0
                property real to: 0
                readonly property bool cut: from > 50 || to < total - 50
                readonly property real room: width - 24
                function px(t) { return 12 + (total > 0 ? t / total : 0) * room; }
                function time(x) { return Math.max(0, Math.min(1, (x - 12) / room)) * total; }
                Rectangle { x: 12; width: cutter.room; anchors.verticalCenter: parent.verticalCenter; height: 26; radius: Theme.radius.sm; color: Theme.withAlpha(Theme.text, 0.08) }
                Rectangle { x: cutter.px(cutter.from); width: cutter.px(cutter.to) - x; anchors.verticalCenter: parent.verticalCenter; height: 26; color: Theme.withAlpha(Theme.accent, cutter.cut ? 0.28 : 0.12); Behavior on color { ColorAnimation { duration: Theme.motion.micro } } }
                Rectangle { x: cutter.px(cutter.media?.position ?? 0) - 1; width: 2; anchors.verticalCenter: parent.verticalCenter; height: 26; color: Theme.text }
                MouseArea { x: 12; width: cutter.room; height: parent.height; cursorShape: Qt.PointingHandCursor
                            function go(m) { cutter.media.position = cutter.time(m.x + 12); }
                            onPressed: m => go(m); onPositionChanged: m => { if (pressed) go(m); } }
                component End: Rectangle {
                    id: end
                    property bool first
                    x: cutter.px(first ? cutter.from : cutter.to) - (first ? width : 0)
                    width: 12; height: 34; radius: 4; color: Theme.accent
                    scale: grip.containsMouse || grip.pressed ? 1.12 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
                    Rectangle { anchors.centerIn: parent; width: 2; height: 12; radius: 1; color: Theme.accentInk }
                    MouseArea {
                        id: grip
                        anchors { fill: parent; margins: -8 }
                        hoverEnabled: true; preventStealing: true; cursorShape: Qt.SizeHorCursor
                        onPositionChanged: m => {
                            if (!pressed) return;
                            const t = cutter.time(mapToItem(cutter, m.x, m.y).x);
                            if (end.first) cutter.from = Math.min(t, cutter.to - 300); else cutter.to = Math.max(t, cutter.from + 300);
                            cutter.media.pause(); cutter.media.position = end.first ? cutter.from : cutter.to;
                        }
                    }
                }
                End { first: true }
                End { first: false }
            }

            LText { id: filename; anchors { left: parent.left; right: parent.right; bottom: actions.top; bottomMargin: Theme.space.s3 }
                    role: "bodyStrong"; elide: Text.ElideMiddle; textFormat: Text.PlainText
                    text: !root.shot ? "" : root.video && cutter.total > 0 ? Capture.length((cutter.to - cutter.from) / 1000) + (cutter.cut ? " of " + Capture.length(cutter.total / 1000) : "") + "   " + DesktopTools.size(root.shot.size ?? 0) : root.shot.name }
            Flow {
                id: actions
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                spacing: Theme.space.s2
                readonly property string path: root.shot?.path ?? ""
                readonly property bool free: !DesktopTools.imageBusy && !DesktopTools.clipBusy
                readonly property var part: cutter.cut ? [cutter.from / 1000, cutter.to / 1000] : []
                ToolButton { visible: !root.video && !moving.visible; glyph: "draw"; label: "Mark up"; primary: true; onClicked: { const p = actions.path; DesktopTools.hide(); Markup.open(p); } }
                ToolButton { visible: !root.video && !moving.visible; glyph: "content_copy"; label: "Copy image"; enabled: actions.free; onClicked: DesktopTools.imageAction("copy-image") }
                ToolButton { visible: !root.video && !moving.visible; glyph: "document_scanner"; label: "Copy text"; enabled: actions.free; onClicked: DesktopTools.imageAction("ocr") }
                ToolButton { visible: root.video && cutter.cut; glyph: "content_cut"; label: "Save trimmed copy"; primary: true; enabled: actions.free; onClicked: DesktopTools.clipAction("trim", actions.path, ...actions.part) }
                ToolButton { visible: root.video; glyph: "gif_box"; label: "Make a GIF"; enabled: actions.free; onClicked: DesktopTools.clipAction("gif", actions.path, ...actions.part) }
                ToolButton { visible: root.video || moving.visible; glyph: "content_copy"; label: "Copy file"; enabled: actions.free; onClicked: DesktopTools.clipAction("copy-file", actions.path) }
                ToolButton { glyph: "inventory_2"; label: "Add to shelf"; onClicked: DropZone.run("shelve", [actions.path]) }
                ToolButton { glyph: "folder_open"; label: "Open folder"; onClicked: DesktopTools.openPath(actions.path.replace(/\/[^\/]+$/, "")) }
                ToolButton { glyph: "delete"; label: "Move to Bin"; enabled: actions.free; onClicked: DesktopTools.clipAction("bin", actions.path) }
            }
        }
        EmptyState {
            anchors.centerIn: parent; width: Math.min(360, parent.width)
            visible: !DesktopTools.shots.length && !root.shot
            icon: "screenshot_monitor"; title: DesktopTools.loadingShots ? "Loading captures…" : "No captures yet"
        }
    }
}

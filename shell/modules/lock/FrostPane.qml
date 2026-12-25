// Frosted glass for the lock screen. The lock surface sits above the
// compositor's blur, so the shell makes its own: `frost` is a heavily
// blurred copy of the backdrop, and each pane shows exactly the slice of it
// that lies underneath — real frosted glass, not a flat tint.
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.theme

Item {
    id: root
    required property Item frost
    property real radius: Theme.radius.lg
    property color tint: Theme.withAlpha(Theme.scrim, 0.34)     // dark in every theme: the wallpaper behind is darkened too
    property color edge: Theme.withAlpha(Theme.onMedia, 0.1)
    default property alias content: inner.data

    // This pane's rectangle in frost's coordinates. The dependency list makes
    // it re-evaluate whenever this pane or its containers move.
    readonly property rect area: {
        x; y; width; height;
        parent?.x; parent?.y; parent?.width;
        parent?.parent?.x; parent?.parent?.y;
        frost.width; frost.height;
        const p = mapToItem(frost, 0, 0);
        return Qt.rect(p.x, p.y, width, height);
    }

    RectangularShadow {
        anchors.fill: parent
        radius: root.radius
        offset.y: 10
        blur: 36
        color: Qt.rgba(0, 0, 0, 0.28)
        cached: true
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"

        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: root.frost
            sourceRect: root.area
            live: true
        }
        Rectangle { anchors.fill: parent; color: root.tint }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: 1
        border.color: root.edge
    }

    Item { id: inner; anchors.fill: parent }
}

// A round piece of another item (the capture overlay's loupe).
import QtQuick
import QtQuick.Effects

MultiEffect {
    id: root
    maskEnabled: true
    maskSource: hole
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1
    Item { id: hole; anchors.fill: parent; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: width / 2 } }
}

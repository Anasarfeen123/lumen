// The pages of one section, side by side under its title (Settings, AmazeCC).
//   SectionTabs { tabs: [{ id, label }]; current: "…"; onPicked: id => … }
import QtQuick
import qs.theme

Row {
    id: root
    property var tabs: []
    property string current: ""
    signal picked(string id)
    visible: tabs.length > 1
    Repeater {
        model: root.tabs.length > 1 ? root.tabs : []
        delegate: HoverTarget {
            id: tab
            required property var modelData
            readonly property bool on: root.current === modelData.id
            width: tabText.implicitWidth + Theme.space.s3 * 2; height: 36; radius: Theme.radius.sm
            activeFocusOnTab: true
            Accessible.role: Accessible.PageTab
            Accessible.name: modelData.label
            onClicked: root.picked(modelData.id)
            Keys.onReturnPressed: root.picked(modelData.id)
            Keys.onSpacePressed: root.picked(modelData.id)
            LText { id: tabText; anchors.centerIn: parent; role: tab.on ? "bodyStrong" : "body"; text: tab.modelData.label; color: tab.on ? Theme.text : Theme.textSecondary }
            Rectangle { visible: tab.on; anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } width: tabText.implicitWidth; height: 2; radius: height / 2; color: Theme.accent }
        }
    }
}

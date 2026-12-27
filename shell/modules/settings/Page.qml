// A settings page: groups stacked with consistent rhythm; scrolls when taller
// than the window. Its name and tabs are drawn by SettingsWindow.
import QtQuick
import qs.theme
import qs.components

Flickable {
    id: root
    default property alias content: col.data

    contentHeight: col.implicitHeight + Theme.space.s3 + Theme.space.s8
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    SmoothScroll { view: root }

    Column {
        id: col
        x: Theme.space.s8
        y: Theme.space.s3
        width: root.width - Theme.space.s8 * 2
        spacing: Theme.space.s6
    }

}

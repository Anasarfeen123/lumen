// Lumen Settings — a real app window (Super+I). Frosted sidebar of pages,
// large content area; page changes slide and fade (motion-normal).
//   ↑/↓ change section, ←/→ its tabs · Esc closes · Ctrl+W closes
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services
import "pages"

FloatingWindow {
    id: win
    title: "Lumen Settings"
    visible: SettingsState.open
    implicitWidth: 1020
    implicitHeight: 760
    minimumSize: Qt.size(820, 560)
    color: Theme.withAlpha(Theme.bg, 0.86)

    // Closing the window (Super+Q, ×) keeps the state in sync — but only once
    // it has really been on screen (creation can report a transient "hidden")
    property bool shownOnce: false
    onVisibleChanged: {
        if (visible) shownOnce = true;
        else if (shownOnce) { shownOnce = false; SettingsState.open = false; }
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: SettingsState.open = false
        Keys.onPressed: event => {
            const ps = SettingsState.sections, i = ps.indexOf(SettingsState.section);
            const tabs = SettingsState.section.pages, t = tabs.indexOf(SettingsState.page);
            if (event.key === Qt.Key_Down && i < ps.length - 1) SettingsState.openSection(ps[i + 1]);
            else if (event.key === Qt.Key_Up && i > 0) SettingsState.openSection(ps[i - 1]);
            else if (event.key === Qt.Key_Right && t < tabs.length - 1) SettingsState.page = tabs[t + 1];
            else if (event.key === Qt.Key_Left && t > 0) SettingsState.page = tabs[t - 1];
            else if (event.key === Qt.Key_W && event.modifiers & Qt.ControlModifier) SettingsState.open = false;
            else if (event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier) searchInput.forceActiveFocus();
            else return;
            event.accepted = true;
        }

        // ── Sidebar ──
        Rectangle {
            id: sidebar
            width: 244
            anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
            color: Theme.withAlpha(Theme.surface, 0.55)
            Rectangle {
                anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                width: 1
                color: Theme.border
            }

            // Fixed header: logo and search
            Column {
                id: navHead
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: Theme.space.s4; topMargin: Theme.space.s6 }
                spacing: 2

                Row {
                    spacing: Theme.space.s2
                    leftPadding: Theme.space.s2
                    bottomPadding: Theme.space.s5
                    LumenLogo { size: 30 }
                    LText { height: 30; verticalAlignment: Text.AlignVCenter; role: "heading"; text: "Settings" }
                }

                // Search: filters pages by name and keywords; Enter opens the first
                Rectangle {
                    width: sidebar.width - Theme.space.s4 * 2
                    height: 34
                    radius: height / 2
                    color: Theme.surfaceElevated
                    border.width: 1
                    border.color: searchInput.activeFocus ? Theme.accent : Theme.border
                    LIcon { id: searchGlyph; anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                            icon: "search"; size: Theme.size.iconSmall; color: Theme.textMuted }
                    TextInput {
                        id: searchInput
                        anchors { left: searchGlyph.right; leftMargin: Theme.space.s2; right: parent.right; rightMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                        color: Theme.text
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.size.body
                        clip: true
                        onTextChanged: SettingsState.search = text
                        Keys.onReturnPressed: if (SettingsState.visibleSections.length > 0) SettingsState.openSection(SettingsState.visibleSections[0])
                        Keys.onEscapePressed: event => { if (text !== "") { text = ""; event.accepted = true; } else event.accepted = false; }
                        LText { visible: parent.text === ""; color: Theme.textMuted; text: "Search"; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
                Item { width: 1; height: Theme.space.s2 }
            }

            // The sections; scrolls when the window is short. The current
            // page is kept in view (↑/↓ from the keyboard).
            Flickable {
                id: nav
                anchors { top: navHead.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: Theme.space.s4; rightMargin: Theme.space.s4 }
                contentHeight: navList.height + Theme.space.s4
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                Behavior on contentY { enabled: !nav.moving; NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveStandard } }

                property Item current: null     // the selected page's row
                onContentHeightChanged: reveal(current)
                onHeightChanged: reveal(current)
                function reveal(item) {
                    if (!item || height <= 0) return;
                    const y = item.mapToItem(navList, 0, 0).y, pad = 24;
                    if (y < contentY + pad) contentY = Math.max(0, y - pad);
                    else if (y + item.height > contentY + height - pad) contentY = Math.min(contentHeight - height, y + item.height - height + pad);
                }

                Column {
                    id: navList
                    width: nav.width
                    spacing: 2

                    Repeater {
                        model: SettingsState.visibleSections
                        delegate: Column {
                            id: navRow
                            required property var modelData
                            required property int index
                            readonly property bool on: SettingsState.section.id === modelData.id
                            width: navList.width
                            onOnChanged: if (on) { nav.current = navRow; Qt.callLater(() => nav.reveal(navRow)); }
                            Component.onCompleted: if (on) nav.current = navRow

                            HoverTarget {
                                width: navRow.width
                                height: 38
                                radius: Theme.radius.sm
                                highlighted: navRow.on
                                onClicked: SettingsState.openSection(navRow.modelData)

                                Row {
                                    anchors { left: parent.left; leftMargin: Theme.space.s3; verticalCenter: parent.verticalCenter }
                                    spacing: Theme.space.s3
                                    LIcon { icon: navRow.modelData.icon; size: Theme.size.iconSmall; fill: navRow.on ? 1 : 0; color: navRow.on ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                    LText { role: navRow.on ? "bodyStrong" : "body"; text: navRow.modelData.label; color: navRow.on ? Theme.text : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                                }
                            }
                        }
                    }
                }
            }

            // A hairline where the list scrolls under the header
            Rectangle {
                anchors { top: nav.top; left: nav.left; right: nav.right }
                height: 1
                color: Theme.border
                opacity: nav.contentY > 1 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motion.micro } }
            }
        }

        // ── Content ──
        Item {
            id: contentArea
            anchors { top: parent.top; bottom: parent.bottom; left: sidebar.right; right: parent.right }
            clip: true

            // The section's name and its tabs; the page scrolls under them
            Column {
                id: head
                anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: Theme.space.s6; leftMargin: Theme.space.s8; rightMargin: Theme.space.s8 }
                spacing: Theme.space.s3
                LText { role: "panelTitle"; text: SettingsState.section.label }
                Row {
                    id: tabRow
                    visible: SettingsState.section.pages.length > 1
                    x: -Theme.space.s3
                    Repeater {
                        model: SettingsState.section.pages.length > 1 ? SettingsState.section.pages.map(id => SettingsState.pages.find(p => p.id === id)) : []
                        delegate: HoverTarget {
                            id: tab
                            required property var modelData
                            readonly property bool on: SettingsState.page === modelData.id
                            width: tabText.implicitWidth + Theme.space.s3 * 2; height: 36; radius: Theme.radius.sm
                            Accessible.name: modelData.label
                            onClicked: SettingsState.page = modelData.id
                            LText { id: tabText; anchors.centerIn: parent; role: tab.on ? "bodyStrong" : "body"; text: tab.modelData.label; color: tab.on ? Theme.text : Theme.textSecondary }
                            Rectangle { visible: tab.on; anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } width: tabText.implicitWidth; height: 2; radius: 1; color: Theme.accent }
                        }
                    }
                }
            }
            Rectangle {
                anchors { top: pageLoader.top; left: parent.left; right: parent.right }
                height: 1; color: Theme.border; z: 1
                visible: (pageLoader.item?.contentY ?? 0) > 1
            }

            Loader {
                id: pageLoader
                anchors { top: head.bottom; topMargin: Theme.space.s3; bottom: parent.bottom; left: parent.left; right: parent.right }
                property string shown: SettingsState.page
                sourceComponent: ({
                    appearance: appearanceC, wallpaper: wallpaperC, bar: barC, display: displayC,
                    sound: soundC, faceid: faceC, power: powerC, keyboard: keyboardC, about: aboutC,
                    windows: windowsC, notifications: notificationsC, network: networkC, bluetooth: bluetoothC, lock: lockC, ai: aiC, "ai-models": aiModelsC, accounts: accountsC, updates: updatesC, system: systemC, security: securityC, phone: phoneC, whatsapp: whatsappC, findmy: findmyC, amazecc: amazeccC, notes: notesC, mouse: mouseC, apps: appsC, advanced: advancedC, backup: backupC
                })[shown] ?? appearanceC

                // Slide + fade between pages
                opacity: 1
                transform: Translate { id: shift; y: 0 }
                Connections { target: SettingsState; function onPageChanged() { swap.restart(); } }
                SequentialAnimation {
                    id: swap
                    NumberAnimation { target: pageLoader; property: "opacity"; to: 0; duration: Theme.reducedMotion ? 0 : 90 }
                    ScriptAction { script: { pageLoader.shown = SettingsState.page; shift.y = 14; } }
                    ParallelAnimation {
                        NumberAnimation { target: pageLoader; property: "opacity"; to: 1; duration: Theme.motion.normal }
                        NumberAnimation { target: shift; property: "y"; to: 0; duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
                    }
                }
            }
        }
    }

    Component { id: appearanceC; AppearancePage {} }
    Component { id: wallpaperC; WallpaperPage {} }
    Component { id: barC; BarPage {} }
    Component { id: displayC; DisplayPage {} }
    Component { id: soundC; SoundPage {} }
    Component { id: faceC; FaceIdPage {} }
    Component { id: powerC; PowerPage {} }
    Component { id: keyboardC; KeyboardPage {} }
    Component { id: aboutC; AboutPage {} }
    Component { id: windowsC; WindowsPage {} }
    Component { id: notificationsC; NotificationsPage {} }
    Component { id: networkC; NetworkPage {} }
    Component { id: bluetoothC; BluetoothPage {} }
    Component { id: lockC; LockPage {} }
    Component { id: aiC; AiPage {} }
    Component { id: aiModelsC; AiModelsPage {} }
    Component { id: updatesC; UpdatesPage {} }
    Component { id: systemC; SystemPage {} }
    Component { id: securityC; SecurityPage {} }
    Component { id: phoneC; PhonePage {} }
    Component { id: accountsC; AccountsPage {} }
    Component { id: whatsappC; WhatsAppPage {} }
    Component { id: findmyC; FindMyPage {} }
    Component { id: amazeccC; AmazeccPage {} }
    Component { id: notesC; NotesPage {} }
    Component { id: mouseC; MousePage {} }
    Component { id: appsC; AppsPage {} }
    Component { id: advancedC; AdvancedPage {} }
    Component { id: backupC; BackupPage {} }
}

// What one desktop widget shows. `u` is its size: every length and letter is multiplied
// by it (a scaled picture of the widget would be blurry). On a picture, so onMedia on
// scrim, never the theme's own text colours.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components
import qs.services

Item {
    id: face
    property string kind: ""
    property string look: ""
    property real u: 1
    property bool live: true            // can be seen: nothing is sampled otherwise
    readonly property bool bare: kind === "clock"
    readonly property real pad: bare ? 0 : 18 * u
    property bool overLight: false      // a bright part of the picture behind letters that have no card
    property bool shaded: true
    readonly property bool dark: overLight && bare && look !== "dial"
    readonly property color ink: dark ? Theme.scrim : Theme.onMedia
    readonly property color soft: Theme.withAlpha(ink, 0.78)

    width: (body.item?.implicitWidth ?? 0) + pad * 2
    height: (body.item?.implicitHeight ?? 0) + pad * 2

    component T: Text {
        property real size: 14
        color: face.ink; textFormat: Text.PlainText
        font.family: Theme.fontUi; font.pixelSize: Math.round(size * face.u)
    }
    component Glyph: LIcon { property real at: 20; size: Math.round(at * face.u); color: face.ink }
    component Press: MouseArea {
        id: press
        property string icon
        property string label
        property real dot: 36
        property bool strong: false
        width: dot * face.u; height: width
        cursorShape: Qt.PointingHandCursor; hoverEnabled: true
        Accessible.role: Accessible.Button; Accessible.name: label
        scale: pressed && !Theme.reducedMotion ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: Theme.motion.micro; easing.type: Easing.OutCubic } }
        Rectangle { anchors.fill: parent; radius: height / 2
                    color: Theme.withAlpha(Theme.onMedia, (press.strong ? 0.2 : 0) + (press.containsMouse ? 0.12 : 0)) }
        Glyph { anchors.centerIn: parent; icon: press.icon; at: press.dot * 0.6; fill: 1 }
    }

    // The card: frosted dark glass (Hyprland blurs what's behind), lit from above. Weather
    // takes the colours of its sky, music those of the cover.
    readonly property var sky: {
        const c = Weather.now?.code ?? 3, day = Weather.now?.isDay !== false;       // dark enough for white text (4.5:1)
        if (c >= 95) return ["#1f1c33", "#3b3552"];
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return ["#394e63", "#4a5f73"];
        if (c >= 51) return ["#1e3246", "#365068"];
        if (c >= 3) return day ? ["#3f5163", "#495b6c"] : ["#1a212e", "#2f394a"];
        return day ? ["#1a5592", "#28608f"] : ["#12173a", "#2f2f63"];
    }
    readonly property color hueA: kind === "weather" && Weather.ready ? Theme.withAlpha(Qt.color(sky[0]), 0.88)
                                : kind === "music" && Media.present && Media.hasTint ? Theme.withAlpha(Qt.darker(Media.tint, 3.2), 0.82) : Theme.withAlpha(Theme.scrim, 0.6)
    readonly property color hueB: kind === "weather" && Weather.ready ? Theme.withAlpha(Qt.color(sky[1]), 0.88)
                                : kind === "music" && Media.present && Media.hasTint ? Theme.withAlpha(Qt.darker(Media.tint, 5), 0.84) : Theme.withAlpha(Theme.scrim, 0.74)
    Rectangle {
        id: card
        anchors.fill: parent
        visible: !face.bare
        radius: Theme.radius.lg * Math.max(1, face.u)
        property color a: face.hueA
        property color b: face.hueB
        Behavior on a { ColorAnimation { duration: Theme.motion.large * 2 } }
        Behavior on b { ColorAnimation { duration: Theme.motion.large * 2 } }
        gradient: Gradient { GradientStop { position: 0; color: card.a } GradientStop { position: 1; color: card.b } }
        Rectangle {     // light along the top edge
            anchors.fill: parent; radius: parent.radius
            gradient: Gradient { GradientStop { position: 0; color: Theme.withAlpha(Theme.onMedia, 0.1) } GradientStop { position: 0.45; color: "transparent" } }
            border.width: 1; border.color: Theme.withAlpha(Theme.onMedia, 0.14)
        }
    }
    Loader {
        id: body
        x: face.pad; y: face.pad
        sourceComponent: ({ clock: face.look === "dial" ? dial : face.look === "stacked" ? stacked : large, weather, music: face.look === "cover" ? cover : music, today, calendar, system })[face.kind] ?? null
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }

    // letters straight on the wallpaper keep a soft shadow
    component Shade: MultiEffect { shadowEnabled: face.shaded && !face.dark; shadowColor: Theme.scrim; shadowBlur: 0.8; shadowOpacity: 0.55; shadowVerticalOffset: 2; shadowHorizontalOffset: 0 }

    Component {
        id: large
        Column {
            layer.enabled: true; layer.effect: Shade {}
            T { text: Qt.formatDate(clock.date, "dddd, d MMMM"); size: 22; font.weight: Font.Medium; color: Theme.withAlpha(face.ink, 0.9) }
            Row {
                RollingClock { id: big; pixelSize: Math.round(112 * face.u); weight: 280; color: face.ink; showPeriod: false }
                T { visible: Theme.clock12h; anchors.bottom: big.bottom; bottomPadding: 22 * face.u; leftPadding: 8 * face.u; text: Theme.timePeriod(clock.date); size: 26; color: face.soft }
            }
        }
    }
    Component {
        id: stacked
        Column {
            readonly property var parts: Theme.timeDigits(clock.date).split(":")
            spacing: -34 * face.u
            layer.enabled: true; layer.effect: Shade {}
            Repeater {
                model: 2
                T { required property int index
                    text: String(parent.parts[index] ?? "").padStart(2, "0"); size: 132; lineHeight: 0.95
                    font.variableAxes: ({ "wght": index === 0 ? 620 : 260, "ROND": 100 }); font.letterSpacing: -5 * face.u; font.features: ({ "tnum": 1 }) }
            }
            Item { width: 1; height: 40 * face.u }
            T { text: Qt.formatDate(clock.date, "ddd d MMMM"); size: 20; font.weight: Font.Medium; color: Theme.withAlpha(face.ink, 0.9) }
        }
    }
    Component {
        id: dial
        Item {
            id: d
            implicitWidth: 220 * face.u; implicitHeight: implicitWidth
            readonly property real c: implicitWidth / 2
            Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.withAlpha(Theme.scrim, 0.55); border.width: 1; border.color: Theme.withAlpha(Theme.onMedia, 0.14) }
            Repeater {
                model: 12
                Rectangle {
                    required property int index
                    readonly property bool quarter: index % 3 === 0
                    id: mark; width: (quarter ? 3 : 2) * face.u; height: (quarter ? 12 : 6) * face.u; radius: width / 2
                    x: d.c - width / 2; y: 12 * face.u
                    color: Theme.withAlpha(Theme.onMedia, quarter ? 0.9 : 0.45)
                    transform: Rotation { origin.x: mark.width / 2; origin.y: d.c - 12 * face.u; angle: mark.index * 30 }
                }
            }
            T { anchors.horizontalCenter: parent.horizontalCenter; y: d.c + 26 * face.u; text: Qt.formatDate(clock.date, "ddd d"); size: 15; color: face.soft }
            component Hand: Rectangle {
                id: arm
                property real reach
                property real angle
                width: 6 * face.u; height: reach * face.u; radius: width / 2; antialiasing: true
                x: d.c - width / 2; y: d.c - height + width / 2
                property real shown: face.live ? angle : 0          // sweeps up from 12 as it appears
                Behavior on shown { enabled: !Theme.reducedMotion; RotationAnimation { duration: 900; direction: RotationAnimation.Shortest; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                transform: Rotation { origin.x: arm.width / 2; origin.y: arm.height - arm.width / 2; angle: arm.shown }
            }
            Hand { reach: 58; color: face.ink; angle: (clock.hours % 12) * 30 + clock.minutes / 2 }
            Hand { reach: 86; width: 4 * face.u; color: Theme.accent; angle: clock.minutes * 6 }
            Rectangle { anchors.centerIn: parent; width: 10 * face.u; height: width; radius: width / 2; color: face.ink }
        }
    }
    Component {
        id: weather
        Column {

            spacing: 14 * face.u
            Row {
                id: skyNow
                spacing: 12 * face.u
                Glyph { icon: Weather.ready ? Weather.icon(Weather.now.code, Weather.now.isDay) : "cloud_off"; at: 44; fill: 1; anchors.verticalCenter: parent.verticalCenter }
                T { visible: Weather.ready; text: Math.round(Weather.now?.temp ?? 0) + "°"; size: 44; font.weight: Font.Light; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    T { text: Weather.ready ? Weather.describe(Weather.now.code) : Weather.place ? "No forecast yet" : "No city chosen"; size: 15; font.weight: Font.DemiBold }
                    T { text: Weather.place ? Weather.place.name.replace(/,.*$/, "") : "Set it in the planner"; size: 13; color: face.soft }
                }
            }
            Row {
                visible: face.look !== "now" && Weather.days.length > 1
                readonly property real cell: Math.max(skyNow.implicitWidth, 200 * face.u) / 4
                Repeater {
                    model: face.look === "now" ? [] : Weather.days.slice(1, 5)
                    Column {
                        required property var modelData
                        width: parent.cell
                        spacing: 5 * face.u
                        T { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(new Date(modelData.date + "T12:00"), "ddd"); size: 13; color: face.soft }
                        Glyph { anchors.horizontalCenter: parent.horizontalCenter; icon: Weather.icon(modelData.code, true); at: 22; fill: 1 }
                        T { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.max) + "°"; size: 14; font.weight: Font.DemiBold }
                        T { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.min) + "°"; size: 13; color: face.soft }
                    }
                }
            }
        }
    }
    component Cover: ClippingRectangle {
        radius: Theme.radius.md; color: Theme.withAlpha(Theme.onMedia, 0.1)
        Glyph { anchors.centerIn: parent; visible: !Media.artUrl; icon: "music_note"; at: parent.width / face.u * 0.4; color: face.soft }
        // leans back while paused, comes forward with the music
        scale: Media.playing || Theme.reducedMotion ? 1 : 0.93
        Behavior on scale { NumberAnimation { duration: Theme.motion.large; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } }
        Image { anchors.fill: parent; source: Media.artUrl; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(parent.width * 2, parent.height * 2); asynchronous: true
                opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.motion.large } } }
    }
    component Buttons: Row {
        spacing: 6 * face.u
        Press { icon: "skip_previous"; label: "Previous"; onClicked: Media.active?.previous(); anchors.verticalCenter: parent.verticalCenter }
        Press { icon: Media.playing ? "pause" : "play_arrow"; label: Media.playing ? "Pause" : "Play"; dot: 42; strong: true; onClicked: Media.toggle() }
        Press { icon: "skip_next"; label: "Next"; onClicked: Media.active?.next(); anchors.verticalCenter: parent.verticalCenter }
    }
    Component {
        id: music
        Row {
            spacing: 14 * face.u
            Cover { width: 84 * face.u; height: width }
            Column {
                width: 210 * face.u; anchors.verticalCenter: parent.verticalCenter
                T { width: parent.width; elide: Text.ElideRight; text: Media.title || "Nothing playing"; size: 15; font.weight: Font.DemiBold }
                T { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: Media.artist; size: 13; color: face.soft }
                Item { width: 1; height: 6 * face.u; visible: Media.present }
                Buttons { x: -6 * face.u; visible: Media.present }
            }
        }
    }
    Component {
        id: cover
        Column {
            spacing: 10 * face.u
            Cover { width: 220 * face.u; height: width }
            T { width: 220 * face.u; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: Media.title || "Nothing playing"; size: 15; font.weight: Font.DemiBold }
            T { width: 220 * face.u; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; visible: text !== ""; text: Media.artist; size: 13; color: face.soft }
            Buttons { anchors.horizontalCenter: parent.horizontalCenter; visible: Media.present }
        }
    }
    Component {
        id: today
        Column {
            id: list
            readonly property real w: 270 * face.u
            readonly property var events: Planner.upcoming.slice(0, 3)
            readonly property var todos: Planner.todos.map((t, i) => ({ text: t.text, done: t.done, i })).filter(t => !t.done).slice(0, 5)
            width: w; spacing: 10 * face.u
            T { visible: !list.events.length && !list.todos.length; width: list.w; text: "Nothing on"; size: 15; color: face.soft }
            Repeater {
                model: list.events
                Row {
                    required property var modelData
                    spacing: 10 * face.u
                    Rectangle { width: 3 * face.u; height: 32 * face.u; radius: width / 2; color: Theme.withAlpha(Theme.onMedia, 0.5); anchors.verticalCenter: parent.verticalCenter }
                    Column {
                        T { width: list.w - 14 * face.u; elide: Text.ElideRight; text: modelData.title; size: 15; font.weight: Font.DemiBold }
                        T { text: Planner.whenLabel(modelData.when, modelData.allDay); size: 13; color: face.soft }
                    }
                }
            }
            Repeater {
                model: list.todos
                MouseArea {
                    id: todo
                    required property var modelData
                    width: list.w; height: 26 * face.u
                    cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    Accessible.role: Accessible.CheckBox; Accessible.name: modelData.text
                    property bool ticked: false
                    onClicked: if (!ticked) { ticked = true; gone.start(); }
                    // ticked first, then it folds away
                    SequentialAnimation {
                        id: gone
                        PauseAnimation { duration: 420 }
                        ParallelAnimation {
                            NumberAnimation { target: todo; property: "height"; to: 0; duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveEmphasized }
                            NumberAnimation { target: todo; property: "opacity"; to: 0; duration: Theme.motion.micro }
                        }
                        ScriptAction { script: Planner.toggleTodo(todo.modelData.i) }
                    }
                    Rectangle { id: tick; width: 18 * face.u; height: width; radius: 5 * face.u; anchors.verticalCenter: parent.verticalCenter
                                color: todo.ticked ? Theme.accent : Theme.withAlpha(Theme.onMedia, todo.containsMouse ? 0.2 : 0); border.width: todo.ticked ? 0 : 1.5; border.color: face.soft
                                Behavior on color { ColorAnimation { duration: Theme.motion.micro } }
                                LIcon { anchors.centerIn: parent; icon: "check"; size: Math.round(14 * face.u); color: Theme.accentInk; scale: todo.ticked ? 1 : 0
                                        Behavior on scale { NumberAnimation { duration: Theme.motion.normal; easing.type: Easing.Bezier; easing.bezierCurve: Theme.curveOvershoot } } } }
                    T { anchors { left: tick.right; leftMargin: 10 * face.u; right: parent.right; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: modelData.text; size: 14; font.strikeout: todo.ticked; opacity: todo.ticked ? 0.6 : 1 }
                }
            }
        }
    }
    Component {
        id: calendar
        Column {
            id: month
            readonly property int day: clock.date.getDate()
            readonly property int inYear: clock.date.getFullYear()
            readonly property int inMonth: clock.date.getMonth()
            readonly property int before: (new Date(inYear, inMonth, 1).getDay() + 6) % 7        // weeks start on Monday
            readonly property int days: new Date(inYear, inMonth + 1, 0).getDate()
            readonly property var busy: Planner.upcoming.map(e => new Date(e.when)).filter(d => d.getMonth() === inMonth && d.getFullYear() === inYear).map(d => d.getDate())
            spacing: 8 * face.u
            T { text: Qt.formatDate(clock.date, "MMMM"); size: 17; font.weight: Font.DemiBold; leftPadding: 8 * face.u }
            Grid {
                columns: 7
                Repeater {
                    model: ["M", "T", "W", "T", "F", "S", "S"]
                    T { required property string modelData; width: 32 * face.u; height: 24 * face.u; horizontalAlignment: Text.AlignHCenter; text: modelData; size: 12; color: face.soft }
                }
                Repeater {
                    model: month.before + month.days
                    Item {
                        required property int index
                        readonly property int n: index - month.before + 1
                        readonly property bool now: n === month.day
                        width: 32 * face.u; height: 30 * face.u
                        Rectangle { anchors.centerIn: parent; visible: parent.now; width: 28 * face.u; height: width; radius: width / 2; color: Theme.accent }
                        T { anchors.centerIn: parent; visible: parent.n > 0; text: parent.n; size: 13; font.weight: parent.now ? Font.Bold : Font.Normal; color: parent.now ? Theme.accentInk : face.ink }
                        Rectangle { visible: month.busy.includes(parent.n) && !parent.now; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } width: 4 * face.u; height: width; radius: width / 2; color: face.ink }
                    }
                }
            }
        }
    }
    component Ring: Column {
        id: ring
        property real value: 0
        property string icon
        property string label
        readonly property real r: 26 * face.u
        // fills as it appears; after that small, short steps (whole percents), so it costs nothing while steady
        property real shown: face.live ? Math.round(value * 100) / 100 : 0
        property bool filled: false
        Timer { interval: 1200; running: face.live && !ring.filled; onTriggered: ring.filled = true }
        Behavior on shown { enabled: !Theme.reducedMotion; NumberAnimation { duration: ring.filled ? 200 : 900; easing.type: Easing.OutCubic } }
        spacing: 6 * face.u
        Item {
            width: 60 * face.u; height: width; anchors.horizontalCenter: parent.horizontalCenter
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath { fillColor: "transparent"; strokeColor: Theme.withAlpha(Theme.onMedia, 0.16); strokeWidth: 5 * face.u
                            PathAngleArc { centerX: 30 * face.u; centerY: 30 * face.u; radiusX: ring.r; radiusY: ring.r; startAngle: 0; sweepAngle: 360 } }
                ShapePath { fillColor: "transparent"; strokeColor: face.ink; strokeWidth: 5 * face.u; capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: 30 * face.u; centerY: 30 * face.u; radiusX: ring.r; radiusY: ring.r; startAngle: -90; sweepAngle: 360 * Math.max(0.001, Math.min(1, ring.shown)) } }
            }
            Glyph { anchors.centerIn: parent; icon: ring.icon; at: 20 }
        }
        T { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(ring.value * 100) + "%"; size: 14; font.weight: Font.DemiBold }
        T { anchors.horizontalCenter: parent.horizontalCenter; text: ring.label; size: 12; color: face.soft }
    }
    Component {
        id: system
        Row {
            id: sys
            readonly property string who: "desktop-" + Math.random()
            readonly property bool want: face.live
            onWantChanged: Sysinfo.request(who, want ? "ribbon" : "")
            Component.onCompleted: Sysinfo.request(who, want ? "ribbon" : "")
            Component.onDestruction: Sysinfo.request(who, "")
            spacing: 20 * face.u
            Ring { value: Sysinfo.cpu; icon: "memory"; label: "Processor" }
            Ring { value: Sysinfo.memTotal > 0 ? Sysinfo.memUsed / Sysinfo.memTotal : 0; icon: "memory_alt"; label: "Memory" }
            Ring { visible: Battery.available; value: Battery.percentage; icon: Battery.charging ? "bolt" : "battery_full"; label: "Battery" }
        }
    }
}

pragma Singleton

// Lumen design tokens for QML.
// Reads generated/tokens.json (written by theme/build.py) and watches it, so
// `lumen theme <name>` recolours the running shell live — no restart.
// Fallback values are the Dark theme, used only if the file can't be read.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string lumenRoot: Quickshell.env("LUMEN_ROOT") || (Quickshell.env("HOME") + "/.config/lumen")

    property var tokens: ({})

    FileView {
        path: root.lumenRoot + "/generated/tokens.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.tokens = JSON.parse(text());
            } catch (e) {
                console.warn("Theme: tokens.json unreadable, keeping previous values:", e);
            }
        }
    }

    readonly property var _c: tokens.colors ?? ({})
    readonly property var _edge: tokens.edge ?? ({ base: "ffffff", border: 0.08, strong: 0.14 })
    readonly property var _glass: tokens.glass ?? ({ chrome_alpha: 0.72, panel_alpha: 0.80 })
    readonly property var _motion: tokens.motion ?? ({})
    readonly property var _curves: _motion.curves ?? ({})
    readonly property var _type: tokens.type ?? ({})
    readonly property var _space: tokens.space ?? ({})
    readonly property var _radius: tokens.radius ?? ({})
    readonly property var _island: tokens.island ?? ({})
    readonly property var _locale: tokens.locale ?? ({})

    // ── Time ──
    readonly property bool clock12h: (_locale.clock ?? "12h") === "12h"
    readonly property string timeFormatFull: clock12h ? "h:mm AP" : "HH:mm"
    // Digits only ("12:07"). Qt uses 12-hour digits only when AP is in the
    // same format string, so format the full time and strip the period.
    function timeDigits(d) { return Qt.formatDateTime(d, timeFormatFull).replace(/\s*[AaPp][Mm]$/, ""); }
    function timePeriod(d) { return clock12h ? Qt.formatDateTime(d, "AP") : ""; }

    function hex(name, fallback) { return "#" + (_c[name] ?? fallback); }
    function withAlpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

    // A new theme or accent washes over everything instead of snapping. Not at
    // startup, where the first colours just appear. (Nothing assigns these.)
    property bool settled: false
    property Timer settle: Timer { interval: 1500; running: true; onTriggered: root.settled = true }
    component Fade: Behavior { enabled: root.settled && !root.reducedMotion; ColorAnimation { duration: 360; easing.type: Easing.InOutQuad } }

    // ── Colour roles (DESIGN.md §2) ──
    readonly property bool dark: (tokens.mode ?? "dark") === "dark"
    property color bg: hex("bg", "0d1014")
    Fade on bg {}
    property color surface: hex("surface", "161a1f")
    Fade on surface {}
    property color surfaceElevated: hex("surface_elevated", "1f2329")
    Fade on surfaceElevated {}
    property color surfaceHover: hex("surface_hover", "2a2e34")
    Fade on surfaceHover {}
    property color text: hex("text", "f0f2f4")
    Fade on text {}
    property color textSecondary: hex("text_secondary", "b3b8be")
    Fade on textSecondary {}
    property color textMuted: hex("text_muted", "83888f")
    Fade on textMuted {}
    // Evening (Settings → Appearance → Adapt to the time of day): after sunset
    // the accent warms a little, motion slows a touch and glows soften.
    // Set by the shell (SessionSources) from the local sunset time.
    property bool evening: false
    property color accent: evening ? Qt.tint(hex("accent", "52d1e9"), Qt.rgba(1, 0.62, 0.32, 0.14)) : hex("accent", "52d1e9")
    Fade on accent {}
    property color accentHover: evening ? Qt.tint(hex("accent_hover", "64e2f9"), Qt.rgba(1, 0.62, 0.32, 0.14)) : hex("accent_hover", "64e2f9")
    Fade on accentHover {}
    readonly property real glow: evening ? 0.6 : 1          // multiply decorative glows by this
    // (not "onAccent": QML takes a bound on… name for a signal handler and it stays black)
    property color accentInk: hex("on_accent", "0b181b")
    Fade on accentInk {}
    property color success: hex("success", "71d790")
    Fade on success {}
    property color warning: hex("warning", "f1c961")
    Fade on warning {}
    property color error: hex("error", "f66d67")
    Fade on error {}

    readonly property color _edgeBase: "#" + _edge.base
    readonly property color border: withAlpha(_edgeBase, _edge.border)
    readonly property color borderStrong: withAlpha(_edgeBase, _edge.strong)

    // ── Glass (DESIGN.md §6) ──
    readonly property color glassChrome: withAlpha(surface, _glass.chrome_alpha)
    readonly property color glassPanel: withAlpha(surface, _glass.panel_alpha)
    readonly property color shadowColor: Qt.rgba(0, 0, 0, dark ? 0.28 : 0.14)
    // Over photos and video (the PiP player, circle to search, wallpapers): the
    // same in every theme, because what's underneath isn't the theme's
    readonly property color scrim: "#000000"      // darkening, shadows
    readonly property color onMedia: "#ffffff"    // text and icons drawn on a picture

    // ── Type (DESIGN.md §3) ──
    readonly property string fontUi: _type.ui ?? "Google Sans Flex"
    readonly property string fontMono: _type.mono ?? "JetBrainsMono Nerd Font"
    readonly property string fontIcon: "Material Symbols Rounded"
    readonly property real fontRoundness: _type.roundness ?? 35
    readonly property real clockRoundness: _type.clock_roundness ?? 60
    readonly property QtObject weight: QtObject {
        readonly property int title: root._type.title?.[1] ?? 600
        readonly property int heading: root._type.heading?.[1] ?? 600
        readonly property int body: root._type.body?.[1] ?? 400
        readonly property int bodyStrong: root._type.body_strong?.[1] ?? 500
        readonly property int caption: root._type.caption?.[1] ?? 500
        readonly property int panelTitle: root._type.panel_title?.[1] ?? 550
        readonly property int panelHeading: root._type.panel_heading?.[1] ?? 600
        readonly property int panelCaption: root._type.panel_caption?.[1] ?? 500
        readonly property int bar: root._type.bar?.[1] ?? 550
        readonly property int clock: root._type.clock?.[1] ?? 620
        readonly property int barCaption: root._type.bar_caption?.[1] ?? 500
    }
    readonly property QtObject size: QtObject {
        readonly property real display: root._type.display?.[0] ?? 64
        readonly property real title: root._type.title?.[0] ?? 20
        readonly property real heading: root._type.heading?.[0] ?? 15
        readonly property real body: root._type.body?.[0] ?? 13
        readonly property real caption: root._type.caption?.[0] ?? 11
        readonly property real bar: root._type.bar?.[0] ?? 13
        readonly property real barCaption: root._type.bar_caption?.[0] ?? 12
        readonly property real clock: root._type.clock?.[0] ?? 16
        readonly property real panelTitle: root._type.panel_title?.[0] ?? 28
        readonly property real panelHeading: root._type.panel_heading?.[0] ?? 16
        readonly property real panelCaption: root._type.panel_caption?.[0] ?? 12
        readonly property real icon: 20
        readonly property real iconSmall: 18
    }

    // ── Space & geometry (DESIGN.md §4–5) ──
    readonly property QtObject space: QtObject {
        readonly property int s1: root._space.s1 ?? 4
        readonly property int s2: root._space.s2 ?? 8
        readonly property int s3: root._space.s3 ?? 12
        readonly property int s4: root._space.s4 ?? 16
        readonly property int s5: root._space.s5 ?? 20
        readonly property int s6: root._space.s6 ?? 24
        readonly property int s8: root._space.s8 ?? 32
    }
    readonly property QtObject radius: QtObject {
        readonly property int xs: root._radius.xs ?? 6
        readonly property int sm: root._radius.sm ?? 10
        readonly property int md: root._radius.md ?? 12
        readonly property int lg: root._radius.lg ?? 20
        readonly property int island: root._radius.island ?? 28
        readonly property int bar: root._radius.bar ?? 14
    }
    readonly property QtObject island: QtObject {
        readonly property int height: root._island.height ?? 38
        readonly property int idleMinWidth: root._island.idle_min_width ?? 120
        readonly property int expandedWidth: root._island.expanded_width ?? 420
        readonly property int expandedHeight: root._island.expanded_height ?? 96
        readonly property int mediaHeight: root._island.media_height ?? 132
        readonly property int maxCompactWidth: root._island.max_compact_width ?? 360
        readonly property int workspaceDebounce: root._island.workspace_debounce ?? 150
        readonly property int startupGrace: root._island.startup_grace ?? 2000
    }
    readonly property QtObject panels: QtObject {
        readonly property int controlsWidth: root.tokens.panels?.controls_width ?? 408
        readonly property int plannerWidth: root.tokens.panels?.planner_width ?? 408
    }
    readonly property int barHeight: island.height
    readonly property int edgeGap: space.s2      // shell surfaces ↔ screen edge

    // ── Motion (DESIGN.md §7) ──
    property bool calm: false                   // on battery (services/LowPower.qml): motion as if reduced
    property bool arriving: false               // the first second after a reload (services/Reload.qml): nothing moves at all
    readonly property bool reducedMotion: (_motion.reduced ?? false) || calm || arriving
    readonly property QtObject motion: QtObject {
        readonly property real _pace: root.evening ? 1.15 : 1
        readonly property int micro: root.reducedMotion ? 0 : Math.round((root._motion.micro ?? 120) * _pace)
        readonly property int normal: root.arriving ? 0 : root.reducedMotion ? 100 : Math.round((root._motion.normal ?? 220) * _pace)
        readonly property int large: root.arriving ? 0 : root.reducedMotion ? 100 : Math.round((root._motion.large ?? 320) * _pace)
        readonly property real exitRatio: root._motion.exit_ratio ?? 0.7
        readonly property int surfaceFadeIn: Math.round((root._motion.surfaces?.fade_in ?? 120) * _pace)
        readonly property int surfaceFadeOut: Math.round((root._motion.surfaces?.fade_out ?? 100) * _pace)
        readonly property real popupScale: root._motion.surfaces?.popup_scale ?? 0.985
        readonly property real dialogScale: root._motion.surfaces?.dialog_scale ?? 0.98
        readonly property int pageOut: Math.round((root._motion.surfaces?.page_out ?? 60) * _pace)
        readonly property int pageIn: Math.round((root._motion.surfaces?.page_in ?? 140) * _pace)
        readonly property int pageMove: Math.round((root._motion.surfaces?.page_move ?? 180) * _pace)
        readonly property real springStrength: root._motion.spring_strength ?? 4.2
        readonly property real springDamping: root._motion.spring_damping ?? 0.34
    }
    function surfaceDuration(style, entering) {
        const fallback = ({ popup: [200, 140], sidebar: [260, 170], dialog: [220, 150], sheet: [260, 180] })[style] ?? [200, 140];
        return Math.round((_motion.surfaces?.[style + (entering ? "_enter" : "_exit")] ?? fallback[entering ? 0 : 1]) * motion._pace);
    }
    readonly property var curveSurface: _curve("surface", [0.16, 1, 0.3, 1])
    // Easing.Bezier wants [x1, y1, x2, y2, 1, 1]
    function _curve(name, fb) { const p = _curves[name] ?? fb; return [p[0], p[1], p[2], p[3], 1, 1]; }
    readonly property var curveStandard: _curve("standard", [0.2, 0, 0, 1])
    readonly property var curveEmphasized: _curve("emphasized", [0.05, 0.7, 0.1, 1])
    readonly property var curveAccelerate: _curve("accelerate", [0.3, 0, 0.8, 0.15])
    readonly property var curveOvershoot: _curve("overshoot", [0.34, 1.36, 0.64, 1])
    readonly property var curveSpring: _curve("spring", [0.22, 1.12, 0.36, 1])
}

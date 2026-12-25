pragma Singleton

// Every toggle the control centre can show. You choose up to four (Settings →
// Bar & Island → Control centre); all of them are always in the launcher.
//
//   name       what Settings calls it
//   icon/label/active/available/busy   functions, so a binding that calls
//              them follows the live state
//   run()      what a press does — or `opens`, the detail list it opens
//   more       the detail list behind right-click / hold
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.theme

Singleton {
    id: root
    readonly property int limit: 4

    readonly property var all: ({
        focus: {
            name: "Focus", glyph: "do_not_disturb_on", opens: "focus",
            icon: () => Focus.mode !== "off" ? Focus.current.icon : Notifications.dnd ? "do_not_disturb_on" : "do_not_disturb_off",
            label: () => Focus.mode !== "off" ? Focus.current.label : "Focus",
            active: () => Focus.mode !== "off" || Notifications.dnd
        },
        caffeine: {
            name: "Caffeine", glyph: "coffee", more: "caffeine",
            icon: () => "coffee",
            label: () => !Caffeine.on ? "Caffeine" : Caffeine.until > 0 ? Caffeine.remainingText : "Awake",
            active: () => Caffeine.on,
            run: () => Caffeine.toggle()
        },
        nightlight: {
            name: "Night light", glyph: "nightlight",
            icon: () => "nightlight",
            label: () => "Night light",
            active: () => NightLight.enabled,
            run: () => NightLight.toggle()
        },
        power: {
            name: "Power mode", glyph: "bolt",
            icon: () => Power.icon,
            label: () => Power.saver ? "Saver" : Power.label,
            active: () => Power.profile !== PowerProfile.Balanced,
            run: () => Power.cycle()
        },
        mic: {
            name: "Microphone", glyph: "mic",
            icon: () => Audio.micMuted ? "mic_off" : "mic",
            label: () => Audio.micMuted ? "Mic off" : "Mic",
            active: () => !Audio.micMuted,
            run: () => Audio.toggleMicMute()
        },
        airplane: {
            name: "Airplane mode", glyph: "flight",
            icon: () => "flight",
            label: () => "Airplane",
            active: () => Airplane.on,
            run: () => Airplane.toggle()
        },
        game: {
            name: "Game mode", glyph: "sports_esports",
            icon: () => "sports_esports",
            label: () => "Game mode",
            active: () => GameMode.on,
            run: () => GameMode.toggle()
        },
        dark: {
            name: "Dark theme", glyph: "dark_mode",
            icon: () => Theme.dark ? "dark_mode" : "light_mode",
            label: () => Theme.dark ? "Dark" : "Light",
            active: () => Theme.dark,
            run: () => Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "theme", Theme.dark ? "light" : "dark"])
        },
        glass: {
            name: "Window glass", glyph: "blur_on",
            icon: () => (Theme.tokens.transparency ?? true) ? "blur_on" : "blur_off",
            label: () => "Glass",
            active: () => Theme.tokens.transparency ?? true,
            run: () => Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "transparency", "toggle"])
        },
        backlight: {
            name: "Keyboard backlight", glyph: "keyboard",
            available: () => KbdLight.available,
            icon: () => "keyboard",
            label: () => KbdLight.level === 0 ? "Keys off" : "Keys " + KbdLight.level + "/" + KbdLight.max,
            active: () => KbdLight.level > 0,
            run: () => KbdLight.cycle()
        },
        warp: {
            name: "WARP", glyph: "cloud",
            available: () => Warp.available,
            icon: () => "cloud",
            label: () => "WARP",
            active: () => Warp.connected,
            busy: () => Warp.busy,
            run: () => Warp.toggle()
        },
        vpn: {
            name: "VPN", glyph: "vpn_key",
            available: () => Vpn.available,
            icon: () => Vpn.active ? "vpn_lock" : "vpn_key",
            label: () => "VPN",
            active: () => Vpn.active,
            run: () => Vpn.toggle()
        }
    })

    // The chosen ones, in the order they were picked. An id this version
    // doesn't know is skipped rather than drawn as a hole.
    readonly property var chosen: (Persist.data.controlToggles ?? []).filter(id => !!all[id]).slice(0, limit)

    function isAvailable(id) { const t = all[id]; return !!t && (!t.available || t.available()); }
    function choose(id, on) {
        const now = chosen.filter(x => x !== id);
        if (on && now.length >= limit) return;
        Persist.data.controlToggles = on ? now.concat([id]) : now;
    }
}

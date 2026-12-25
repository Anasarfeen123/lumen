pragma Singleton
// Theme by time of day (Settings → Appearance): your day theme from sunrise,
// your night theme from sunset (services/Sun, from the weather place), or by
// your own hours. Like night light it acts only when the wanted theme
// changes, so picking one by hand holds until the next sunrise or sunset.
// "wallpaper": a light picture gets the day theme, a dark one the night theme.
// The main shell does this, never the Settings app.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

Singleton {
    id: root
    readonly property string auto: Persist.data.themeAuto ?? "off"        // "off" | "sun" | "custom" | "wallpaper"
    readonly property string day: Persist.data.themeDay ?? "light"
    readonly property string night: Persist.data.themeNight ?? "oled"
    readonly property bool active: auto !== "off"
    function mins(hhmm) { const m = /^(\d{1,2}):(\d{2})$/.exec(hhmm ?? ""); return m ? (+m[1]) * 60 + (+m[2]) : -1; }
    // true: night now · false: day · null: can't tell (no place yet)
    function isNight() {
        if (auto === "wallpaper") return pictureLight < 0 ? null : pictureLight < 0.5;
        const d = new Date(), now = d.getHours() * 60 + d.getMinutes();
        let from, to;
        if (auto === "sun") {
            if (!Sun.known) return null;
            from = Sun.sunset.getHours() * 60 + Sun.sunset.getMinutes();
            to = Sun.sunrise.getHours() * 60 + Sun.sunrise.getMinutes();
        } else if (auto === "custom") {
            from = mins(Persist.data.themeNightFrom ?? "19:00"); to = mins(Persist.data.themeDayFrom ?? "07:00");
        } else return null;
        if (from < 0 || to < 0) return null;
        return from <= to ? now >= from && now < to : now >= from || now < to;
    }
    // how light the wallpaper looks, 0–1 (-1: not measured yet)
    property real pictureLight: -1
    readonly property string picture: auto === "wallpaper" && Persist.automates ? Wallpapers.current : ""
    onPictureChanged: { pictureLight = -1; if (picture) { measure.running = false; measure.command = ["magick", picture + "[0]", "-resize", "64x64!", "-alpha", "off", "-colorspace", "Gray", "-format", "%[fx:mean]", "info:"]; measure.running = true; } }
    Process {
        id: measure
        stdout: StdioCollector { onStreamFinished: { const v = parseFloat(text); if (isFinite(v)) { root.pictureLight = v; root.last = null; root.check(); } } }
    }
    property var last: null
    onAutoChanged: last = null
    onDayChanged: last = null
    onNightChanged: last = null
    Timer {
        interval: 30000; repeat: true; triggeredOnStart: true
        running: root.active && Persist.automates
        onTriggered: root.check()
    }
    function check() {
            if (!active || !Persist.automates) return;
            const n = root.isNight();
            if (n === null || n === root.last) return;
            root.last = n;
            const want = n ? root.night : root.day;
            if ((Theme.tokens.theme ?? "dark") === want) return;
            Quickshell.execDetached([Theme.lumenRoot + "/bin/lumen", "theme", want]);
            Island.system(n ? "dark_mode" : "light_mode", root.auto === "wallpaper" ? (n ? "Dark" : "Light") + " theme" : (n ? "Night" : "Day") + " theme", root.auto === "wallpaper" ? "To suit the wallpaper" : root.auto === "sun" ? (n ? "Sunset" : "Sunrise") : "Scheduled");
    }
}

pragma Singleton
// Weather from Open-Meteo (open-meteo.com: free, no key, no account).
// Nothing is fetched until you set a place (left sidebar or Settings); then
// every 30 minutes while the shell runs. Only the coordinates you chose are
// sent — no IP geolocation.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property var place: Persist.data.weatherPlace ?? null    // { name, lat, lon }
    property var now: null          // { temp, code, wind, feels, isDay }
    property var days: []           // [{ date, max, min, code }]
    property bool loading: false
    property string error: ""
    property real updated: 0
    property string requestedPlace: ""
    property string dataPlace: ""
    property bool pendingRefresh: false
    readonly property bool ready: now !== null

    function setPlace(query) {
        if (!query.trim() || geo.running) return;
        error = ""; loading = true;
        geo.command = ["curl", "-fsS", "--max-time", "8",
                       "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(query.trim())];
        geo.running = true;
    }
    function clearPlace() { Persist.data.weatherPlace = null; now = null; days = []; error = ""; }
    function refresh() {
        if (!place) { loading = false; return; }
        if (!Number.isFinite(Number(place.lat)) || !Number.isFinite(Number(place.lon))) { error = "Choose your city again; its saved coordinates are invalid"; loading = false; return; }
        if (fetch.running) { pendingRefresh = true; return; }
        requestedPlace = JSON.stringify(place);
        loading = true;
        fetch.command = ["curl", "-fsS", "--max-time", "10",
            "https://api.open-meteo.com/v1/forecast?latitude=" + Number(place.lat).toFixed(3) + "&longitude=" + Number(place.lon).toFixed(3)
            + "&current=temperature_2m,apparent_temperature,weather_code,wind_speed_10m,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min&forecast_days=5&timezone=auto"];
        fetch.running = true;
    }
    // JsonAdapter may emit before its new var value can be read. Coalesce
    // on the next frame so the first search uses the newly saved city.
    onPlaceChanged: { if (JSON.stringify(place) !== dataPlace) { now = null; days = []; recall(); } refreshSoon.restart(); }
    Component.onCompleted: { recall(); refreshSoon.restart(); }
    // The last forecast, kept so a login or reload doesn't start with an empty card
    FileView { id: last; path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/lumen/weather.json"; blockLoading: true; printErrors: false }
    function recall() {
        if (now !== null || !place) return;
        try {
            const d = JSON.parse(last.text());
            if (d.place !== JSON.stringify(place) || Date.now() - d.updated > 3600000) return;
            dataPlace = d.place; days = d.days; updated = d.updated; now = d.now;
        } catch (e) {}                      // none yet
    }
    Timer { id: refreshSoon; interval: 120; onTriggered: root.refresh() }
    Timer { interval: 30 * 60 * 1000; running: root.place !== null; repeat: true; onTriggered: root.refresh() }

    Process {
        id: geo
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.loading = false;
                    const r = JSON.parse(text).results?.[0];
                    if (!r) { root.error = "Couldn't find that place"; return; }
                    Persist.data.weatherPlace = { name: r.name + (r.country_code ? ", " + r.country_code : ""), lat: r.latitude, lon: r.longitude };
                } catch (e) { root.loading = false; root.error = "Couldn't reach the weather service"; }
            }
        }
    }
    Process {
        id: fetch
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                if (root.requestedPlace !== JSON.stringify(root.place)) { root.pendingRefresh = true; return; }
                try {
                    const d = JSON.parse(text);
                    if (d.error) { root.error = d.reason || "Weather service rejected the request"; return; }
                    if (!d.current || !Array.isArray(d.daily?.time) || !Array.isArray(d.daily?.temperature_2m_max)
                        || !Array.isArray(d.daily?.temperature_2m_min) || !Array.isArray(d.daily?.weather_code)
                        || !Number.isFinite(d.current.temperature_2m)) throw new Error("Incomplete forecast");
                    const c = d.current;
                    root.now = { temp: c.temperature_2m, feels: c.apparent_temperature, code: c.weather_code, wind: c.wind_speed_10m, isDay: c.is_day === 1 };
                    root.days = d.daily.time.map((t, i) => ({ date: t, max: d.daily.temperature_2m_max[i], min: d.daily.temperature_2m_min[i], code: d.daily.weather_code[i] }));
                    root.error = "";
                    root.updated = Date.now();
                    root.dataPlace = root.requestedPlace;
                    last.setText(JSON.stringify({ place: root.dataPlace, updated: root.updated, now: root.now, days: root.days }));
                } catch (e) { root.error = "Weather service returned an incomplete forecast. Try Refresh."; }
            }
        }
        onExited: code => {
            root.loading = false;
            if (code !== 0) root.error = code === 28 ? "Weather request timed out. Try Refresh." : code === 60 ? "Weather connection certificate could not be verified." : "Could not reach the weather service. Try Refresh.";
            if (root.pendingRefresh) { root.pendingRefresh = false; refreshSoon.restart(); }
        }
    }

    IpcHandler {
        target: "weather"
        function state(): string { return JSON.stringify({ configured: !!root.place, ready: root.ready, loading: root.loading, error: root.error, updated: root.updated }); }
    }

    // WMO weather codes → words and Material Symbols
    function describe(code) {
        if (code === 0) return "Clear";
        if (code <= 2) return "Partly cloudy";
        if (code === 3) return "Overcast";
        if (code <= 48) return "Fog";
        if (code <= 57) return "Drizzle";
        if (code <= 67) return "Rain";
        if (code <= 77) return "Snow";
        if (code <= 82) return "Showers";
        if (code <= 86) return "Snow showers";
        return "Thunderstorm";
    }
    function icon(code, isDay) {
        if (code === 0) return isDay === false ? "clear_night" : "sunny";
        if (code <= 2) return isDay === false ? "nights_stay" : "partly_cloudy_day";
        if (code === 3) return "cloud";
        if (code <= 48) return "foggy";
        if (code <= 67) return "rainy";
        if (code <= 77) return "weather_snowy";
        if (code <= 82) return "rainy";
        if (code <= 86) return "weather_snowy";
        return "thunderstorm";
    }
}

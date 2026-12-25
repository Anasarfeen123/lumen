// The timer or stopwatch that's running: time left, pause and stop.
import QtQuick
import qs.theme
import qs.components
import qs.services

LockRow {
    icon: Countdown.mode === "stopwatch" ? "avg_pace" : "timer"
    heading: Countdown.display
    body: Countdown.paused ? "Paused" : Countdown.label !== "" ? Countdown.label : Countdown.mode === "stopwatch" ? "Stopwatch" : "Timer"
    IconButton { hoverColor: Theme.withAlpha(Theme.onMedia, 0.16); icon: Countdown.paused ? "play_arrow" : "pause"; tone: Theme.onMedia; iconSize: 20; onActivated: Countdown.toggle() }
    IconButton { hoverColor: Theme.withAlpha(Theme.onMedia, 0.16); icon: "close"; tone: Theme.onMedia; iconSize: 20; onActivated: Countdown.stop() }
}

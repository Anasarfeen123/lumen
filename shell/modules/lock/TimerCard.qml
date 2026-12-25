// The timer or stopwatch that's running: time left, pause and stop.
import QtQuick
import qs.theme
import qs.components
import qs.services

LockRow {
    icon: Countdown.mode === "stopwatch" ? "avg_pace" : "timer"
    heading: Countdown.display
    body: Countdown.paused ? "Paused" : Countdown.label !== "" ? Countdown.label : Countdown.mode === "stopwatch" ? "Stopwatch" : "Timer"
    IconButton { icon: Countdown.paused ? "play_arrow" : "pause"; tone: Theme.text; iconSize: 20; onActivated: Countdown.toggle() }
    IconButton { icon: "close"; tone: Theme.text; iconSize: 20; onActivated: Countdown.stop() }
}

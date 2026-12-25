// Your class now, or the next one today (AmazeCC): what, where, when. Never
// attendance or marks: anyone at the desk can see the lock screen.
import QtQuick
import qs.theme
import qs.services

LockRow {
    id: root
    readonly property var cls: Amazecc.current ?? Amazecc.next
    readonly property bool wanted: Amazecc.cfg.enabled && Amazecc.cfg.lockScreen && Amazecc.ready && cls !== null
    icon: cls?.kind === "lab" ? "science" : "school"
    heading: cls?.title ?? ""
    body: !cls ? "" : [Amazecc.isCurrent(cls) ? "Now, until " + Amazecc.clockLabel(cls.end) : Amazecc.clockLabel(cls.start) + ", " + Amazecc.inLabel(cls.start), cls.venue].filter(x => x).join(" · ")
}

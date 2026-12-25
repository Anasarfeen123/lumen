// Find my laptop (services/FindMy.qml, scripts/findmy.py): ring, lock, locate
// and photograph this laptop from your phone, wherever it is.
import QtQuick
import Quickshell
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page
    property bool armed: false              // "New keys" asks twice (DESIGN §0)
    property string sent: ""                // what "Send" did, said here (this app's island isn't on screen)
    Timer { id: disarm; interval: 5000; onTriggered: page.armed = false }

    Group {
        title: "Find my laptop"
        SetRow {
            icon: "travel_explore"
            title: "Find my laptop"
            description: !FindMy.enabled ? "Ring it, lock it and see where it is from your phone. Messages go through ntfy.sh, sealed end to end." : FindMy.status === "listening" ? "Listening for your phone" : FindMy.status === "offline" ? "Offline; it listens again when the internet is back" : FindMy.status
            LSwitch { checked: FindMy.enabled; onToggled: FindMy.enable(!checked) }
        }
        SetRow {
            visible: FindMy.enabled
            icon: "phonelink"
            title: "Your phone's remote"
            description: "A web page with this laptop's key inside. Anyone with it can ring and lock the laptop, so keep it on your phone only." + (page.sent ? "\n" + page.sent : "")
            Row {
                spacing: Theme.space.s2
                Button { text: "Show file"; visible: !!FindMy.info.remote; onActivated: FindMy.showRemote() }
                Button { primary: true; text: Link.connected ? "Send to my phone" : "Make it"; onActivated: { page.sent = "Working…"; FindMy.sendRemote(t => page.sent = t); } }
            }
        }
        SetRow {
            visible: FindMy.enabled
            icon: "volume_up"
            title: "Try the alarm"
            description: "Loud, through the speakers, even with headphones in"
            Button { text: FindMy.ringing ? "Stop" : "Ring now"; onActivated: FindMy.ringing ? FindMy.stop() : FindMy.ring("", false) }
        }
    }

    Group {
        title: "Lost mode"
        visible: FindMy.enabled
        SetRow {
            icon: "lock_person"
            title: "Lost mode"
            description: (FindMy.lost.on ?? false) ? "On: your message is on the lock screen, and it reports where it is every 15 minutes" : "Shows your message and number on the lock screen"
            LSwitch { checked: FindMy.lost.on ?? false; onToggled: FindMy.setLost(!checked, msg.text, phone.text) }
        }
        SetRow {
            icon: "chat"
            title: "Message for whoever finds it"
            LField { id: msg; width: 300; placeholder: "This laptop is lost. Please call me."; text: FindMy.lost.message ?? ""; clearOnAccept: false
                     onAccepted: t => FindMy.setLost(FindMy.lost.on ?? false, t, phone.text) }
        }
        SetRow {
            icon: "call"
            title: "Your phone number"
            LField { id: phone; width: 300; placeholder: "+91 …"; text: FindMy.lost.phone ?? ""; clearOnAccept: false
                     onAccepted: t => FindMy.setLost(FindMy.lost.on ?? false, msg.text, t) }
        }
    }

    Group {
        title: "Good to know"
        visible: FindMy.enabled
        SetRow {
            icon: "my_location"
            title: "How it finds itself"
            description: "Sends nearby Wi-Fi networks to BeaconDB, only when you ask or in lost mode. In much of India it's only as close as the city."
        }
        SetRow {
            icon: "photo_camera"
            title: "Photos"
            description: "Only when your phone asks; the camera light comes on. The relay deletes pictures after about 3 hours."
        }
        SetRow {
            icon: "key"
            title: "New keys"
            description: "If your phone is lost. The old page stops working; send the remote again."
            Button { text: page.armed ? "Click again to replace them" : "New keys"
                     onActivated: { if (!page.armed) { page.armed = true; disarm.restart(); return; } page.armed = false; FindMy.rotate(); } }
        }
    }
}

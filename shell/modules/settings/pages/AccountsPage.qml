// Calendars (iCal links) and your inbox: what the planner, the briefs and
// Halo's answers use. Links and passwords stay on this computer.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    QtObject { id: calHelp; property bool on: false }
    Process {
        id: icsPick
        command: ["sh", "-c", 'f=$(if command -v kdialog >/dev/null; then kdialog --title "A calendar file" --getopenfilename "$HOME/Downloads" "*.ics"; else zenity --file-selection --filename="$HOME/Downloads/"; fi 2>/dev/null) && [ -n "$f" ] && exec "$1" read "$f"', "sh", Theme.lumenRoot + "/scripts/halo-ics.py"]
        stdout: StdioCollector { onStreamFinished: { let l = []; try { l = JSON.parse(text); } catch (e) { return; } Planner.bringIn(l); icsPick.said = l.length + (l.length === 1 ? " event added" : " events added"); } }
        property string said: ""
    }
    Group {
        SetRow {
            icon: "calendar_month"
            title: Accounts.calendars.length ? Accounts.calendars.length + (Accounts.calendars.length === 1 ? " calendar" : " calendars") + "" : "Add a calendar"
            description: (Accounts.calError ? "⚠ " + Accounts.calError + "\n" : "") + (calHelp.on ? "Google Calendar on a computer: Settings, click the calendar, then \"Secret address in iCal format\". Outlook on the web: Settings, Shared calendars, Publish, then the ICS link." : "Its private iCal link. Lumen only reads it.")
            Row {
                spacing: 8
                LField { id: calName; width: 110; icon: "label"; placeholder: "Name"; clearOnAccept: false }
                LField { id: calUrl; width: 220; icon: "link"; placeholder: "https://…/basic.ics"; clearOnAccept: false
                         onAccepted: t => Accounts.addCalendar(calName.text, t, r => { if (r.ok) { calUrl.text = ""; calName.text = ""; } }) }
                Button { icon: "help"; text: ""; onActivated: calHelp.on = !calHelp.on; Accessible.name: "Where to find the link" }
                Button { text: "Add"; onActivated: Accounts.addCalendar(calName.text, calUrl.text, r => { if (r.ok) { calUrl.text = ""; calName.text = ""; } }) }
            }
        }
        Repeater {
            model: Accounts.calendars
            SetRow {
                required property var modelData
                icon: "event"
                title: modelData.name
                description: modelData.host
                Button { text: "Remove"; onActivated: Accounts.removeCalendar(modelData.name) }
            }
        }
        SetRow {
            icon: "upload_file"
            title: "Events from a file"
            description: icsPick.said || "An .ics someone sent you"
            Button { text: "Choose"; onActivated: icsPick.running = true }
        }
        SetRow {
            icon: "notifications"
            title: "Remind me"
            Segmented { width: 340; options: [{ id: "-1", label: "Never" }, { id: "5", label: "5 min" }, { id: "10", label: "10 min" }, { id: "30", label: "30 min" }, { id: "60", label: "1 h" }]
                        current: String(Persist.data.remindBefore ?? 10); onPicked: id => Persist.data.remindBefore = Number(id) }
        }
        SetRow {
            icon: "mail"
            title: Accounts.mail.configured ? "Inbox: " + Accounts.mail.user + (Accounts.unread.length ? " · " + Accounts.unread.length + " unread" : "") : "Add your inbox"
            description: (Accounts.mailError ? "⚠ " + Accounts.mailError + "\n" : "") + (Accounts.mail.configured ? "In the planner, under Mail. Nothing is marked read until you say so." : "Gmail needs an app password (myaccount.google.com/apppasswords). It's kept on this computer.")
            Row {
                spacing: 8
                visible: !Accounts.mail.configured
                LField { id: mailUser; width: 170; icon: "alternate_email"; placeholder: "you@gmail.com"; clearOnAccept: false }
                LField { id: mailPass; width: 150; icon: "key"; placeholder: "App password"; input.echoMode: TextInput.Password; clearOnAccept: false }
                Button { text: "Connect"; primary: true
                         onActivated: Accounts.setMail(/@(gmail|googlemail)\./.test(mailUser.text) ? "imap.gmail.com" : "imap." + mailUser.text.replace(/.*@/, ""), mailUser.text, mailPass.text, r => { mailPass.text = ""; }) }
            }
            Button { visible: Accounts.mail.configured; text: "Disconnect"; onActivated: Accounts.removeMail() }
        }
    }
}

// Calendars (iCal links) and your inbox (read-only): what the planner, the
// briefs and Halo's answers use. Links and passwords stay on this computer.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    Group {
        SetRow {
            icon: "calendar_month"
            title: Accounts.calendars.length ? Accounts.calendars.length + (Accounts.calendars.length === 1 ? " calendar" : " calendars") + " · " + Accounts.events.length + " events this month" : "Add a calendar"
            description: (Accounts.calError ? "⚠ " + Accounts.calError + "\n" : "") + "Its private iCal link. Read-only, kept on this computer."
            Row {
                spacing: 8
                LField { id: calName; width: 110; icon: "label"; placeholder: "Name"; clearOnAccept: false }
                LField { id: calUrl; width: 220; icon: "link"; placeholder: "https://…/basic.ics"; clearOnAccept: false
                         onAccepted: t => Accounts.addCalendar(calName.text, t, r => { if (r.ok) { calUrl.text = ""; calName.text = ""; } }) }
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
            icon: "mail"
            title: Accounts.mail.configured ? "Inbox: " + Accounts.mail.user + (Accounts.unread.length ? " · " + Accounts.unread.length + " unread" : "") : "Add your inbox"
            description: (Accounts.mailError ? "⚠ " + Accounts.mailError + "\n" : "") + (Accounts.mail.configured ? "Read-only: senders and subjects of unread mail" : "Gmail needs an app password (myaccount.google.com/apppasswords). Read-only, kept on this computer.")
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

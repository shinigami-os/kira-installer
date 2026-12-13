import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    id: page
    title: "A *password* for " + Installer.username + "."
    sub: "Typed as dots. Nobody is looking, but still."
    typing: true
    hints: [["tab", "next field"], ["enter", "go on"], ["alt+←", "back"], ["esc", "leave"]]
    readonly property bool match: first.text === second.text
    ready: first.text !== "" && match
    notice: second.text !== "" && !match ? "not the same twice." : ""

    Column {
        width: parent.width
        spacing: Theme.u(12)

        Entry {
            id: first
            focus: true
            secret: true
            text: Installer.userPass
            placeholder: "password"
            onTextChanged: Installer.userPass = text
            onAccepted: second.forceActive()
            KeyNavigation.down: second
            KeyNavigation.tab: second
        }
        Entry {
            id: second
            secret: true
            placeholder: "again"
            KeyNavigation.up: first
            KeyNavigation.backtab: first
            invalid: second.text !== "" && !page.match
            onAccepted: if (page.ready)
                Installer.next()
        }
    }
}

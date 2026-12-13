import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    id: page
    title: "And for *root*?"
    sub: "The account that can break everything. The same password is fine."
    hints: Installer.rootSame ? [["↑↓", "move"], ["→", "go on"], ["←", "back"]] : [["tab", "next field"], ["enter", "go on"], ["alt+←", "back"], ["esc", "leave"]]
    typing: !Installer.rootSame
    readonly property bool match: first.text === second.text
    ready: Installer.rootSame || (first.text !== "" && match)
    notice: !Installer.rootSame && second.text !== "" && !match ? "not the same twice." : ""

    Column {
        width: parent.width
        spacing: Theme.u(24)

        Choice {
            id: choice
            focus: Installer.rootSame
            current: Installer.rootSame ? "s" : "d"
            options: [
                { key: "s", label: "Same as " + Installer.username, sub: "One password to remember" },
                { key: "d", label: "A different one", sub: "Root gets its own" }
            ]
            onPicked: key => {
                Installer.rootSame = key === "s";
                if (!Installer.rootSame)
                    first.forceActive();
                else
                    choice.forceActiveFocus();
            }
        }

        Column {
            visible: !Installer.rootSame
            width: parent.width
            spacing: Theme.u(12)
            Entry {
                id: first
                secret: true
                text: Installer.rootPass
                placeholder: "root password"
                onTextChanged: Installer.rootPass = text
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
}

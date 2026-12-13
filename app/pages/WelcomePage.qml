import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    title: "Welcome to *Kira*."
    sub: "A Linux distribution you actually understand."
    // a dry run writes nothing, so it may also run without root, to look at it
    ready: Installer.uefi && (Installer.isRoot || Installer.dry)
    notice: !Installer.isRoot && !Installer.dry ? "not running as root: this cannot work." : (!Installer.uefi ? "this computer did not start in UEFI mode. Kira installs on UEFI only." : "")
    hints: [["→", "go on"], ["esc", "leave"]]

    Column {
        width: parent.width
        spacing: Theme.u(18)

        Text {
            width: parent.width
            text: "A few questions, then it installs. Nothing is written to a disk until you say so, and you will be told exactly what."
            wrapMode: Text.WordWrap
            lineHeight: 1.3
            color: Theme.read
            font.family: Theme.fontUi
            font.pixelSize: Theme.u(15)
        }

        Column {
            width: parent.width
            Repeater {
                model: [
                    ["the keyboard", "← → and Enter move between the steps"],
                    ["a list", "↑ ↓ move in it, a letter picks"],
                    ["the mouse", "every key below is also a button"],
                    ["leaving", "Esc asks first: nothing has been written"],
                    ["the system", "The Line, Sleex or a server, near the end"]
                ]
                Item {
                    required property var modelData
                    width: parent.width
                    height: Theme.u(30)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData[0]
                        color: Theme.faint
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.u(12)
                    }
                    Text {
                        x: Theme.u(130)
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData[1]
                        color: Theme.read
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.u(14)
                    }
                }
            }
        }
    }
}

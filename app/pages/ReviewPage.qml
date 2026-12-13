import QtQuick
import TheLine.Ui
import qs.components
import qs.services

// The answers are all in the column beside, the receipt, each one a way back to its step. Here only what happens to
// the disks, what is lost first, and the button that does it.
Page {
    id: page
    readonly property bool manual: Installer.mode === "manual"
    title: manual ? (Partitions.destructive ? "This will *erase* what is listed." : "This will *add* partitions.") : (Installer.mode === "whole" ? "This will erase */dev/" + Installer.disk + "*." : "This will *add* a partition.")
    sub: manual ? (Partitions.destructive ? "The lines in red lose what is on them. Read them first." : "Nothing already on your disks is erased.") : (Installer.mode === "whole" ? "All of it: every partition on the disk. Read the rest first." : "A partition is added in the free space. The others stay as they are.")
    destructive: manual ? Partitions.destructive : Installer.mode === "whole"
    hints: [["hold enter", "install"], ["↑↓", "scroll"], ["←", "back"], ["esc", "leave"]]
    ready: false

    focus: true
    Keys.onPressed: event => {
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && !event.isAutoRepeat) {
            hold.press();
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + (event.key === Qt.Key_Down ? 1 : -1) * Theme.u(68)));
            event.accepted = true;
        }
    }
    Keys.onReleased: event => {
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && !event.isAutoRepeat) {
            hold.release();
            event.accepted = true;
        }
    }

    readonly property string diskLine: "/dev/" + Installer.disk + (Installer.diskModel ? ", " + Installer.diskModel : "") + ", " + Installer.human(Installer.diskBytes)
    readonly property string swapLine: Installer.swapMib > 0 ? Installer.humanMib(Installer.swapMib) + " of swap, " : ""
    // what a whole-disk install wipes: every partition on it now (the first line is the disk itself)
    readonly property var lost: Installer.mode === "whole" ? Installer.layout.filter(p => p.name !== Installer.disk) : []

    Flickable {
        id: flick
        width: parent.width
        height: Math.min(content.height, hold.y - Theme.u(24))
        contentHeight: content.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: content
            width: parent.width
            spacing: Theme.u(20)

            Text {
                visible: !page.manual
                width: parent.width
                wrapMode: Text.WordWrap
                lineHeight: 1.3
                text: Installer.mode === "whole" ? page.diskLine + ". A fresh GPT table: a 512 MiB boot partition, " + page.swapLine + "then the system on the rest." : page.diskLine + ". A new partition of " + Installer.humanMib(Installer.freeMib) + " in its free space, " + page.swapLine + "the EFI partition already there reused. Nothing else is touched."
                color: Theme.read
                font.family: Theme.fontUi
                font.pixelSize: Theme.u(15)
            }

            // a whole disk: what is on it now, which goes
            Column {
                visible: page.lost.length > 0
                width: parent.width
                spacing: Theme.u(4)
                Text {
                    bottomPadding: Theme.u(4)
                    text: "GOES"
                    color: Theme.error
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.u(1.6)
                }
                Repeater {
                    model: page.lost
                    Text {
                        required property var modelData
                        text: "✗ " + modelData.name.padEnd(16) + modelData.size.padEnd(9) + (modelData.fs || "") + (modelData.label ? "  " + modelData.label : "")
                        color: Theme.error
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.u(13)
                    }
                }
            }

            // by hand: the partition plan in words, what destroys data first
            Column {
                visible: page.manual
                width: parent.width
                spacing: Theme.u(6)
                Text {
                    bottomPadding: Theme.u(4)
                    text: "ON THE DISKS"
                    color: Theme.faint
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.u(1.6)
                }
                Repeater {
                    model: Partitions.summary.filter(s => s.danger).concat(Partitions.summary.filter(s => !s.danger))
                    Text {
                        required property var modelData
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: (modelData.danger ? "✗ " : "+ ") + modelData.text
                        color: modelData.danger ? Theme.error : Theme.read
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.u(13)
                    }
                }
            }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: "Everything else you answered is in the column on the right. Click a line there to change it."
                color: Theme.muted
                font.family: Theme.fontUi
                font.pixelSize: Theme.u(14)
            }
        }
    }

    HoldButton {
        id: hold
        // right under the text, as long as it fits; a long list of changes scrolls above it
        y: Math.min(content.height + Theme.u(32), parent.height - height)
        width: Math.min(parent.width, Theme.u(460))
        height: Theme.u(48)
        label: page.manual ? (Partitions.destructive ? "Hold to erase what is listed and install" : "Hold to install") : (Installer.mode === "whole" ? "Hold to erase /dev/" + Installer.disk + " and install" : "Hold to install")
        onConfirmed: Installer.start()
    }
}

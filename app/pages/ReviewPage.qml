import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    id: page
    readonly property bool manual: Installer.mode === "manual"
    title: manual ? (Partitions.destructive ? "This will *erase* what is listed." : "This will *add* partitions.") : (Installer.mode === "whole" ? "This will erase */dev/" + Installer.disk + "*." : "This will *add* a partition.")
    sub: manual ? (Partitions.destructive ? "The lines in red lose what is on them. Read them first." : "Nothing already on your disks is erased.") : (Installer.mode === "whole" ? "All of it: every partition on the disk. Read the rest first." : "A partition is added in the free space. The others stay as they are.")
    destructive: manual ? Partitions.destructive : Installer.mode === "whole"
    hint: manual ? "hold enter to install   ↑↓ scroll   ← back   esc leave" : "hold enter to install   ← back   esc leave"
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

    readonly property var rows: [
        ["Keyboard", Installer.keymap],
        ["Network", Installer.online ? "online" : "offline"]
    ].concat(manual ? [
        ["Partitioning", "by hand, " + Partitions.summary.length + (Partitions.summary.length === 1 ? " change" : " changes") + " above"]
    ] : [
        ["Disk", "/dev/" + Installer.disk + "  " + Installer.diskModel],
        ["Partitioning", Installer.mode === "whole" ? "erase the whole disk" : "free space, " + Installer.humanMib(Installer.freeMib)],
        ["Swap", Installer.swapMib > 0 ? Installer.swapMib + " MiB" : "none"]
    ]).concat([
        ["Computer name", Installer.hostname],
        ["User", Installer.username],
        ["Root", Installer.rootSame ? "same password" : "its own password"],
        ["Time zone", Installer.timezone],
        ["System", Installer.tier === "server" ? "Server" : (Installer.tier === "desktop-sleex" ? "Sleex" : "The Line")],
        ["Dev kits", Installer.devkits.length > 0 ? Installer.devkits.join(", ") : "none"]
    ])

    Flickable {
        id: flick
        width: parent.width
        height: hold.y - Theme.u(8)
        contentHeight: content.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: content
            width: parent.width
            spacing: Theme.u(24)

            // the partition plan in words, what destroys data first
            Column {
                visible: page.manual
                width: parent.width
                spacing: Theme.u(6)
                Text {
                    bottomPadding: Theme.u(4)
                    leftPadding: Theme.u(18)
                    text: "ON THE DISKS"
                    color: Theme.muted
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(11)
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.u(2)
                }
                Repeater {
                    model: Partitions.summary.filter(s => s.danger).concat(Partitions.summary.filter(s => !s.danger))
                    Text {
                        required property var modelData
                        width: parent.width
                        leftPadding: Theme.u(18)
                        wrapMode: Text.WordWrap
                        text: (modelData.danger ? "✗ " : "+ ") + modelData.text
                        color: modelData.danger ? Theme.error : Theme.read
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.u(13)
                    }
                }
            }

            Column {
                width: parent.width
                Repeater {
                    model: page.rows
                    Item {
                        required property var modelData
                        width: parent.width
                        height: Theme.u(34)
                        Text {
                            x: Theme.u(18)
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData[0]
                            color: Theme.muted
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.u(15)
                        }
                        Text {
                            x: Theme.u(200)
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x
                            text: modelData[1]
                            elide: Text.ElideRight
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.u(14)
                        }
                        Rectangle {
                            y: parent.height - 1
                            width: parent.width
                            height: 1
                            color: Theme.border
                        }
                    }
                }
            }

        }
    }

    HoldButton {
        id: hold
        // right under the rows, as long as they fit; a long list of changes scrolls above it
        y: Math.min(content.height + Theme.u(32), parent.height - height)
        label: page.manual ? (Partitions.destructive ? "Hold to erase what is listed and install" : "Hold to install") : (Installer.mode === "whole" ? "Hold to erase /dev/" + Installer.disk + " and install" : "Hold to install")
        onConfirmed: Installer.start()
    }
}

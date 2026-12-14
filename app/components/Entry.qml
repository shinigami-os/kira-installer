import QtQuick
import TheLine.Ui
import qs.services

// The kit's field at the installer's size: as tall as a list row, never wider than a name needs. A secret is dots,
// and while it has the keys it says when Caps Lock is on (looked at every 400 ms, and right after the key itself).
Field {
    id: entry
    height: Theme.u(42)
    width: Math.min(parent ? parent.width : 0, Theme.u(400))

    readonly property bool watching: secret && activeFocus

    Timer {
        interval: 400
        repeat: true
        triggeredOnStart: true
        running: entry.watching
        onTriggered: Installer.checkCaps()
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_CapsLock)
            Installer.checkCaps();
    }

    Row {
        x: entry.width + Theme.u(14)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.u(8)
        visible: entry.watching && Installer.capsLock
        KeyCap {
            anchors.verticalCenter: parent.verticalCenter
            label: "⇪"
            lit: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "caps lock is on"
            color: Theme.accentSoft
            font.family: Theme.fontMono
            font.pixelSize: Theme.u(12)
        }
    }
}

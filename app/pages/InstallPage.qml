import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    id: page
    title: Installer.failure !== "" ? "That did not *work*." : "Installing *Kira*."
    sub: Installer.failure !== "" ? Installer.failure : "This takes a while. The kettle is a good idea."
    hints: (Installer.failure !== "" ? [["r", "try again", () => Installer.start()], ["q", "quit", () => Qt.quit()]] : [["", "no way back from here"]]).concat([["ctrl+alt+f2", "console"], ["ctrl+alt+f1", "back"]])
    ready: false

    focus: true
    Keys.onPressed: event => {
        if (Installer.failure === "")
            return;
        if (event.text === "r") {
            Installer.start();
            event.accepted = true;
        } else if (event.text === "q") {
            Qt.quit();
            event.accepted = true;
        }
    }

    // the progress is the line above, filling; here what it is doing and the log
    Column {
        width: parent.width
        spacing: Theme.u(20)

        Column {
            width: parent.width
            spacing: Theme.u(6)
            Text {
                // a long step (a build, a big download) says how long it has been: it is not stuck
                readonly property int s: Installer.stepSeconds
                text: Installer.doing + "  ·  " + Math.round(Installer.percent) + " %"
                    + (s >= 20 && Installer.installing ? "  ·  " + (s >= 60 ? Math.floor(s / 60) + " min " : "") + s % 60 + " s" : "")
                color: Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.u(15)
            }
            Text {
                width: parent.width
                height: Theme.u(18)
                elide: Text.ElideRight
                text: Installer.detail
                color: Theme.accentSoft
                font.family: Theme.fontMono
                font.pixelSize: Theme.u(13)
            }
        }

        // the whole log, as far as the page has room for, following the end
        ListView {
            id: log
            width: parent.width
            height: Math.max(Theme.u(80), page.height - Theme.u(70))
            clip: true
            model: Installer.logTail
            boundsBehavior: Flickable.StopAtBounds
            onCountChanged: Qt.callLater(positionViewAtEnd)
            delegate: Text {
                required property string modelData
                width: log.width
                text: modelData
                wrapMode: Text.WrapAnywhere
                color: Theme.muted
                font.family: Theme.fontMono
                font.pixelSize: Theme.u(12)
            }
        }
    }
}

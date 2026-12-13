import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    id: page
    title: Installer.online ? "You are *online*." : "Get *online*."
    sub: Installer.online ? "The packages will come from the network." : "The packages come from the network. Skip it if you know better."
    hints: pw.visible ? [["enter", "connect"], ["esc", "back to the list", () => page.closeAsk()]] : [["↑↓", "move"], chosen && chosen.active ? ["enter", "go on"] : ["enter", "connect", () => page.connect()], ["r", "look again", () => Installer.scanWifi()], ["→", "go on"], ["←", "back"]]
    typing: pw.visible

    // The selection follows a network, not a row: a scan sorts the list again (by signal, the joined one moves), and
    // an index then pointed at another network, which Enter joined, dropping the one just connected.
    property string selSsid: ""
    readonly property int sel: Math.max(0, Installer.wifi.findIndex(w => w.ssid === selSsid))
    readonly property var chosen: Installer.wifi[sel]
    property bool asking: false
    property string askSsid: ""     // the network the password is for, whatever the list does meanwhile

    Component.onCompleted: {
        Installer.checkOnline();
        Installer.scanWifi();
    }

    function select(i) {
        const w = Installer.wifi[i];
        if (w)
            selSsid = w.ssid;
    }

    // Enter on the network already joined goes on, like →
    function connect() {
        if (!chosen)
            return;
        if (chosen.active) {
            Installer.next();
        } else if (chosen.secured) {
            askSsid = chosen.ssid;
            asking = true;
            pwField.text = "";
            pwField.forceActive();
        } else {
            Installer.connectWifi(chosen.ssid, "");
        }
    }

    // the keys back to the page: a focus scope would hand them to the hidden field it last held
    function closeAsk() {
        asking = false;
        pwField.focus = false;
        page.forceActiveFocus();
    }

    // joined: on to the next step, after a beat to read "connected"
    Connections {
        target: Installer
        function onWifiJoined() {
            joined.restart();
        }
    }
    Timer {
        id: joined
        interval: 700
        onTriggered: if (Installer.current === "network")
            Installer.next()
    }

    Keys.onPressed: event => {
        if (asking) {
            if (event.key === Qt.Key_Escape) {
                closeAsk();
                event.accepted = true;
            }
            return;
        }
        if (event.key === Qt.Key_Down) {
            select(Math.min(Installer.wifi.length - 1, sel + 1));
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            select(Math.max(0, sel - 1));
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (chosen) {
                connect();
                event.accepted = true;
            }
        } else if (event.text === "r") {
            Installer.scanWifi();
            event.accepted = true;
        }
    }

    Column {
        width: parent.width
        spacing: Theme.u(12)

        Text {
            visible: Installer.wifi.length === 0 && !Installer.wifiScanning
            text: "No Wi-Fi network found. A cable works without asking."
            color: Theme.read
            font.family: Theme.fontUi
            font.pixelSize: Theme.u(15)
        }

        ListView {
            id: list
            width: parent.width
            height: Math.min(contentHeight, page.height - Theme.u(150))
            clip: true
            model: Installer.wifi
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: page.sel
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: ListRow {
                required property var modelData
                required property int index
                label: modelData.ssid
                sub: (Installer.wifiConnecting === modelData.ssid ? "connecting…  ·  " : modelData.active ? "connected  ·  " : "") + (modelData.secured ? "locked  ·  " : "") + modelData.signal + " %"
                subColor: modelData.active ? Theme.ok : Theme.muted
                selected: index === page.sel
                onClicked: {
                    page.select(index);
                    page.connect();
                }
            }
        }

        Item {
            id: pw
            visible: page.asking
            width: parent.width
            height: Theme.u(42)
            Entry {
                id: pwField
                secret: true
                placeholder: "password for " + page.askSsid
                onAccepted: {
                    Installer.connectWifi(page.askSsid, text);
                    page.closeAsk();
                }
            }
        }

        ListRow {
            label: Installer.wifiScanning ? "Looking for networks…" : "Look again"
            sub: "r"
            disabled: Installer.wifiScanning
            onClicked: Installer.scanWifi()
        }

        Text {
            readonly property bool busy: Installer.wifiConnecting !== ""
            text: busy ? "connecting to " + Installer.wifiConnecting + "…" : Installer.wifiMessage
            visible: text !== ""
            color: busy ? Theme.muted : Theme.error
            font.family: Theme.fontMono
            font.pixelSize: Theme.u(13)
        }
    }
}

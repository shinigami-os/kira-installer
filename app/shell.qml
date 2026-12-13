//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic

import QtQuick
import TheLine.Ui
import Quickshell
import qs.components
import qs.services

// The Kira Linux installer, a Quickshell app drawn like The Line's lock screen: one line across the screen. Above it,
// the question and the machine; below it, the choice and the answers given so far. Every step is a tick on the line;
// while it installs, the line itself fills.
// Launched by launch.sh, inside cage, on the live medium: no session, no login, nothing to start by hand.
// KI_DRY=1 tries the whole thing in a window without writing to any disk. KIRA_REDUCE_MOTION=1 turns the motion off.
//
// Keys: → / enter go on, ← back, ↑↓ move in a list, a letter picks an option, esc asks before powering off
// (there is nothing to leave to on the live medium; with KI_DRY=1 it just closes the window).
// On a screen with a text field the field owns ← and →: alt+← goes back there.
ShellRoot {
    FloatingWindow {
        id: win
        visible: true
        color: Theme.bg
        title: "Kira Linux installer"
        implicitWidth: Quickshell.screens[0]?.width ?? 1280
        implicitHeight: Quickshell.screens[0]?.height ?? 800

        Item {
            id: stage
            anchors.fill: parent
            focus: true

            // The kit's sizes are written for The Line's shell; the installer grows them gently with the screen
            // (x1.15 at 1080p), not with its full height, or titles and fields get loud on a big screen.
            Binding {
                target: Theme
                property: "scale"
                value: Math.max(0.85, 1 + (stage.height / 768 - 1) * 0.375)
            }
            Binding {
                target: Anim
                property: "reduce"
                value: Quickshell.env("KIRA_REDUCE_MOTION") === "1"
            }

            Component.onCompleted: Installer.probeAll()

            readonly property var page: loader.item
            readonly property int count: Installer.steps.length

            // the layout: the line at 43 % of the height, the question and the choice from 14 % of the width, the
            // machine and the answers in a column from 64 % to 86 %
            readonly property real lineY: Math.round(height * 0.43)
            readonly property real qX: Math.round(width * 0.14)
            readonly property real colX: Math.round(width * 0.64)
            readonly property real colW: Math.round(width * 0.86) - colX
            function tickX(i) {
                return Math.round(width * (0.14 + 0.72 * i / (count - 1)));
            }

            function pageFile(id) {
                return "pages/" + id.charAt(0).toUpperCase() + id.slice(1) + "Page.qml";
            }

            // The leave dialog is asked to take the keyboard, but the page keeps it for itself whenever it can (a text
            // field, a list): while the question is up the page is switched off, so the keys come here.
            function dismissLeave() {
                Installer.leaving = false;
                if (stage.page)
                    stage.page.forceActiveFocus();
            }

            function leave() {
                if (!Installer.locked)
                    Installer.leaving = true;
            }

            // a hint clicked: its own function, or what its key does everywhere
            function hintAction(h) {
                if (h[2])
                    return h[2];
                if (h[0] === "→" || h[0] === "enter")
                    return () => {
                        if (stage.page && stage.page.ready)
                            Installer.next();
                    };
                if (h[0] === "←" || h[0] === "alt+←")
                    return () => Installer.back();
                if (h[0] === "esc")
                    return () => stage.leave();
                return null;
            }

            Keys.onPressed: event => {
                if (Installer.leaving) {
                    if (event.text === "y")
                        Installer.powerOff();
                    else if (event.text === "n" || event.key === Qt.Key_Escape)
                        stage.dismissLeave();
                    event.accepted = true;
                    return;
                }
                const p = stage.page;
                const typing = p && p.typing;
                const alt = (event.modifiers & Qt.AltModifier) !== 0;
                if (event.key === Qt.Key_Escape) {
                    stage.leave();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left && (!typing || alt)) {
                    Installer.back();
                    event.accepted = true;
                } else if ((event.key === Qt.Key_Right && (!typing || alt)) || ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !typing)) {
                    if (p && p.ready)
                        Installer.next();
                    event.accepted = true;
                }
            }

            // ---- the top: the name, and what kind of run this is ----
            Row {
                x: Theme.u(40)
                y: Theme.u(28)
                spacing: Theme.u(12)
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    height: Theme.u(20)
                    fillMode: Image.PreserveAspectFit
                    source: "assets/kira-logo.png"
                    smooth: true
                    mipmap: true
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "KIRA INSTALLER"
                    color: Theme.muted
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(11)
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.u(2)
                }
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: Theme.u(40)
                y: Theme.u(30)
                text: Installer.dry ? "dry run, nothing is written" : ""
                color: Theme.accentSoft
                font.family: Theme.fontMono
                font.pixelSize: Theme.u(12)
            }

            // ---- above the line: the question ----
            Column {
                x: stage.qX
                width: stage.colX - stage.qX - Theme.u(56)
                y: stage.lineY - Theme.u(30) - height
                spacing: Theme.u(10)

                Sentence {
                    width: parent.width
                    y: (1 - opacity) * Theme.u(4)
                    markup: stage.page ? stage.page.title : ""
                    mark: stage.page && stage.page.destructive ? Theme.error : Theme.accentSoft
                    font.pixelSize: Theme.u(30)
                    font.weight: Font.Light
                    opacity: stage.page ? stage.page.prog(0) : 0
                }
                Text {
                    width: Math.min(parent.width, Theme.u(600))
                    text: stage.page ? stage.page.sub : ""
                    visible: text !== ""
                    wrapMode: Text.WordWrap
                    lineHeight: 1.3
                    color: Theme.read
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(15)
                    opacity: stage.page ? stage.page.prog(Anim.itemStart) : 0
                }
            }

            // ---- above the line, right: the machine it is installing on ----
            Column {
                x: stage.colX
                width: stage.colW
                y: stage.lineY - Theme.u(30) - height
                spacing: Theme.u(4)

                Text {
                    bottomPadding: Theme.u(6)
                    text: "THIS MACHINE"
                    color: Theme.faint
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.u(1.6)
                }
                Repeater {
                    model: [
                        ["boot", Installer.checked ? (Installer.uefi ? "uefi" : "bios, not supported") : "…"],
                        ["cpu", Installer.cpu !== "" ? Installer.cpu + (Installer.cores > 0 ? ", " + Installer.cores + " threads" : "") : "…"],
                        ["memory", Installer.memBytes > 0 ? Installer.human(Installer.memBytes) : "…"],
                        ["disks", Installer.disks.length > 0 ? Installer.disks.filter(d => !d.live).map(d => d.name + " " + Installer.human(d.bytes)).join(", ") : "…"],
                        ["network", Installer.online ? "online" : "offline"]
                    ]
                    Item {
                        required property var modelData
                        width: parent.width
                        height: Theme.u(20)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData[0]
                            color: Theme.faint
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.u(12)
                        }
                        Text {
                            x: Theme.u(76)
                            width: parent.width - x
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData[1]
                            elide: Text.ElideRight
                            color: modelData[1] === "online" ? Theme.ok : (modelData[1].startsWith("bios") ? Theme.error : Theme.read)
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.u(12)
                        }
                    }
                }
            }

            // ---- the line, a tick per step ----
            Item {
                id: line
                y: stage.lineY
                width: stage.width
                height: 1

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.borderStrong
                }
                // installing fills it from the left edge, all of it when it is done
                Rectangle {
                    width: parent.width * (Installer.current === "done" ? 1 : Installer.current === "install" ? Installer.percent / 100 : 0)
                    height: 1
                    color: Installer.failure !== "" ? Theme.error : Theme.accent
                    Behavior on width {
                        NumberAnimation { duration: Anim.panel; easing.type: Anim.easing }
                    }
                }

                Repeater {
                    model: Installer.steps
                    Item {
                        id: tick
                        required property string modelData
                        required property int index
                        readonly property bool past: index < Installer.index
                        readonly property bool reachable: past && !Installer.locked

                        x: stage.tickX(index) - width / 2
                        y: -height / 2
                        width: Theme.u(16)
                        height: Theme.u(24)

                        Rectangle {
                            anchors.centerIn: parent
                            width: 1
                            height: Theme.u(11)
                            color: tick.past ? (hover.hovered && tick.reachable ? Theme.accentSoft : Theme.text) : Theme.border
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: -height - Theme.u(2)
                            text: (Installer.names[tick.modelData] ?? tick.modelData).toLowerCase()
                            visible: hover.hovered && tick.reachable
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.u(11)
                        }
                        HoverHandler {
                            id: hover
                            cursorShape: tick.reachable ? Qt.PointingHandCursor : Qt.ArrowCursor
                        }
                        TapHandler {
                            onTapped: if (tick.reachable)
                                Installer.goTo(tick.modelData)
                        }
                    }
                }

                // the step it is on: the accent marker, its number and name under it
                Rectangle {
                    x: stage.tickX(Installer.index) - width / 2
                    y: -1
                    width: Theme.u(14)
                    height: 3
                    color: Theme.accent
                    Behavior on x {
                        NumberAnimation { duration: Anim.workspace; easing.type: Anim.easing }
                    }
                }
                Text {
                    x: Math.max(Theme.u(8), Math.min(stage.width - width - Theme.u(8), stage.tickX(Installer.index) - Theme.u(7)))
                    y: Theme.u(12)
                    text: String(Installer.index + 1).padStart(2, "0") + "  " + (Installer.names[Installer.current] ?? Installer.current).toLowerCase()
                    color: Theme.muted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.u(12)
                    Behavior on x {
                        NumberAnimation { duration: Anim.workspace; easing.type: Anim.easing }
                    }
                }
            }

            // ---- below the line: the choice ----
            Loader {
                id: loader
                x: stage.qX
                y: stage.lineY + Theme.u(48)
                width: stage.page && stage.page.wide ? Math.round(stage.width * 0.72) : Math.min(Theme.u(640), stage.colX - stage.qX - Theme.u(56))
                height: foot.y - y - Theme.u(24)
                source: stage.pageFile(Installer.current)
                enabled: !Installer.leaving
                onLoaded: item.forceActiveFocus()
            }

            // ---- below the line, right: the answers so far, the one being given lit; a past one takes you back ----
            Column {
                x: stage.colX
                y: stage.lineY + Theme.u(48)
                width: stage.colW
                visible: !(stage.page && stage.page.wide)
                spacing: 0

                readonly property var given: Installer.steps.map((id, i) => ({
                    id: id,
                    i: i,
                    v: i <= Installer.index ? Installer.answer(id) : ""
                })).filter(s => s.v !== "")
                // a short screen squeezes the rows rather than running into the hints
                readonly property real rowH: Math.max(Theme.u(20), Math.min(Theme.u(28), (stage.height - Theme.u(40) - y - Theme.u(24)) / Math.max(1, given.length)))

                Text {
                    bottomPadding: Theme.u(8)
                    text: "SO FAR"
                    color: Theme.faint
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(10)
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.u(1.6)
                }
                Text {
                    visible: parent.given.length === 0
                    text: "Your answers gather here."
                    color: Theme.faint
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(14)
                }
                Repeater {
                    model: parent.given
                    Rectangle {
                        id: ans
                        required property var modelData
                        readonly property bool now: modelData.i === Installer.index
                        readonly property bool reachable: modelData.i < Installer.index && !Installer.locked

                        width: parent.width
                        height: parent.rowH
                        color: ansHover.hovered && reachable ? Theme.surface : "transparent"

                        Rectangle {
                            width: 2
                            height: parent.height
                            color: Theme.accent
                            visible: ans.now
                        }
                        Text {
                            x: Theme.u(12)
                            anchors.verticalCenter: parent.verticalCenter
                            width: Theme.u(110)
                            elide: Text.ElideRight
                            text: Installer.names[ans.modelData.id] ?? ans.modelData.id
                            color: ans.now ? Theme.text : Theme.muted
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.u(13)
                        }
                        Text {
                            x: Theme.u(128)
                            width: parent.width - x - Theme.u(8)
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft
                            text: ans.modelData.v
                            color: ans.now ? Theme.accentSoft : Theme.read
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.u(12)
                        }
                        Rectangle {
                            y: parent.height - 1
                            width: parent.width
                            height: 1
                            color: Theme.border
                            opacity: 0.6
                        }
                        HoverHandler {
                            id: ansHover
                            cursorShape: ans.reachable ? Qt.PointingHandCursor : Qt.ArrowCursor
                        }
                        TapHandler {
                            onTapped: if (ans.reachable)
                                Installer.goTo(ans.modelData.id)
                        }
                    }
                }
            }

            // ---- the bottom: why not, and what the keys do (each one a button) ----
            Column {
                id: foot
                x: stage.qX
                width: stage.width - 2 * stage.qX
                y: stage.height - Theme.u(40) - height
                spacing: Theme.u(14)
                enabled: !Installer.leaving

                Text {
                    width: parent.width
                    text: stage.page ? stage.page.notice : ""
                    visible: text !== ""
                    wrapMode: Text.WordWrap
                    color: Theme.error
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.u(13)
                }

                Flow {
                    width: parent.width
                    spacing: Theme.u(22)
                    Repeater {
                        model: stage.page ? stage.page.hints : []
                        Item {
                            id: hintItem
                            required property var modelData
                            readonly property var act: stage.hintAction(modelData)
                            readonly property bool off: (modelData[0] === "→" || (modelData[0] === "enter" && !modelData[2])) && !(stage.page && stage.page.ready)

                            width: hintRow.implicitWidth
                            height: Theme.u(26)
                            opacity: off ? 0.35 : 1

                            Row {
                                id: hintRow
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.u(9)
                                KeyCap {
                                    visible: hintItem.modelData[0] !== ""
                                    height: Theme.u(26)
                                    label: hintItem.modelData[0]
                                    lit: hintItem.modelData[0] === "→" || hintItem.modelData[0] === "enter" || (hintHover.hovered && hintItem.act !== null && !hintItem.off)
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: hintItem.modelData[1]
                                    color: hintHover.hovered && hintItem.act !== null && !hintItem.off ? Theme.text : Theme.muted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.u(14)
                                }
                            }
                            HoverHandler {
                                id: hintHover
                                cursorShape: hintItem.act !== null && !hintItem.off ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }
                            TapHandler {
                                onTapped: if (hintItem.act !== null && !hintItem.off)
                                    hintItem.act()
                            }
                        }
                    }
                }
            }

            LeaveDialog {
                id: leave
                anchors.fill: parent
                lineY: stage.lineY
                open: Installer.leaving
                question: Installer.dry ? "leave the installer?" : "power off the computer?"
                yes: Installer.dry ? "leave" : "power off"
                onConfirmed: Installer.powerOff()
                onDismissed: stage.dismissLeave()
            }
        }
    }
}

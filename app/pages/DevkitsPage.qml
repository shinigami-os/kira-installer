import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    id: page
    title: "Any *dev kits*?"
    sub: "Languages and tools, ready to use. Nothing is needed here: more can be added later with flux install kira-devkit-name."
    hints: [["↑↓", "move"], ["space", "pick", () => page.toggle(page.kits[list.currentIndex].name)], ["a", "all or none", () => Installer.devkits = Installer.devkits.length === page.kits.length ? [] : page.kits.map(k => k.name)], ["→", "go on"], ["←", "back"]]

    readonly property var kits: [
        { name: "c", label: "C and C++", sub: "compiler, debugger, build systems, tracing tools" },
        { name: "clang", label: "Clang and LLVM", sub: "clang, lld, the llvm tools, clang-tidy" },
        { name: "rust", label: "Rust", sub: "rustc, cargo, clippy, rustfmt" },
        { name: "go", label: "Go", sub: "compiler, tooling, the delve debugger" },
        { name: "zig", label: "Zig", sub: "compiler and build system" },
        { name: "python", label: "Python", sub: "interpreter, pip, virtualenv" },
        { name: "web", label: "Web", sub: "Node.js, npm, TypeScript" },
        { name: "java", label: "Java", sub: "OpenJDK, Maven, Gradle" },
        { name: "kotlin", label: "Kotlin", sub: "kotlinc with OpenJDK" },
        { name: "dotnet", label: ".NET", sub: "the .NET 8 SDK" },
        { name: "php", label: "PHP", sub: "PHP 8.4, Composer" },
        { name: "ruby", label: "Ruby", sub: "interpreter, headers for gems, Bundler" },
        { name: "perl", label: "Perl", sub: "interpreter and documentation" },
        { name: "lua", label: "Lua", sub: "interpreter" },
        { name: "haskell", label: "Haskell", sub: "GHC and Stack" },
        { name: "erlang", label: "Erlang", sub: "OTP runtime, rebar3" },
        { name: "elixir", label: "Elixir", sub: "Elixir with Erlang/OTP, mix" },
        { name: "r", label: "R", sub: "the R language for statistics" },
        { name: "fpga", label: "FPGA and RISC-V", sub: "Yosys, nextpnr, Verilator, Icarus, GTKWave" },
        { name: "docker", label: "Docker", sub: "docker, dockerd and its service" },
        { name: "podman", label: "Podman", sub: "daemonless containers, compose, buildah, skopeo" },
        { name: "postgresql", label: "PostgreSQL", sub: "server and client, running out of the box" },
        { name: "mariadb", label: "MariaDB", sub: "server and client, running out of the box" }
    ]

    function toggle(name) {
        const i = Installer.devkits.indexOf(name);
        const next = Installer.devkits.slice();
        if (i >= 0)
            next.splice(i, 1);
        else
            next.push(name);
        Installer.devkits = next;
    }

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Down) {
            list.currentIndex = Math.min(kits.length - 1, list.currentIndex + 1);
        } else if (event.key === Qt.Key_Up) {
            list.currentIndex = Math.max(0, list.currentIndex - 1);
        } else if (event.key === Qt.Key_Space) {
            toggle(kits[list.currentIndex].name);
        } else if (event.text === "a") {
            Installer.devkits = Installer.devkits.length === kits.length ? [] : kits.map(k => k.name);
        } else {
            return;
        }
        event.accepted = true;
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        model: page.kits
        currentIndex: 0
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool on: Installer.devkits.indexOf(modelData.name) >= 0
            readonly property bool here: ListView.isCurrentItem

            width: list.width
            height: Theme.u(46)
            color: here || hover.hovered ? Theme.row : "transparent"

            Rectangle {
                width: 2
                height: parent.height
                color: Theme.accent
                opacity: row.here ? 1 : 0
            }

            Rectangle {
                id: box
                x: Theme.u(18)
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.u(16)
                height: width
                color: row.on ? Theme.accent : "transparent"
                border.width: 1
                border.color: row.on ? Theme.accent : Theme.borderStrong
            }

            Column {
                x: Theme.u(50)
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - Theme.u(18)
                spacing: Theme.u(2)
                Text {
                    width: parent.width
                    text: row.modelData.label
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(15)
                    font.weight: row.on ? Font.Medium : Font.Normal
                }
                Text {
                    width: parent.width
                    text: row.modelData.sub
                    elide: Text.ElideRight
                    color: row.on ? Theme.read : Theme.muted
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.u(12)
                }
            }

            HoverHandler {
                id: hover
                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                onTapped: {
                    list.currentIndex = row.index;
                    page.toggle(row.modelData.name);
                }
            }
        }
    }
}

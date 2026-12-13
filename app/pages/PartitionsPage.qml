import QtQuick
import TheLine.Ui
import qs.components
import qs.services

// The manual layout, like a partition editor but one decision at a time: every disk, its partitions and its free
// space on the left; on the right, what the selected row can become, one letter each. Nothing is written here.
Page {
    id: page
    title: "Where does *everything* go?"
    sub: "Pick a row, then what it becomes. Nothing is written before the review."
    typing: sizeField.activeFocus || mountField.activeFocus
    ready: Partitions.ok
    notice: Partitions.message
    wide: true
    hints: typing ? [["enter", "apply"], ["esc", "back to the list", () => page.takeKeys()]] : [["↑↓", "move"], ["a–z", "what it becomes"]].concat(row && row.kind === "new" ? [["tab", "size"]] : []).concat([["→", "go on"], ["←", "back"]])

    property string selKey: ""
    // where the selection was, for when its row goes away (deleted, merged into free space)
    property string lastDisk: ""
    property real lastPos: 0
    property bool askMount: false

    readonly property var rows: Partitions.rows
    readonly property int sel: rows.findIndex(r => r.key === selKey)
    readonly property var row: sel >= 0 ? rows[sel] : null
    readonly property var options: optionsFor(row)

    function select(key) {
        selKey = key;
        const r = rows.find(r => r.key === key);
        if (r) {
            lastDisk = r.disk;
            lastPos = r.start;
        }
        askMount = false;
    }

    // the keys back to the list: a focus scope would hand them to the field it last held
    function takeKeys() {
        sizeField.focus = false;
        mountField.focus = false;
        page.forceActiveFocus();
    }

    function syncSize() {
        if (row && row.kind === "new")
            sizeField.text = String(Math.round(row.mib / 1024 * 10) / 10);
    }

    onRowsChanged: {
        if (rows.length === 0)
            return;
        if (selKey === "") {
            const first = rows.find(r => r.disk === Installer.disk && r.kind === "free") ?? rows.find(r => r.disk === Installer.disk && r.kind !== "disk") ?? rows.find(r => !(r.d && r.d.live));
            if (first)
                select(first.key);
        } else if (sel < 0) {
            selKey = Partitions.keyAt(lastDisk, lastPos);
        }
        Qt.callLater(() => list.positionViewAtIndex(page.sel, ListView.Contain));
    }
    onSelChanged: list.positionViewAtIndex(sel, ListView.Contain)
    onRowChanged: syncSize()

    Component.onCompleted: {
        if (!Partitions.probed)
            Partitions.probe();
        else
            rowsChanged();
    }

    readonly property var roles: [
        { key: "s", mount: "/", label: "The system", sub: "/" },
        { key: "h", mount: "/home", label: "Your files", sub: "/home" },
        { key: "e", mount: "/boot/efi", label: "EFI boot", sub: "starts the computer" },
        { key: "w", mount: "swap", label: "Swap", sub: "memory on disk" },
        { key: "o", mount: "", label: "Somewhere else", sub: "/var, /data…" }
    ]

    function optionsFor(r) {
        if (!r)
            return [];
        if (r.kind === "disk") {
            if (r.d.live)
                return [];
            return [
                { key: "t", label: "Erase it: a new partition table", sub: "every partition goes", danger: true, on: !!Partitions.fresh[r.disk] },
                { key: "u", label: "Undo my changes on it", sub: "", disabled: !Partitions.changed(r.disk) }
            ];
        }
        const mount = r.use ? r.use.mount : "";
        const out = [];
        if (r.kind === "part")
            out.push({ key: "n", label: "Leave it alone", sub: "", on: !r.use });
        for (const o of roles)
            out.push({
                key: o.key,
                label: o.label,
                sub: o.mount === "" && mount !== "" && Partitions.standard.indexOf(mount) < 0 ? mount : o.sub,
                on: mount !== "" && (o.mount === mount || (o.mount === "" && Partitions.standard.indexOf(mount) < 0)) || (o.key === "o" && askMount)
            });
        if (r.kind === "part")
            out.push({ key: "x", label: "Delete it", sub: Partitions.diskOf(r.disk).table === "gpt" ? "its space becomes free" : "", danger: true });
        if (r.kind === "new")
            out.push({ key: "x", label: "Remove it", sub: "the space is free again", danger: false });
        return out;
    }

    // what happens to an existing partition that is used: keep its files or erase it
    readonly property var formatOptions: !askMount && row && row.kind === "part" && row.use && row.use.mount !== "swap" && row.use.mount !== "/" ? [
        { key: "k", label: "Keep its files", on: !row.use.format, disabled: !Partitions.canKeep(row.p, row.use.mount) },
        { key: "f", label: "Erase it, a new " + Partitions.fsName(Partitions.fsFor(row.use.mount)), on: row.use.format, danger: true }
    ] : []

    function act(key) {
        const r = row;
        if (!r)
            return false;
        if (r.kind === "disk") {
            if (r.d.live)
                return false;
            if (key === "t")
                select(Partitions.newTable(r.disk));
            else if (key === "u" && Partitions.changed(r.disk))
                select(Partitions.undo(r.disk));
            else
                return false;
            return true;
        }
        const role = roles.find(o => o.key === key);
        if (role) {
            if (role.mount === "") {
                askMount = true;
                mountField.text = r.use && Partitions.standard.indexOf(r.use.mount) < 0 ? r.use.mount : "";
                mountField.forceActive();
            } else {
                select(Partitions.assign(r, role.mount));
            }
            return true;
        }
        if (key === "n" && r.kind === "part") {
            select(Partitions.leave(r));
            return true;
        }
        if (key === "x" && (r.kind === "part" || r.kind === "new")) {
            select(Partitions.remove(r));
            return true;
        }
        if ((key === "k" || key === "f") && formatOptions.length > 0) {
            select(Partitions.setFormat(r, key === "f"));
            return true;
        }
        return false;
    }

    function applyMount() {
        const typed = mountField.text.trim();
        const m = typed.length > 1 ? typed.replace(/\/+$/, "") : typed;
        if (Partitions.standard.indexOf(m) < 0 && !Partitions.validMount(m)) {
            Partitions.message = m === "" ? "type where it goes, like /data" : m + " cannot be a partition of its own: lower case letters, digits, - _ . and not a system directory.";
            return;
        }
        select(Partitions.assign(row, m));
        Qt.callLater(takeKeys);
    }

    function applySize() {
        const gib = parseFloat(sizeField.text.replace(",", "."));
        if (row && row.kind === "new" && gib > 0)
            Partitions.resize(row, gib * 1024);
        syncSize();
        Qt.callLater(takeKeys);
    }

    function move(d) {
        let i = sel + d;
        while (i >= 0 && i < rows.length && rows[i].kind === "disk" && rows[i].d.live)
            i += d;
        if (i >= 0 && i < rows.length) {
            Partitions.message = "";
            select(rows[i].key);
        }
    }

    focus: true
    // a text field emits accepted but lets enter go on up: it must not reach the window, which would go to the next step
    Keys.onPressed: event => {
        if (page.typing) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                page.askMount = false;
                page.syncSize();
                page.takeKeys();
                event.accepted = true;
            }
            return;
        }
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier))
            return;
        if (event.key === Qt.Key_Down) {
            move(1);
        } else if (event.key === Qt.Key_Up) {
            move(-1);
        } else if (event.key === Qt.Key_Tab && row && row.kind === "new") {
            sizeField.forceActive();
        } else if (event.text === "" || !act(event.text.toLowerCase())) {
            return;
        }
        event.accepted = true;
    }

    // ---- colours for what a row becomes ----
    function tint(r) {
        if (!r || r.kind === "free")
            return "transparent";
        if (r.use && r.use.mount === "/")
            return Theme.accent;
        if (r.use)
            return Theme.accentSoft;
        return Theme.borderStrong;
    }
    function becomes(r) {
        if (!r || !r.use)
            return "";
        const m = r.use.mount === "/boot/efi" ? "EFI" : r.use.mount;
        if (r.kind === "new" || r.use.mount === "swap")
            return "→ " + m;
        return "→ " + m + (r.use.format ? ", erased" : ", kept");
    }

    // ---- the list ----
    ListView {
        id: list
        width: parent.width - editor.width - Theme.u(28)
        height: parent.height - status.height - Theme.u(10)
        clip: true
        model: page.rows
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: item
            required property var modelData
            required property int index
            readonly property var r: modelData
            readonly property bool here: index === page.sel
            readonly property bool off: r.kind === "disk" && r.d.live

            width: list.width
            height: r.kind === "disk" ? Theme.u(index === 0 ? 50 : 62) : Theme.u(38)

            Rectangle {
                anchors.fill: parent
                anchors.topMargin: item.r.kind === "disk" && item.index > 0 ? Theme.u(12) : 0
                color: item.here || hover.hovered && !item.off ? Theme.row : "transparent"
                opacity: item.off ? 0.5 : 1

                Rectangle {
                    width: 2
                    height: parent.height
                    color: Theme.accent
                    opacity: item.here ? 1 : 0
                }

                // a disk: its name, what it is, and a bar of what is on it
                Column {
                    visible: item.r.kind === "disk"
                    x: Theme.u(14)
                    width: parent.width - Theme.u(28)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.u(6)
                    Item {
                        width: parent.width
                        height: diskName.height
                        Text {
                            id: diskName
                            text: "/dev/" + item.r.disk
                            color: Theme.text
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.u(15)
                            font.weight: Font.Medium
                        }
                        Text {
                            x: diskName.width + Theme.u(10)
                            anchors.baseline: diskName.baseline
                            width: parent.width - x - diskInfo.width - Theme.u(10)
                            elide: Text.ElideRight
                            text: item.r.d ? item.r.d.model : ""
                            color: Theme.muted
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.u(13)
                        }
                        Text {
                            id: diskInfo
                            anchors.right: parent.right
                            anchors.baseline: diskName.baseline
                            text: !item.r.d ? "" : item.r.d.live ? "the medium you booted from" : Installer.human(item.r.d.bytes) + "  " + (Partitions.fresh[item.r.disk] ? "new GPT" : item.r.d.table === "gpt" ? "GPT" : item.r.d.table === "dos" ? "MBR" : "no table")
                            color: item.r.d && item.r.d.live ? Theme.error : Theme.muted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.u(12)
                        }
                    }
                    Rectangle {
                        width: parent.width
                        height: Theme.u(6)
                        color: Theme.inset
                        visible: !!item.r.d && !item.r.d.live
                        Repeater {
                            model: page.rows.filter(o => o.disk === item.r.disk && o.kind !== "disk" && o.kind !== "free")
                            Rectangle {
                                required property var modelData
                                x: parent.width * modelData.start / item.r.mib
                                width: Math.max(1, parent.width * modelData.mib / item.r.mib - 1)
                                height: parent.height
                                color: page.tint(modelData)
                                opacity: page.row && page.row.key === modelData.key ? 1 : 0.75
                            }
                        }
                    }
                }

                // a partition, a new one, or free space
                Item {
                    visible: item.r.kind !== "disk"
                    anchors.fill: parent
                    Rectangle {
                        x: Theme.u(18)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.u(4)
                        height: Theme.u(14)
                        color: page.tint(item.r)
                        border.width: item.r.kind === "free" ? 1 : 0
                        border.color: Theme.borderStrong
                    }
                    Text {
                        id: partName
                        x: Theme.u(32)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.u(118)
                        elide: Text.ElideRight
                        text: item.r.kind === "free" ? "free space" : item.r.kind === "new" ? "new" : item.r.kind === "part" ? item.r.p.name : ""
                        color: item.r.kind === "free" ? Theme.muted : item.r.kind === "new" ? Theme.accentSoft : Theme.text
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.u(13)
                    }
                    Text {
                        x: partName.x + partName.width + Theme.u(8)
                        anchors.verticalCenter: parent.verticalCenter
                        width: dest.x - x - Theme.u(8)
                        elide: Text.ElideRight
                        text: item.r.kind === "part" ? [item.r.p.esp ? "EFI" : "", item.r.p.fs !== "" ? Partitions.fsName(item.r.p.fs) : "", item.r.p.label].filter(s => s !== "").join("  ") : item.r.kind === "new" ? Partitions.fsName(Partitions.fsFor(item.r.use.mount)) : ""
                        color: Theme.muted
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.u(13)
                    }
                    Text {
                        id: dest
                        anchors.right: size.left
                        anchors.rightMargin: Theme.u(14)
                        anchors.verticalCenter: parent.verticalCenter
                        text: page.becomes(item.r)
                        color: item.r.use && item.r.use.mount === "/" ? Theme.accentSoft : Theme.read
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.u(12)
                    }
                    Text {
                        id: size
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.u(14)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.u(74)
                        horizontalAlignment: Text.AlignRight
                        text: Installer.humanMib(item.r.mib)
                        color: Theme.muted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.u(12)
                    }
                }

                HoverHandler {
                    id: hover
                    cursorShape: item.off ? Qt.ArrowCursor : Qt.PointingHandCursor
                }
                TapHandler {
                    onTapped: if (!item.off) {
                        Partitions.message = "";
                        page.select(item.r.key);
                        page.takeKeys();
                    }
                }
            }
        }

        Text {
            visible: !Partitions.probed
            leftPadding: Theme.u(14)
            text: "reading the disks…"
            color: Theme.muted
            font.family: Theme.fontMono
            font.pixelSize: Theme.u(13)
        }
    }

    // ---- what the selected row can become ----
    component Opt: Rectangle {
        id: opt
        property var o
        width: parent ? parent.width : 0
        height: Theme.u(30)
        color: o.on || hov.hovered && !o.disabled ? Theme.row : "transparent"
        opacity: o.disabled ? 0.4 : 1

        Rectangle {
            width: 2
            height: parent.height
            color: opt.o.danger ? Theme.error : Theme.accent
            opacity: opt.o.on ? 1 : 0
        }
        KeyCap {
            x: Theme.u(10)
            anchors.verticalCenter: parent.verticalCenter
            label: opt.o.key
            lit: !!opt.o.on
        }
        Text {
            x: Theme.u(44)
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - optSub.width - Theme.u(16)
            elide: Text.ElideRight
            text: opt.o.label
            color: opt.o.danger ? Theme.error : Theme.text
            font.family: Theme.fontUi
            font.pixelSize: Theme.u(14)
            font.weight: opt.o.on ? Font.Medium : Font.Normal
        }
        Text {
            id: optSub
            anchors.right: parent.right
            anchors.rightMargin: Theme.u(10)
            anchors.verticalCenter: parent.verticalCenter
            text: opt.o.sub ?? ""
            color: Theme.muted
            font.family: Theme.fontMono
            font.pixelSize: Theme.u(11)
        }
        HoverHandler {
            id: hov
            cursorShape: opt.o.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
        }
        TapHandler {
            onTapped: if (!opt.o.disabled && page.act(opt.o.key) && !page.askMount)
                page.takeKeys()
        }
    }

    Column {
        id: editor
        anchors.right: parent.right
        width: Theme.u(300)
        spacing: Theme.u(2)

        Text {
            width: parent.width
            elide: Text.ElideRight
            text: !page.row ? "" : page.row.kind === "disk" ? "/dev/" + page.row.disk : page.row.kind === "free" ? "Free space" : page.row.kind === "new" ? "A new partition" : page.row.p.name
            color: Theme.text
            font.family: Theme.fontUi
            font.pixelSize: Theme.u(18)
            font.weight: Font.Medium
        }
        Text {
            width: parent.width
            bottomPadding: Theme.u(10)
            wrapMode: Text.WordWrap
            text: {
                const r = page.row;
                if (!r)
                    return "";
                if (r.kind === "disk")
                    return r.d.live ? "The medium the installer runs from. Nothing on it is touched." : [r.d.model, Installer.human(r.d.bytes), Partitions.fresh[r.disk] ? "a new GPT table" : r.d.table === "gpt" ? "GPT" : r.d.table === "dos" ? "MBR: partitions can be used or deleted; a new table makes room for new ones" : "no partition table yet: make one to use it"].filter(s => s !== "").join(" · ");
                if (r.kind === "free")
                    return Installer.humanMib(r.mib) + " on " + r.disk + ". What should a new partition here hold?";
                if (r.kind === "new")
                    return "On " + r.disk + ", " + Partitions.fsName(Partitions.fsFor(r.use.mount)) + ", made when you install.";
                const what = Partitions.describe(r.p) + (r.p.esp ? ", an EFI partition" : "");
                if (r.use && r.use.mount === "/")
                    return what + ". Erased for the system: a new ext4.";
                if (r.use && r.use.mount === "swap")
                    return what + ". Set up as new swap.";
                return what + ".";
            }
            color: Theme.read
            font.family: Theme.fontUi
            font.pixelSize: Theme.u(13)
        }

        // the size of a new partition, in GiB, up to what is free after it
        Item {
            visible: page.row !== null && page.row.kind === "new"
            width: parent.width
            height: visible ? Theme.u(48) : 0
            Field {
                id: sizeField
                width: Theme.u(120)
                height: Theme.u(40)
                onAccepted: page.applySize()
            }
            Text {
                x: sizeField.width + Theme.u(10)
                y: (Theme.u(40) - height) / 2
                text: "GiB, up to " + (page.row && page.row.kind === "new" ? Installer.humanMib(Partitions.maxEnd(page.row.c) - page.row.c.start) : "")
                color: Theme.muted
                font.family: Theme.fontMono
                font.pixelSize: Theme.u(12)
            }
        }

        Repeater {
            model: page.options
            Opt {
                required property var modelData
                o: modelData
            }
        }

        Item {
            visible: page.askMount
            width: parent.width
            height: visible ? Theme.u(48) : 0
            Field {
                id: mountField
                y: Theme.u(6)
                width: parent.width
                height: Theme.u(40)
                placeholder: "/data"
                onAccepted: page.applyMount()
            }
        }

        Item {
            width: 1
            height: page.formatOptions.length > 0 ? Theme.u(10) : 0
        }
        Repeater {
            model: page.formatOptions
            Opt {
                required property var modelData
                o: modelData
            }
        }
    }

    // ---- is it enough? ----
    Row {
        id: status
        y: parent.height - height
        height: Theme.u(22)
        spacing: Theme.u(22)
        Repeater {
            model: {
                const rows = Partitions.rows;
                const sys = rows.find(r => r.use && r.use.mount === "/");
                const esp = rows.find(r => r.use && r.use.mount === "/boot/efi");
                const swap = rows.filter(r => r.use && r.use.mount === "swap").reduce((n, r) => n + r.mib, 0);
                return [
                    { ok: sys && sys.mib >= Partitions.minRootMib, text: "system  /" + (sys ? "  " + Installer.humanMib(sys.mib) : "") },
                    { ok: !!esp, text: "EFI boot" + (esp ? "  " + Installer.humanMib(esp.mib) : "") },
                    { ok: null, text: "swap  " + (swap > 0 ? Installer.humanMib(swap) : "none") }
                ];
            }
            Text {
                required property var modelData
                text: (modelData.ok === null ? "· " : modelData.ok ? "✓ " : "✗ ") + modelData.text
                color: modelData.ok === null ? Theme.muted : modelData.ok ? Theme.ok : Theme.error
                font.family: Theme.fontMono
                font.pixelSize: Theme.u(12)
            }
        }
    }
}

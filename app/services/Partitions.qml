pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The manual layout: every disk with its partitions and free space, and the plan made of them. Nothing here touches a
// disk: the plan is a list of intentions, handed to the backend as text (planText) once the review is held.
// Positions are MiB from the start of the disk; existing partitions also keep their first sector, which is how the
// backend finds them again.
Singleton {
    id: root

    property bool probed: false
    // [{ name, model, bytes, live, table, mib, parts: [{ name, sector, start, end, mib, fs, label, esp }] }]
    property var disks: []
    property real ramMib: 0

    // ---- the plan ----
    property var fresh: ({})        // disk -> true: a new, empty GPT table
    property var removed: ({})      // partition -> true
    property var uses: ({})         // partition -> { mount, format }
    property var created: []        // [{ id, disk, start, end, mount }]
    property int nextId: 1
    property string message: ""     // why the last key did nothing, or what it moved

    readonly property real minRootMib: Installer.minMib
    readonly property var keepable: ["ext2", "ext3", "ext4", "vfat"]
    readonly property var standard: ["/", "/home", "/boot/efi", "swap"]

    readonly property var rows: build(disks, fresh, removed, uses, created)
    readonly property var problems: check(rows)
    readonly property bool ok: probed && problems.length === 0

    function probe() {
        partsProc.running = true;
    }

    // ---- what a row is ----
    function fsFor(mount) {
        return mount === "/boot/efi" ? "vfat" : (mount === "swap" ? "swap" : "ext4");
    }
    function fsName(fs) {
        return fs === "vfat" ? "FAT32" : fs;
    }
    function roleName(mount) {
        if (mount === "/")
            return "the system (/)";
        if (mount === "/home")
            return "your files (/home)";
        if (mount === "/boot/efi")
            return "EFI boot";
        return mount;
    }
    // ext and FAT are built into the kernel, so a partition kept with its files is sure to mount when Kira starts
    function canKeep(p, mount) {
        if (!p || mount === "/" || mount === "swap" || keepable.indexOf(p.fs) < 0)
            return false;
        return mount !== "/boot/efi" || p.fs === "vfat";
    }
    function diskOf(name) {
        return disks.find(d => d.name === name);
    }
    function changed(disk) {
        if (fresh[disk] || created.some(c => c.disk === disk))
            return true;
        const d = diskOf(disk);
        return d ? d.parts.some(p => removed[p.name] || uses[p.name]) : false;
    }
    function validMount(m) {
        if (!/^\/[a-z0-9_-][a-z0-9_.-]*(\/[a-z0-9_-][a-z0-9_.-]*)*$/.test(m))
            return false;
        return !/^\/(bin|sbin|lib|lib64|usr|etc|dev|proc|sys|run|mnt)(\/|$)/.test(m);
    }

    // ---- the rows the page lists: per disk, the disk, then its partitions and free space in order ----
    function build(disks, fresh, removed, uses, created) {
        const out = [];
        for (const d of disks) {
            out.push({ kind: "disk", key: "disk:" + d.name, disk: d.name, d: d, start: 0, mib: d.mib });
            if (d.live)
                continue;
            const isFresh = !!fresh[d.name];
            let items = [];
            if (!isFresh)
                for (const p of d.parts)
                    if (!removed[p.name])
                        items.push({ kind: "part", key: "part:" + p.name, disk: d.name, p: p, start: p.start, end: p.end, mib: p.mib, use: uses[p.name] ?? null });
            for (const c of created)
                if (c.disk === d.name)
                    items.push({ kind: "new", key: "new:" + c.id, disk: d.name, c: c, start: c.start, end: c.end, mib: c.end - c.start, use: { mount: c.mount, format: true } });
            items.sort((a, b) => a.start - b.start);
            // free space only where partitions can be added: a GPT table (an MBR one has to be replaced first).
            // From the first MiB to the last but one: the backup GPT lives at the very end
            if (isFresh || d.table === "gpt") {
                const all = [];
                let at = 1;
                for (const it of items) {
                    pushFree(all, d.name, at, it.start);
                    all.push(it);
                    at = Math.max(at, it.end);
                }
                pushFree(all, d.name, at, d.mib - 1);
                items = all;
            }
            for (const it of items)
                out.push(it);
        }
        return out;
    }
    function pushFree(list, disk, from, to) {
        const s = Math.ceil(from);
        const e = Math.floor(to);
        // the gaps alignment leaves between partitions are not worth a row: a free region holds at least an EFI partition
        if (e - s >= 100)
            list.push({ kind: "free", key: "free:" + disk + ":" + s, disk: disk, start: s, end: e, mib: e - s, use: null });
    }

    // the row of DISK at position MIB: where the selection goes when its row is gone
    function keyAt(disk, mib) {
        const on = rows.filter(r => r.disk === disk && r.kind !== "disk");
        const hit = on.find(r => mib >= r.start && mib < r.start + r.mib) ?? on.find(r => r.start >= mib) ?? on[on.length - 1];
        return hit ? hit.key : "disk:" + disk;
    }

    // who already has this mount point, said so the user finds it
    function holder(mount, exceptKey) {
        const r = rows.find(r => r.use && r.use.mount === mount && r.key !== exceptKey);
        if (!r)
            return "";
        return r.kind === "new" ? "the new partition on " + r.disk : r.p.name;
    }

    // how far a new partition may grow: up to whatever comes next on its disk
    function maxEnd(c) {
        const d = diskOf(c.disk);
        let end = d.mib - 1;
        for (const r of rows)
            if (r.disk === c.disk && (r.kind === "part" || r.kind === "new") && r.start > c.start)
                end = Math.min(end, Math.floor(r.start));
        return end;
    }

    // ---- changes; each returns the key the selection should move to ----
    function assign(row, mount) {
        message = "";
        if (mount !== "swap") {
            const other = holder(mount, row.key);
            if (other !== "") {
                message = mount + " is already " + other + ": change that one first.";
                return row.key;
            }
        }
        if (row.kind === "free") {
            let size = row.mib;
            if (mount === "/boot/efi")
                size = 512;
            else if (mount === "swap")
                size = Math.min(8192, Math.max(1024, Math.ceil(ramMib / 1024) * 1024));
            const c = { id: nextId++, disk: row.disk, start: row.start, end: row.start + Math.min(size, row.mib), mount: mount };
            created = created.concat([c]);
            return "new:" + c.id;
        }
        if (row.kind === "new") {
            created = created.map(c => c.id === row.c.id ? Object.assign({}, c, { mount: mount }) : c);
            return row.key;
        }
        const u = Object.assign({}, uses);
        u[row.p.name] = { mount: mount, format: !canKeep(row.p, mount) };
        uses = u;
        if (u[row.p.name].format && row.p.fs !== "" && mount !== "swap")
            message = row.p.name + " will be erased: " + (mount === "/" ? "the system always starts clean." : "its " + fsName(row.p.fs) + " cannot be kept as it is for " + roleName(mount) + ".");
        return row.key;
    }

    function leave(row) {
        message = "";
        const u = Object.assign({}, uses);
        delete u[row.p.name];
        uses = u;
        return row.key;
    }

    function setFormat(row, on) {
        message = "";
        if (!on && !canKeep(row.p, row.use.mount)) {
            message = row.use.mount === "/" ? "/ is always erased: Kira starts from a clean system." : row.p.name + " holds " + (row.p.fs || "nothing Kira can read") + ": it can only be erased.";
            return row.key;
        }
        const u = Object.assign({}, uses);
        u[row.p.name] = { mount: row.use.mount, format: on };
        uses = u;
        return row.key;
    }

    function remove(row) {
        message = "";
        if (row.kind === "new") {
            created = created.filter(c => c.id !== row.c.id);
        } else {
            const r = Object.assign({}, removed);
            r[row.p.name] = true;
            removed = r;
            const u = Object.assign({}, uses);
            delete u[row.p.name];
            uses = u;
        }
        return keyAt(row.disk, row.start);
    }

    function resize(row, mib) {
        const end = Math.max(row.c.start + 1, Math.min(maxEnd(row.c), row.c.start + Math.round(mib)));
        created = created.map(c => c.id === row.c.id ? Object.assign({}, c, { end: end }) : c);
    }

    function newTable(disk) {
        message = "";
        forget(disk);
        const f = Object.assign({}, fresh);
        f[disk] = true;
        fresh = f;
        return keyAt(disk, 1);
    }

    function undo(disk) {
        message = "";
        forget(disk);
        return "disk:" + disk;
    }

    function forget(disk) {
        const d = diskOf(disk);
        const f = Object.assign({}, fresh);
        delete f[disk];
        const r = Object.assign({}, removed);
        const u = Object.assign({}, uses);
        for (const p of d.parts) {
            delete r[p.name];
            delete u[p.name];
        }
        fresh = f;
        removed = r;
        uses = u;
        created = created.filter(c => c.disk !== disk);
    }

    // ---- is it enough to install? ----
    function check(rows) {
        const out = [];
        const sys = rows.find(r => r.use && r.use.mount === "/");
        const esp = rows.find(r => r.use && r.use.mount === "/boot/efi");
        if (!sys)
            out.push("no partition is the system (/) yet");
        else if (sys.mib < minRootMib)
            out.push("/ needs at least " + Installer.humanMib(minRootMib) + ", it has " + Installer.humanMib(sys.mib));
        if (!esp)
            out.push("no EFI boot partition yet: UEFI starts Kira from one");
        else if (esp.use.format && esp.mib < 64)
            out.push("an EFI partition needs at least 64 MiB");
        return out;
    }

    // ---- for the review and the backend ----
    function planText() {
        const lines = [];
        for (const d of disks) {
            if (fresh[d.name])
                lines.push("table " + d.name);
            for (const p of d.parts) {
                if (fresh[d.name])
                    continue;
                if (removed[p.name])
                    lines.push("remove " + d.name + " " + p.sector);
                else if (uses[p.name])
                    lines.push(["use", d.name, p.sector, uses[p.name].mount, uses[p.name].format ? fsFor(uses[p.name].mount) : p.fs, uses[p.name].format ? "format" : "keep"].join(" "));
            }
        }
        for (const c of created)
            lines.push(["new", c.disk, c.start, c.end, c.mount, fsFor(c.mount)].join(" "));
        return lines.join("\n");
    }

    function describe(p) {
        return [Installer.humanMib(p.mib), p.fs !== "" ? fsName(p.fs) : "", p.label !== "" ? "“" + p.label + "”" : ""].filter(s => s !== "").join(", ");
    }

    // what holding the button will do, what destroys data first: [{ text, danger }]
    readonly property var summary: {
        const out = [];
        for (const d of disks) {
            if (fresh[d.name])
                out.push({ danger: true, text: "erase /dev/" + d.name + ": a new partition table, every partition on it goes" });
            for (const p of d.parts) {
                if (fresh[d.name])
                    continue;
                if (removed[p.name])
                    out.push({ danger: true, text: "delete " + p.name + " (" + describe(p) + ")" });
                else if (uses[p.name] && uses[p.name].format)
                    out.push({ danger: true, text: "erase " + p.name + " (" + describe(p) + ") for " + roleName(uses[p.name].mount) + ", a new " + fsName(fsFor(uses[p.name].mount)) });
            }
        }
        for (const c of created)
            out.push({ danger: false, text: "new " + Installer.humanMib(c.end - c.start) + " partition on " + c.disk + " for " + roleName(c.mount) + ", " + fsName(fsFor(c.mount)) });
        for (const d of disks)
            for (const p of d.parts) {
                const u = uses[p.name];
                if (fresh[d.name] || !u || u.format)
                    continue;
                out.push({ danger: false, text: "use " + p.name + " for " + roleName(u.mount) + ", its files stay" });
            }
        return out;
    }
    readonly property bool destructive: summary.some(s => s.danger)

    Process {
        id: partsProc
        command: [Installer.backend, "parts"]
        stdout: StdioCollector {
            onStreamFinished: {
                const disks = [];
                const byName = {};
                for (const line of text.split("\n")) {
                    const p = Installer.pairs(line);
                    if (line.startsWith("DISK ") && p.NAME) {
                        const d = {
                            name: p.NAME,
                            model: (p.MODEL || "").trim(),
                            bytes: parseFloat(p.SIZE),
                            live: p.LIVE === "1",
                            table: p.PTTYPE || "",
                            mib: Math.floor(parseFloat(p.SECTORS) / 2048),
                            parts: []
                        };
                        disks.push(d);
                        byName[d.name] = d;
                    } else if (line.startsWith("PART ") && byName[p.DISK]) {
                        const sector = parseFloat(p.START);
                        const sectors = parseFloat(p.SECTORS);
                        // an MBR extended partition shows as a 1 KiB stub: it holds the others, nothing to use
                        if (sectors < 2048)
                            continue;
                        const type = (p.PARTTYPE || "").toLowerCase();
                        byName[p.DISK].parts.push({
                            name: p.NAME,
                            sector: sector,
                            start: sector / 2048,
                            end: (sector + sectors) / 2048,
                            mib: sectors / 2048,
                            fs: p.FSTYPE || "",
                            label: p.LABEL || p.PARTLABEL || "",
                            esp: type === "c12a7328-f81f-11d2-ba4b-00a0c93ec93b" || type === "0xef"
                        });
                    } else if (line.startsWith("RAM ")) {
                        root.ramMib = parseFloat(p.MIB) || 0;
                    }
                }
                for (const d of disks) {
                    d.parts.sort((a, b) => a.start - b.start);
                    // a dry run as a normal user cannot read partition tables: count them as GPT to try the editor
                    if (Installer.dry && d.table === "" && d.parts.length > 0)
                        d.table = "gpt";
                }
                root.disks = disks;
                root.probed = true;
            }
        }
    }
}

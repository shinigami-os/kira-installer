pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// All the installer's state, and the only place that talks to the machine (through backend/kira-install-backend).
// Pages read and write the properties; nothing is written to a disk before start() is called from the review.
Singleton {
    id: root

    readonly property string backend: Quickshell.shellPath("backend/kira-install-backend")
    // KI_DRY=1: every probe is real, the install itself only walks its stages.
    readonly property bool dry: Quickshell.env("KI_DRY") === "1"

    // ---- the steps: one tick each on the ruler ----
    // laying out the partitions by hand replaces the swap question: swap is one of the partitions then
    readonly property var steps: ["welcome", "keymap", "network", "disk", "mode", mode === "manual" ? "partitions" : "swap", "hostname", "username", "password", "root", "shell", "timezone", "tier", "devkits", "review", "install", "done"]
    // what each step is called on the spine
    readonly property var names: ({
        welcome: "Welcome", keymap: "Keyboard", network: "Network", disk: "Disk", mode: "How much of it", swap: "Swap", partitions: "Partitions",
        hostname: "Computer name", username: "You", password: "Password", root: "Root", shell: "Shell", timezone: "Time zone",
        tier: "System", devkits: "Dev kits", review: "Review", install: "Install", done: "Done"
    })
    // set by the live medium's service when the screen was restarted to take a new keyboard layout
    readonly property string startKeymap: Quickshell.env("KI_KEYMAP") ?? ""
    property int index: startKeymap !== "" ? steps.indexOf("network") : 0
    readonly property string current: steps[index]
    // From the install on there is no way back: the disk has been written to.
    readonly property bool locked: index >= steps.indexOf("install")
    property bool leaving: false

    // Next stops at the review: past it, only holding the button (start) moves on.
    function next() {
        if (current === "keymap" && keymap !== appliedKeymap && !dry) {
            keymapApply.command = [backend, "keymap-apply", keymap];
            keymapApply.running = true;
            return;
        }
        if (index < steps.indexOf("review"))
            index++;
    }
    function back() {
        if (!locked && index > 0)
            index--;
    }
    function goTo(id) {
        index = steps.indexOf(id);
    }

    // what a step's answer reads as, short, for the answers beside the steps ("" for a step that asks nothing)
    function answer(id) {
        switch (id) {
        case "keymap":
            return keymap;
        case "network":
            return online ? "online" : "offline";
        case "disk":
            return disk !== "" ? "/dev/" + disk : "";
        case "mode":
            return mode === "whole" ? "the whole disk" : mode === "free" ? "the free space" : mode === "manual" ? "by hand" : "";
        case "swap":
            return swapMib > 0 ? humanMib(swapMib) : "none";
        case "partitions":
            return Partitions.summary.length + (Partitions.summary.length === 1 ? " change" : " changes");
        case "hostname":
            return hostname;
        case "username":
            return username;
        case "password":
            return userPass !== "" ? "••••••••" : "";
        case "root":
            return rootSame ? "same password" : (rootPass !== "" ? "its own, ••••••••" : "its own");
        case "shell":
            return shell;
        case "timezone":
            return timezone;
        case "tier":
            return tier === "server" ? "Server" : tier === "desktop-sleex" ? "Sleex" : "The Line";
        case "devkits":
            return devkits.length > 0 ? devkits.join(", ") : "none";
        }
        return "";
    }

    // ---- the machine ----
    property bool checked: false
    property bool uefi: true
    property bool isRoot: true
    // Caps Lock, read off the keyboards' LEDs, which the compositor keeps in step: Qt does not tell an app
    property bool capsLock: false
    function checkCaps() {
        if (!capsProc.running)
            capsProc.running = true;
    }
    property string cpu: ""
    property int cores: 0
    property real memBytes: 0

    // ---- the answers ----
    property string keymap: startKeymap !== "" ? startKeymap : "us"
    // the layout the screen (cage) runs with: another one needs the screen restarted, which next() asks for
    readonly property string appliedKeymap: startKeymap !== "" ? startKeymap : "us"
    property var keymaps: ["us"]
    property bool online: false
    property string disk: ""           // short name: nvme0n1
    property string diskModel: ""
    property real diskBytes: 0
    property var disks: []
    property var layout: []            // partitions of the chosen disk
    property real freeStart: 0         // MiB, largest free region of the chosen disk
    property real freeEnd: 0
    property string mode: ""           // "whole" | "free" | "manual"
    property int swapMib: 0
    property string hostname: "kira"
    property string username: ""
    property string userPass: ""
    property bool rootSame: true
    property string rootPass: ""
    property string shell: "zsh"               // "zsh" | "fish": the user's login shell
    property string timezone: "UTC"
    property var devkits: []                   // kira-devkit-<name> to install: ["rust", "python"]
    property string tier: "desktop-the-line"   // "desktop-the-line" | "desktop-sleex" | "server"

    readonly property real minMib: 15360          // same floor as always: a minimal Kira root
    readonly property real diskMib: diskBytes / 1048576
    readonly property real freeMib: freeEnd - freeStart
    readonly property bool wholeOk: diskMib >= minMib
    readonly property bool freeOk: freeMib >= minMib

    // Curated: the live image has no tzdata to list. Anything else can be typed as Region/City.
    readonly property var timezones: ["UTC", "America/New_York", "America/Chicago", "America/Denver", "America/Los_Angeles", "America/Anchorage", "America/Sao_Paulo", "America/Mexico_City", "America/Toronto", "Europe/London", "Europe/Paris", "Europe/Berlin", "Europe/Madrid", "Europe/Rome", "Europe/Amsterdam", "Europe/Moscow", "Europe/Istanbul", "Africa/Cairo", "Africa/Johannesburg", "Africa/Lagos", "Asia/Dubai", "Asia/Kolkata", "Asia/Shanghai", "Asia/Tokyo", "Asia/Seoul", "Asia/Singapore", "Asia/Bangkok", "Asia/Jakarta", "Australia/Sydney", "Australia/Perth", "Pacific/Auckland"]

    // ---- helpers ----
    function pairs(line) {
        const o = {};
        const re = /(\w+)="([^"]*)"/g;
        let m;
        while ((m = re.exec(line)))
            o[m[1]] = m[2];
        return o;
    }
    function human(bytes) {
        const g = bytes / 1073741824;
        if (g < 1)
            return Math.round(bytes / 1048576) + " MiB";
        if (g >= 1000)
            return (g / 1024).toFixed(1) + " TiB";
        if (g >= 10)
            return Math.round(g) + " GiB";
        return g.toFixed(1) + " GiB";
    }
    function humanMib(mib) {
        return human(mib * 1048576);
    }

    // ---- probes ----
    function probeAll() {
        checkProc.running = true;
        keymapProc.running = true;
        disksProc.running = true;
        pingProc.running = true;
    }

    function selectDisk(d) {
        disk = d.name;
        diskModel = d.model;
        diskBytes = d.bytes;
        mode = "";
        freeStart = freeEnd = 0;
        layout = [];
        layoutProc.command = [backend, "layout", d.name];
        layoutProc.running = true;
        freeProc.command = [backend, "free", d.name];
        freeProc.running = true;
    }

    function applyKeymap(name) {
        keymap = name;
    }

    function checkOnline() {
        pingProc.running = true;
    }

    Process {
        id: capsProc
        command: ["sh", "-c", "cat /sys/class/leds/*::capslock/brightness 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.capsLock = text.split("\n").some(l => parseInt(l) > 0)
        }
    }

    Process {
        id: checkProc
        command: [root.backend, "check"]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const l of text.split("\n")) {
                    const k = l.slice(0, l.indexOf("="));
                    const v = l.slice(l.indexOf("=") + 1);
                    if (k === "uefi")
                        root.uefi = v === "1";
                    else if (k === "root")
                        root.isRoot = v === "1";
                    else if (k === "cpu")
                        root.cpu = v.replace(/\((R|TM)\)/g, "").replace(/ CPU| Processor|\s+@.*$/g, "").replace(/\s+/g, " ").trim();
                    else if (k === "cores")
                        root.cores = parseInt(v) || 0;
                    else if (k === "mem")
                        root.memBytes = parseFloat(v) || 0;
                }
                root.checked = true;
            }
        }
    }

    Process {
        id: keymapProc
        command: [root.backend, "keymaps"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n").filter(s => s !== "");
                if (l.length > 0)
                    root.keymaps = l;
            }
        }
    }

    // cage only reads its layout when it starts: once the choice is stored the app leaves, the service starts cage
    // again with it and the app comes back on the network page
    Process {
        id: keymapApply
        onExited: code => {
            if (code === 0)
                Qt.quit();
            else if (root.index < root.steps.indexOf("review"))
                root.index++;
        }
    }

    Process {
        id: disksProc
        command: [root.backend, "disks"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const p = root.pairs(line);
                    if (!p.NAME)
                        continue;
                    out.push({
                        name: p.NAME,
                        model: (p.MODEL || "").trim(),
                        bytes: parseFloat(p.SIZE),
                        removable: p.RM === "1",
                        live: p.LIVE === "1"
                    });
                }
                root.disks = out;
            }
        }
    }

    Process {
        id: layoutProc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const p = root.pairs(line);
                    if (p.NAME)
                        out.push({
                            name: p.NAME,
                            size: p.SIZE,
                            fs: p.FSTYPE,
                            label: p.LABEL
                        });
                }
                root.layout = out;
            }
        }
    }

    Process {
        id: freeProc
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split(/\s+/);
                if (f.length === 2) {
                    root.freeStart = parseFloat(f[0]);
                    root.freeEnd = parseFloat(f[1]);
                }
            }
        }
    }

    Process {
        id: pingProc
        command: ["ping", "-c", "1", "-W", "3", "1.1.1.1"]
        onExited: code => root.online = code === 0
    }

    // ---- wifi ----
    property var wifi: []
    property bool wifiScanning: false
    property string wifiConnecting: ""      // the SSID being joined
    property string wifiMessage: ""
    signal wifiJoined

    function scanWifi() {
        wifiScanning = true;
        wifiProc.running = true;
    }

    function connectWifi(ssid, password) {
        if (wifiConnecting !== "")
            return;
        wifiConnecting = ssid;
        wifiMessage = "";
        wifiConnect.environment = {
            KI_SSID: ssid,
            KI_WIFI_PW: password
        };
        wifiConnect.running = true;
    }

    Process {
        id: wifiProc
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "yes"]
        stdout: StdioCollector {
            onStreamFinished: {
                const seen = {};
                const out = [];
                for (const line of text.split("\n")) {
                    // nmcli -t escapes ':' inside fields as '\:'
                    const f = line.replace(/\\:/g, "\u0001").split(":").map(s => s.replace(/\u0001/g, ":"));
                    if (f.length < 4 || f[1] === "" || seen[f[1]])
                        continue;
                    seen[f[1]] = true;
                    out.push({
                        ssid: f[1],
                        signal: parseInt(f[2]) || 0,
                        secured: f[3] !== "",
                        active: f[0] === "*"
                    });
                }
                out.sort((a, b) => b.signal - a.signal);
                root.wifi = out;
            }
        }
        onExited: root.wifiScanning = false
    }

    Process {
        id: wifiConnect
        command: [root.backend, "wifi-connect"]
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "")
                root.wifiMessage = text.trim().split("\n")[0]
        }
        onExited: code => {
            root.wifiConnecting = "";
            if (code === 0) {
                root.wifiMessage = "";
                root.checkOnline();
                root.scanWifi();
                root.wifiJoined();
            } else if (root.wifiMessage === "") {
                root.wifiMessage = "not this one";
            }
        }
    }

    // ---- the install ----
    property bool installing: false
    property bool finished: false
    property string failure: ""
    property real percent: 0
    property string doing: ""
    property var logTail: []
    // what the current step is busy with (flux installs many packages under one of our steps), and for how long
    property string detail: ""
    property string entry: ""        // the package flux is on, "name (3 of 40)"
    property int stepSeconds: 0
    property bool inScript: false    // inside an install script flux prints before running it

    // one line of the backend's output
    function readLine(raw) {
        // flux redraws its bars with \r and colours them, mke2fs counts with backspaces: keep what a terminal
        // would show, as plain text
        let line = raw.replace(/\u001b\[[0-9;?]*[A-Za-z]/g, "").split(/[\r\n]/).filter(s => s.trim() !== "").pop() ?? "";
        for (let before = ""; before !== line; ) {
            before = line;
            line = line.replace(/[^\u0008]\u0008/g, "");
        }
        line = line.replace(/\t/g, "    ");

        if (line.startsWith("@progress ")) {
            const rest = line.substring(10);
            const sp = rest.indexOf(" ");
            percent = parseFloat(rest.substring(0, sp));
            doing = rest.substring(sp + 1);
            detail = entry = "";
            stepSeconds = 0;
            inScript = false;
            return;
        }
        if (line.startsWith("@error ")) {
            failure = line.substring(7);
            return;
        }
        if (line === "@done") {
            finished = true;
            return;
        }
        if (line.trim() === "" || /^[\s\[\]\u2588\u2591\d%.\/]*$/.test(line))
            return;

        // a package's own install scripts, printed whole before they run: one line says it
        const script = line.match(/^! (\S+) ships scripts that will run as root on install:$/);
        if (script) {
            inScript = true;
            line = "  running " + script[1] + "'s install scripts";
        } else if (inScript) {
            if (!/^(\u2713|\u2717|! |@|\s*\* |\s*\(\d+\/\d+\)|\s*\u2193|Installing |Downloading |\d+(\/\d+)? packages)/.test(line))
                return;
            inScript = false;
        }

        let m;
        if ((m = line.match(/^\s*\((\d+)\/(\d+)\)\s+(\S+)\s*$/)))
            detail = entry = m[3] + "  (" + m[1] + " of " + m[2] + ")";
        else if ((m = line.match(/\u2193\s+\S+\s+\((\d+)\/(\d+)\)\s*$/)))
            detail = "downloading " + m[1] + " of " + m[2];
        else if ((m = line.match(/(?:Installing|installing dependency:) (\S+) .*building from source/)))
            detail = entry = "building " + m[1] + " from source";
        else if ((m = line.match(/^\s*Compiling (\S+) v/)))
            detail = (entry ? entry + "  \u00b7  " : "") + "compiling " + m[1];
        else if ((m = line.match(/^\[(\d+)\/(\d+)\] /)))
            detail = (entry ? entry + "  \u00b7  " : "") + "compiling " + m[1] + " of " + m[2];

        const t = logTail.slice(-299);
        t.push(line);
        logTail = t;
    }

    Timer {
        running: root.installing
        repeat: true
        interval: 1000
        onTriggered: root.stepSeconds++
    }

    function start() {
        failure = "";
        finished = false;
        percent = 0;
        doing = "starting";
        detail = entry = "";
        stepSeconds = 0;
        inScript = false;
        logTail = [];
        installProc.environment = {
            KI_DISK: disk,
            KI_MODE: mode,
            KI_SWAP_MIB: mode === "manual" ? "0" : String(swapMib),
            KI_PLAN: mode === "manual" ? Partitions.planText() : "",
            KI_FREE_START: String(freeStart),
            KI_FREE_END: String(freeEnd),
            KI_HOSTNAME: hostname,
            KI_USERNAME: username,
            KI_USER_PASS: userPass,
            KI_ROOT_PASS: rootSame ? userPass : rootPass,
            KI_SHELL: shell,
            KI_TZ: timezone,
            KI_TIER: tier,
            KI_DEVKITS: devkits.join(" "),
            KI_KEYMAP: keymap,
            KI_DRY: dry ? "1" : "0"
        };
        installing = true;
        installProc.running = true;
        goTo("install");
    }

    function reboot() {
        if (dry) {
            Qt.quit();
            return;
        }
        rebootProc.running = true;
    }

    // the live medium has no shell to fall back to: the way out is to switch the machine off
    function powerOff() {
        if (dry) {
            Qt.quit();
            return;
        }
        powerOffProc.running = true;
    }

    Process {
        id: rebootProc
        command: ["reboot"]
    }

    Process {
        id: powerOffProc
        command: ["poweroff"]
    }

    Process {
        id: installProc
        command: [root.backend, "install"]
        stdout: SplitParser {
            onRead: raw => root.readLine(raw)
        }
        onExited: code => {
            root.installing = false;
            if (root.finished) {
                root.goTo("done");
            } else if (root.failure === "") {
                root.failure = "the installer stopped (exit " + code + ")";
            }
        }
    }
}

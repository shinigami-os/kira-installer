#!/usr/bin/env python3
# usage: boot-test.py <iso> <output folder>
# Boots the ISO headless in QEMU with UEFI and checks that the installer really comes up: the installer's own line appears on
# the serial console, no library error or panic does, and a screenshot of the screen is not blank. The serial log and the
# screenshot are kept in the output folder.
import json
import os
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time
import zlib
from pathlib import Path

FIRMWARE = (
    ("/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd"),
    ("/usr/share/OVMF/OVMF_CODE.fd", "/usr/share/OVMF/OVMF_VARS.fd"),
    ("/usr/share/qemu/edk2-x86_64-code.fd", "/usr/share/qemu/edk2-i386-vars.fd"),
)
READY = "Launching config"
BAD = ("Error relocating", "Error loading shared library", "Kernel panic", "segfault")
LIMIT = int(os.environ.get("BOOT_TEST_LIMIT", "1500"))


def png(path, width, height, pixels):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    rows = b"".join(b"\x00" + pixels[y * width * 3:(y + 1) * width * 3] for y in range(height))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def main(iso, out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    code, template = next(((c, v) for c, v in FIRMWARE if os.path.exists(c) and os.path.exists(v)), (None, None))
    if not code:
        sys.exit("no UEFI firmware found")
    work = Path(tempfile.mkdtemp(prefix="boot-test-"))
    shutil.copy(template, work / "vars.fd")
    serial, sock, shot = out / "serial.log", work / "qmp.sock", work / "screen.ppm"
    kvm = os.access("/dev/kvm", os.W_OK)
    print("acceleration:", "kvm" if kvm else "none, emulation will be slow")
    qemu = subprocess.Popen(
        ["qemu-system-x86_64", "-accel", "kvm" if kvm else "tcg", "-cpu", "host" if kvm else "max", "-m", "3G", "-smp", "2",
         "-drive", f"if=pflash,format=raw,readonly=on,file={code}", "-drive", f"if=pflash,format=raw,file={work / 'vars.fd'}",
         "-drive", f"file={iso},format=raw,if=virtio,readonly=on", "-display", "none", "-vga", "std",
         "-qmp", f"unix:{sock},server=on,wait=off", "-serial", f"file:{serial}"],
        stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
    problems = []
    try:
        started = time.time()
        while time.time() - started < LIMIT:
            text = serial.read_text(errors="replace") if serial.exists() else ""
            if READY in text or any(bad in text for bad in BAD) or qemu.poll() is not None:
                break
            time.sleep(3)
        print(f"waited {time.time() - started:.0f} s")
        time.sleep(20)

        link = socket.socket(socket.AF_UNIX)
        link.connect(str(sock))
        stream = link.makefile("rw")
        stream.readline()

        def qmp(name, **arguments):
            stream.write(json.dumps({"execute": name, "arguments": arguments}) + "\n")
            stream.flush()
            while True:
                reply = json.loads(stream.readline())
                if "return" in reply or "error" in reply:
                    return reply

        qmp("qmp_capabilities")
        qmp("screendump", filename=str(shot))
        time.sleep(2)
        header = shot.read_bytes().split(b"\n", 3)
        width, height = map(int, header[1].split())
        pixels = header[3]
        png(out / "screen.png", width, height, pixels)
        colors = len({pixels[i:i + 3] for i in range(0, len(pixels), 21)})
        qmp("quit")

        text = serial.read_text(errors="replace")
        if READY not in text:
            problems.append("the installer never started: its line is not in the console log")
        problems += [f"the console log contains {bad!r}" for bad in BAD if bad in text]
        if colors < 30:
            problems.append(f"the screen is blank ({colors} colors)")
        print(f"installer line seen: {READY in text}; screen: {width}x{height}, {colors} colors sampled")
    except (OSError, ValueError, IndexError) as error:
        problems.append(f"the test itself failed: {error}")
    finally:
        qemu.kill()
        shutil.rmtree(work, ignore_errors=True)
    for problem in problems:
        print("FAIL:", problem)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))

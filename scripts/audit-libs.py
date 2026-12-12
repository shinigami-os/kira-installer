#!/usr/bin/env python3
# usage: audit-libs.py build/live-rootfs.tar.xz
# Extracts the live system and reports every shared library that a program or library asks for and that exists nowhere
# in /lib, /usr/lib or /usr/local/lib. Nothing is executed. libc.so is musl's own alias for its loader.
import collections
import os
import shutil
import subprocess
import sys
import tempfile

LIBDIRS = ("lib", "usr/lib", "usr/local/lib")
TOPS = ("bin", "sbin", "usr/bin", "usr/sbin", "usr/libexec", "usr/lib", "lib", "usr/share/kira-installer")


def main(archive):
    root = tempfile.mkdtemp(prefix="live-audit-")
    try:
        subprocess.run(["tar", "-xJf", archive, "-C", root, "--no-same-owner", "--no-same-permissions", "--exclude=./dev/*"],
                       check=False, stderr=subprocess.DEVNULL)
        have = set()
        for lib in LIBDIRS:
            for _, _, files in os.walk(os.path.join(root, lib)):
                have.update(files)
        missing = collections.defaultdict(set)
        checked = 0
        for top in TOPS:
            for directory, _, files in os.walk(os.path.join(root, top)):
                for name in files:
                    path = os.path.join(directory, name)
                    if os.path.islink(path) or not os.path.isfile(path):
                        continue
                    with open(path, "rb") as handle:
                        if handle.read(4) != b"\x7fELF":
                            continue
                    checked += 1
                    out = subprocess.run(["readelf", "-d", path], capture_output=True, text=True).stdout
                    for line in out.splitlines():
                        if "(NEEDED)" in line:
                            soname = line.split("[")[1].rstrip("]")
                            if soname not in have and soname != "libc.so" and not soname.startswith(("libc.musl", "ld-musl")):
                                missing[soname].add(os.path.relpath(path, root))
        print(f"{checked} programs and libraries checked")
        for soname, users in sorted(missing.items()):
            print(f"MISSING {soname}: needed by {len(users)} files, for example {sorted(users)[0]}")
        return 1 if missing or checked == 0 else 0
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))

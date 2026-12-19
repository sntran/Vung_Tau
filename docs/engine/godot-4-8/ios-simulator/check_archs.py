"""Shows the CPUs of the iOS libraries in the export templates of Godot.

Usage: python3 check_archs.py PATH/TO/export_templates/4.8.stable/ios.zip

For each simulator and device part of libgodot.ios.debug.xcframework and of
AccessKit.xcframework, the script gives the CPUs that Info.plist names and the
CPUs of the objects in the library. A simulator build links when one CPU has
objects in each library (plan 0034, F2 in docs/engine/godot-4-8.md).
"""
import collections
import plistlib
import struct
import sys
import zipfile

CPUS = {0x01000007: "x86_64", 0x0100000C: "arm64"}


def objects(data: bytes) -> collections.Counter:
    """The count of the Mach-O objects of each CPU in an ar archive."""
    count = collections.Counter()
    if data[:8] != b"!<arch>\n":
        return count
    pos = 8
    while pos + 60 <= len(data):
        header = data[pos:pos + 60]
        name = header[:16].decode("ascii", "replace").strip()
        size = int(header[48:58].decode().strip())
        body = data[pos + 60:pos + 60 + size]
        if name.startswith("#1/"):
            body = body[int(name[3:]):]
        if len(body) >= 8 and struct.unpack("<I", body[:4])[0] == 0xFEEDFACF:
            count[CPUS.get(struct.unpack("<I", body[4:8])[0], "other")] += 1
        pos += 60 + size + (size & 1)
    return count


def main() -> None:
    with zipfile.ZipFile(sys.argv[1]) as z:
        for framework in ("libgodot.ios.debug.xcframework", "AccessKit.xcframework"):
            try:
                plist = plistlib.loads(z.read(framework + "/Info.plist"))
            except KeyError:
                print(f"{framework}: not in the templates")
                continue
            for lib in plist["AvailableLibraries"]:
                part = lib["LibraryIdentifier"]
                path = f"{framework}/{part}/{lib['LibraryPath']}"
                found = objects(z.read(path))
                print(f"{framework} {part}: Info.plist names {', '.join(lib['SupportedArchitectures'])}; "
                      f"the objects: {', '.join(f'{n} {cpu}' for cpu, n in sorted(found.items())) or 'none'}")


main()

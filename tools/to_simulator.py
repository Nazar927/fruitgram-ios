"""Turns a device build (.app) into one the iPhone simulator accepts.

Usage: python3 to_simulator.py Some.app
The code stays the same, only the platform marks change, so the simulator
runs exactly what a phone would run. Sign ad hoc afterwards.
"""
import plistlib
import struct
import sys
from pathlib import Path

IOS, IOS_SIMULATOR = 2, 7
LC_BUILD_VERSION = 0x32


def patch_macho(path):
    data = bytearray(path.read_bytes())
    if data[:4] != b"\xcf\xfa\xed\xfe":
        return False
    count = struct.unpack_from("<I", data, 16)[0]
    offset, changed = 32, False
    for _ in range(count):
        command, size = struct.unpack_from("<2I", data, offset)
        if command == LC_BUILD_VERSION:
            if struct.unpack_from("<I", data, offset + 8)[0] == IOS:
                struct.pack_into("<I", data, offset + 8, IOS_SIMULATOR)
                changed = True
        offset += size
    if changed:
        path.write_bytes(data)
    return changed


def patch_metallib(path):
    data = bytearray(path.read_bytes())
    # Byte 11 is the target OS: 0x82 iOS, 0x87 iOS simulator.
    if data[:4] == b"MTLB" and data[11] == 0x82:
        data[11] = 0x87
        path.write_bytes(data)
        return True
    return False


def main():
    app = Path(sys.argv[1])
    machos = metallibs = 0
    for path in app.rglob("*"):
        if path.is_symlink() or not path.is_file():
            continue
        if path.suffix == ".metallib":
            metallibs += patch_metallib(path)
        else:
            with path.open("rb") as stream:
                magic = stream.read(4)
            if magic == b"\xcf\xfa\xed\xfe":
                machos += patch_macho(path)
        if path.name == "Info.plist":
            info = plistlib.loads(path.read_bytes())
            if "CFBundleSupportedPlatforms" in info:
                info["CFBundleSupportedPlatforms"] = ["iPhoneSimulator"]
                info["DTPlatformName"] = "iphonesimulator"
                path.write_bytes(plistlib.dumps(info))
    print(f"simulator marks: {machos} binaries, {metallibs} shader libraries")


main()

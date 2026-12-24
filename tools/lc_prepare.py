"""Installs an app into LiveContainer the way LiveContainer itself does.

Usage: python3 lc_prepare.py Guest.app <LiveContainer data folder>
The steps repeat LCPatchExecSlice and LCAppInfo from LiveContainer 3.8.16.
LC_SPOOF=0 leaves out the SDK version, which LiveContainer sets by default.
"""
import os
import plistlib
import shutil
import struct
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

LC_LOAD_DYLIB, LC_ID_DYLIB, LC_SEGMENT_64, LC_BUILD_VERSION = 0xC, 0xD, 0x19, 0x32
TWEAK_LOADER = b"@loader_path/../../Tweaks/TweakLoader.dylib"


def dylib_command(command, name):
    size = 24 + ((len(name) + 1 + 7) & ~7)
    return struct.pack("<6I", command, size, 24, 2, 0x10000, 0x10000) + name.ljust(size - 24, b"\0")


def sdk_version(path):
    data = path.read_bytes()
    offset = 32
    for _ in range(struct.unpack_from("<I", data, 16)[0]):
        command, length = struct.unpack_from("<2I", data, offset)
        if command == LC_BUILD_VERSION:
            return struct.unpack_from("<I", data, offset + 16)[0]
        offset += length
    raise SystemExit("no SDK version in " + path.name)


def patch_executable(path):
    data = bytearray(path.read_bytes())
    assert data[:4] == b"\xcf\xfa\xed\xfe", "arm64 only"
    filetype, count, size, flags = struct.unpack_from("<4I", data, 12)
    commands = bytearray(data[32:32 + size])
    # __PAGEZERO becomes one page right below the image.
    command, _ = struct.unpack_from("<2I", commands, 0)
    if command == LC_SEGMENT_64 and struct.unpack_from("<Q", commands, 24)[0] == 0:
        struct.pack_into("<2Q", commands, 24, 0x100000000 - 0x4000, 0x4000)
    added = dylib_command(LC_ID_DYLIB, path.name.encode())
    commands = added + commands + dylib_command(LC_LOAD_DYLIB, TWEAK_LOADER)
    # New commands must fit before the code starts.
    first, offset = len(data), 32
    for _ in range(count):
        command, length = struct.unpack_from("<2I", data, offset)
        if command == LC_SEGMENT_64:
            for index in range(struct.unpack_from("<I", data, offset + 64)[0]):
                start = struct.unpack_from("<I", data, offset + 72 + 80 * index + 48)[0]
                if start:
                    first = min(first, start)
        offset += length
    assert 32 + len(commands) <= first, "no room for LiveContainer's load commands"
    data[32:32 + len(commands)] = commands
    flags = (flags | 0x100000) & ~0x200000
    struct.pack_into("<4I", data, 12, 6, count + 2, len(commands), flags)
    signed = Path(tempfile.mkdtemp()) / path.name
    signed.write_bytes(data)
    subprocess.run(["codesign", "-f", "-s", "-", str(signed)], check=True, capture_output=True)
    path.unlink()
    shutil.copy(signed, path)
    path.chmod(0o755)


def main():
    guest, home = Path(sys.argv[1]), Path(sys.argv[2])
    info = plistlib.loads((guest / "Info.plist").read_bytes())
    identifier, folder = info["CFBundleIdentifier"], str(uuid.uuid4()).upper()
    app = home / "Documents" / "Applications" / f"{identifier}.app"
    if app.exists():
        shutil.rmtree(app)
    app.parent.mkdir(parents=True, exist_ok=True)
    (home / "Documents" / "Tweaks").mkdir(exist_ok=True)
    shutil.copytree(guest, app, symlinks=True)
    patch_executable(app / info["CFBundleExecutable"])
    container = {"folderName": folder, "name": folder, "isDefault": True}
    settings = {"LCPatchRevision": 7, "LCDataUUID": folder, "LCContainers": [container]}
    if os.environ.get("LC_SPOOF") != "0":
        settings["spoofSDKVersion"] = sdk_version(app / info["CFBundleExecutable"])
    (app / "LCAppInfo.plist").write_bytes(plistlib.dumps(settings))
    data = home / "Documents" / "Data" / "Application" / folder
    data.mkdir(parents=True)
    (data / "LCContainerInfo.plist").write_bytes(plistlib.dumps(
        {"appIdentifier": identifier, "name": folder, "keychainGroupId": 0}))
    print(app.name, folder)


main()

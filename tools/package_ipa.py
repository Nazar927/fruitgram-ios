"""Makes the final IPA out of the Bazel build (runs on macOS).

Usage: python3 package_ipa.py Telegram.ipa Fruitgram.ipa

* own bundle id, so it can live next to other Telegram-based apps;
* no extensions and no paid entitlements, only what every signature allows;
* ad hoc signature: AltStore, SideStore, Sideloadly and LiveContainer replace
  it with yours.
"""
import plistlib
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

OLD_ID = "ph.telegra.Telegraph"
NEW_ID = "app.fruitgram.ios"
NAME = "Fruitgram"

ENTITLEMENTS = {
    "com.apple.security.application-groups": ["group." + NEW_ID],
    "get-task-allow": True,
}


def replace_id(value):
    if isinstance(value, str):
        return value.replace(OLD_ID, NEW_ID)
    if isinstance(value, list):
        return [replace_id(item) for item in value]
    if isinstance(value, dict):
        return {key: replace_id(item) for key, item in value.items()}
    return value


def run(*command):
    subprocess.run([str(item) for item in command], check=True)


def main():
    source, target = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
    work = Path(tempfile.mkdtemp())
    run("unzip", "-q", source, "-d", work)
    old = next((work / "Payload").glob("*.app"))
    app = old.with_name(NAME + ".app")
    old.rename(app)

    for extra in ("PlugIns", "Watch", "_CodeSignature", "embedded.mobileprovision", "SC_Info"):
        path = app / extra
        if path.is_dir():
            shutil.rmtree(path)
        elif path.exists():
            path.unlink()

    info_path = app / "Info.plist"
    info = replace_id(plistlib.loads(info_path.read_bytes()))
    (app / info["CFBundleExecutable"]).rename(app / NAME)
    info["CFBundleExecutable"] = NAME
    info["CFBundleName"] = NAME
    info["CFBundleDisplayName"] = NAME
    info.pop("NSSiriUsageDescription", None)
    info_path.write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))

    entitlements = work / "entitlements.plist"
    entitlements.write_bytes(plistlib.dumps(ENTITLEMENTS))
    for framework in sorted((app / "Frameworks").iterdir()):
        plist = framework / "Info.plist"
        if plist.exists():
            plist.write_bytes(plistlib.dumps(replace_id(plistlib.loads(plist.read_bytes())),
                                             fmt=plistlib.FMT_BINARY))
        run("codesign", "--force", "--sign", "-", "--timestamp=none", framework)
    run("codesign", "--force", "--sign", "-", "--timestamp=none",
        "--entitlements", entitlements, "--generate-entitlement-der", app)
    run("codesign", "--verify", "--deep", "--strict", app)

    target.unlink(missing_ok=True)
    subprocess.run(["zip", "-qry", str(target), "Payload"], cwd=work, check=True)
    shutil.rmtree(work)
    print(f"{target.name}: {info['CFBundleIdentifier']} {info['CFBundleShortVersionString']}, "
          f"{target.stat().st_size // 1048576} MB")


main()

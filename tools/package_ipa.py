"""Makes the final IPA out of the Bazel build (runs on macOS).

Usage: python3 package_ipa.py Telegram.ipa Fruitgram.ipa

* own bundle id, so it can live next to other Telegram-based apps;
* no extensions and no paid entitlements, only what every signature allows;
* Fruitgram icon, logo and name on the first screen;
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


def brand(app, info):
    """Replaces the icon and the first screen. The files are already in the
    app, so nothing has to be built again."""
    assets = Path(__file__).resolve().parent.parent / "assets"
    for old in list(app.glob("Telegram60x60*.png")) + list(app.glob("Telegram76x76*.png")):
        old.unlink()
    for image in assets.glob("*.png"):
        shutil.copy(image, app / image.name)
    fruits = sorted(image.name.split("60x60")[0] for image in assets.glob("Fruit*60x60@3x.png"))
    fruits.remove("FruitgramIcon")
    for key, sizes in (("CFBundleIcons", ["60x60"]),
                       ("CFBundleIcons~ipad", ["60x60", "76x76", "83.5x83.5"])):
        for icon in info[key].get("CFBundleAlternateIcons", {}).values():
            for name in icon["CFBundleIconFiles"]:
                for old in app.glob(name + "*.png"):
                    old.unlink()
        # Without CFBundleIconName iOS takes these files, not the asset catalog.
        info[key]["CFBundlePrimaryIcon"] = {"CFBundleIconFiles": ["FruitgramIcon" + size for size in sizes]}
        info[key]["CFBundleAlternateIcons"] = {
            name: {"CFBundleIconFiles": [name + size for size in sizes]} for name in fruits}

    path = app / "en.lproj" / "Localizable.strings"
    strings = plistlib.loads(path.read_bytes())
    changed = 0
    for key, value in strings.items():
        if key.startswith("Tour.") and "Telegram" in value:
            strings[key] = value.replace("Telegram", NAME)
            changed += 1
    assert changed, "first screen texts not found"
    path.write_bytes(plistlib.dumps(strings, fmt=plistlib.FMT_BINARY))

    # Some languages carry their own app name.
    for path in app.glob("*.lproj/InfoPlist.strings"):
        strings = plistlib.loads(path.read_bytes())
        if strings.pop("CFBundleDisplayName", None) or strings.pop("CFBundleName", None):
            path.write_bytes(plistlib.dumps(strings, fmt=plistlib.FMT_BINARY))
    print("icon and first screen:", NAME)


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
    # "Live build" counts its runs from 1, but builds with 100018 are already out.
    if int(info["CFBundleVersion"]) < 100000:
        info["CFBundleVersion"] = str(100100 + int(info["CFBundleVersion"]))
    info.pop("NSSiriUsageDescription", None)
    # "Files" shows this name for files with a theme.
    for kind in info.get("UTImportedTypeDeclarations", []):
        kind["UTTypeDescription"] = kind["UTTypeDescription"].replace("Telegram", NAME)
    brand(app, info)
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
    print(f"{target.name}: {info['CFBundleIdentifier']} {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}), "
          f"{target.stat().st_size // 1048576} MB")


if __name__ == "__main__":
    main()

"""Applies Fruitgram changes to a Telegram-iOS checkout.

Usage: python3 apply_fruitgram.py /path/to/telegram-ios
Needs env FG_API_ID and FG_API_HASH (GitHub secrets). Never prints them.
"""
import json
import os
import re
import sys
from pathlib import Path

APP_NAME = "Fruitgram"

root = Path(sys.argv[1])


def write_configuration():
    source = root / "build-system" / "appstore-configuration.json"
    config = json.loads(source.read_text(encoding="utf-8"))
    config["api_id"] = os.environ["FG_API_ID"].strip()
    config["api_hash"] = os.environ["FG_API_HASH"].strip()
    # Keep bundle_id / team_id: they must match the fake codesigning
    # profiles. Sideloadly re-signs the app with your own Apple ID later.
    target = root / "build-system" / "fruitgram-configuration.json"
    target.write_text(json.dumps(config, indent=2), encoding="utf-8")
    print("configuration written:", target.name,
          "(bundle_id kept:", config.get("bundle_id"), ")")


def rename_app():
    changed = 0
    pattern = re.compile(
        r"(<key>CFBundleDisplayName</key>\s*<string>)Telegram(</string>)")
    for path in [root / "Telegram" / "BUILD"]:
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8")
        new, count = pattern.subn(r"\g<1>" + APP_NAME + r"\g<2>", text)
        if count:
            path.write_text(new, encoding="utf-8")
            print(f"{path.relative_to(root)}: {count} display name(s)")
            changed += count

    strings = re.compile(r'("CFBundleDisplayName"\s*=\s*")Telegram(";)')
    for path in (root / "Telegram").rglob("InfoPlist.strings"):
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            text = path.read_text(encoding="utf-16")
        new, count = strings.subn(r"\g<1>" + APP_NAME + r"\g<2>", text)
        if count:
            path.write_text(new, encoding="utf-8")
            changed += count
    print("display name replacements:", changed)
    if not changed:
        # Show where the name lives so the next version can patch it.
        for path in [root / "Telegram" / "BUILD"]:
            if path.exists():
                for number, line in enumerate(
                        path.read_text(encoding="utf-8").splitlines(), 1):
                    if "CFBundleDisplayName" in line or "CFBundleName" in line:
                        print(f"  {path.name}:{number}: {line.strip()}")


def skip_profile_expiration_check():
    """The fake codesigning profiles are expired; Sideloadly re-signs the
    app anyway, so turn the rules_apple expiration error into a message."""
    patched = 0
    for path in root.rglob("plisttool.py"):
        text = path.read_text(encoding="utf-8")
        if "PROFILE_HAS_EXPIRED" not in text:
            continue
        new, count = re.subn(
            r"raise\s+PlistToolError\(\s*(ENTITLEMENTS_PROFILE_HAS_EXPIRED)",
            r"print(\1",
            text)
        if not count:
            for number, line in enumerate(text.splitlines(), 1):
                if "EXPIRED" in line or "in the past" in line:
                    print(f"  {path.relative_to(root)}:{number}: {line.strip()}")
            continue
        path.write_text(new, encoding="utf-8")
        print(f"{path.relative_to(root)}: expiration check off ({count})")
        patched += count
    if not patched:
        sys.exit("plisttool.py expiration check not found")


def use_x86_64_tools():
    """Some prebuilt tools are downloaded for arm64 Macs only. On Intel
    runners switch them to their x86_64 builds (with a fresh checksum)."""
    import hashlib
    import platform
    import urllib.request
    if platform.machine() != "x86_64":
        return
    module = root / "MODULE.bazel"
    text = module.read_text(encoding="utf-8")
    pattern = re.compile(
        r'(name = "wasi_sdk_macos",\s*urls = \[")([^"]+)("\],\s*sha256 = ")'
        r'([0-9a-f]+)("\,\s*strip_prefix = ")([^"]+)(")')
    match = pattern.search(text)
    if not match:
        print("wasi_sdk_macos not found, skipping")
        return
    url = match.group(2).replace("-arm64-macos", "-x86_64-macos")
    prefix = match.group(6).replace("-arm64-macos", "-x86_64-macos")
    data = urllib.request.urlopen(url).read()
    sha = hashlib.sha256(data).hexdigest()
    text = (text[:match.start()]
            + match.group(1) + url + match.group(3) + sha + match.group(5)
            + prefix + match.group(7)
            + text[match.end():])
    module.write_text(text, encoding="utf-8")
    print("wasi_sdk_macos ->", url)


def remove_ios27_api_uses():
    """Telegram-iOS 13.0.1 already calls one iOS 27.1 API that the
    Xcode 26.6 SDK does not have (fold area on multi-display devices)."""
    path = root / "submodules" / "Display" / "Source" / "WindowContent.swift"
    text = path.read_text(encoding="utf-8")
    old = ("return self.eventView.reservedRegions(kind: .division)"
           ".first(where: \\.isActive)?.frame")
    if old in text:
        path.write_text(text.replace(old, "return nil"), encoding="utf-8")
        print("WindowContent.swift: iOS 27.1 reservedRegions removed")


def limit_build_load():
    """Free runners have 4 cores / 14 GB: with full parallelism the Swift
    compiler starves the runner and it loses connection. Build gentler."""
    bazelrc = root / ".bazelrc"
    extra = (
        "\n# Fruitgram: free GitHub runner limits\n"
        "build --jobs=3\n"
        "build --local_resources=memory=HOST_RAM*.6\n"
        "build --local_resources=cpu=HOST_CPUS-1\n"
        "build --worker_max_instances=SwiftCompile=2\n"
    )
    bazelrc.write_text(
        bazelrc.read_text(encoding="utf-8") + extra, encoding="utf-8")
    print(".bazelrc: build load limited")


def app_group_fallback():
    """Sideload tools (LiveContainer, free Apple IDs) often give no App
    Group container; Telegram then stops with "Error 2". Fall back to the
    app's own Documents folder."""
    path = root / "submodules" / "TelegramUI" / "Sources" / "AppDelegate.swift"
    text = path.read_text(encoding="utf-8")
    old = ("let maybeAppGroupUrl = FileManager.default.containerURL("
           "forSecurityApplicationGroupIdentifier: appGroupName)")
    if old not in text:
        sys.exit("AppDelegate app group line not found")
    new = (old + " ?? FileManager.default.urls(for: .documentDirectory, "
           "in: .userDomainMask).first")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")
    print("AppDelegate.swift: app group fallback added")


write_configuration()
limit_build_load()
rename_app()
skip_profile_expiration_check()
use_x86_64_tools()
remove_ios27_api_uses()
app_group_fallback()

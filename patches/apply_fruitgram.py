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


write_configuration()
rename_app()

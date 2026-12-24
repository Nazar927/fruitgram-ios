#!/bin/bash
# Finds mistakes in the Fruitgram changes in a minute instead of after an hour
# of building. Usage: check_patches.sh /path/to/telegram-ios
set -e
SRC="$1"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
TARGET=arm64-apple-ios15.0
cd "$SRC"
xcrun clang -x objective-c -fobjc-arc -fmodules -fsyntax-only -Wall -Wextra -Wno-unused-parameter -Werror \
  -isysroot "$SDK" -target $TARGET Telegram/Telegram-iOS/main.m
xcrun clang -x objective-c -fobjc-arc -fmodules -fsyntax-only -Werror -isysroot "$SDK" -target $TARGET \
  -I submodules/BuildConfig/PublicHeaders -DAPP_CONFIG_API_ID=1 '-DAPP_CONFIG_API_HASH="x"' \
  '-DAPP_CONFIG_APP_CENTER_ID="0"' -DAPP_CONFIG_IS_INTERNAL_BUILD=false -DAPP_CONFIG_IS_APPSTORE_BUILD=true \
  -DAPP_CONFIG_APPSTORE_ID=1 '-DAPP_SPECIFIC_URL_SCHEME="tg"' -DAPP_CONFIG_IS_ICLOUD_ENABLED=false \
  -DAPP_CONFIG_IS_SIRI_ENABLED=false submodules/BuildConfig/Sources/BuildConfig.m
for f in submodules/TelegramUI/Sources/AppDelegate.swift submodules/TelegramUI/Sources/SharedWakeupManager.swift \
         submodules/TelegramCore/Sources/Authorization.swift submodules/PasscodeCore/Sources/Passcode.swift \
         submodules/Display/Source/WindowContent.swift; do
  xcrun swiftc -parse "$f"
done
# Full type check of the added Swift code on its own.
python3 - <<'PY'
import re
app = open("submodules/TelegramUI/Sources/AppDelegate.swift", encoding="utf-8").read()
helpers = app[app.index("/// Folder for accounts and messages."):app.index("private func isTonTransferUrl")]
keychain = open("submodules/PasscodeCore/Sources/Passcode.swift", encoding="utf-8").read()
start = keychain.index("/// Remembers which keychain groups")
helpers += keychain[start:keychain.index("#endif", start)]
helpers += "func check() -> (URL?, Bool) { return (fruitgramDataUrl(appGroupName: \"group.x\"), FruitgramKeychainGroups.shared.isAvailable(\"x\")) }\n"
open("/tmp/fruitgram_helpers.swift", "w").write("import UIKit\nimport Security\n" + helpers)
PY
xcrun swiftc -typecheck -warnings-as-errors -sdk "$SDK" -target $TARGET /tmp/fruitgram_helpers.swift
echo "changes compile"

#!/bin/bash
# Builds /tmp/fg-inject.dylib for the simulator.
set -e
cd "$(dirname "$0")"
xcrun -sdk iphonesimulator clang -dynamiclib -fobjc-arc -fmodules -w -target arm64-apple-ios15.0-simulator \
  -framework UIKit -framework Foundation inject.m -o /tmp/fg-inject.dylib
codesign -f -s - /tmp/fg-inject.dylib 2>/dev/null
echo "crash recorder built"

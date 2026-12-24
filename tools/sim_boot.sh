#!/bin/bash
# Creates and boots a fresh simulator.
# IOS=27.2 picks the system (the newest installed one otherwise); a missing one
# is downloaded. BOOT_AFTER=<file> waits for that file before booting: a booted
# simulator slows everything else down. Leaves boot.done or boot.failed behind.
trap '[ -f boot.done ] || touch boot.failed' EXIT
set -e

pick() {
  xcrun simctl list -j runtimes | python3 -c '
import json, sys
want, best = sys.argv[1], None
for runtime in json.load(sys.stdin)["runtimes"]:
    version = runtime["version"]
    if not runtime["name"].startswith("iOS ") or not runtime["isAvailable"]:
        continue
    if want and version != want and not version.startswith(want + "."):
        continue
    phones = {d["name"]: d["identifier"] for d in runtime.get("supportedDeviceTypes", [])}
    phone = phones.get("iPhone 17") or phones.get("iPhone 16")
    order = [int(part) for part in version.split(".")]
    if phone and (best is None or order > best[0]):
        best = (order, runtime["identifier"], phone, runtime["buildversion"])
print(*(best[1:] if best else ()))' "$IOS"
}

FOUND=$(pick)
if [ -z "$FOUND" ]; then
  echo "iOS $IOS is not installed, downloading"; df -h / | tail -1
  xcodebuild -downloadPlatform iOS -architectureVariant arm64 > runtime.log 2>&1 || { tail -5 runtime.log; exit 1; }
  tail -c 300 runtime.log | tr '\r' '\n' | tail -2
  xcrun simctl runtime scan-and-mount >/dev/null 2>&1 || true
  for i in $(seq 1 60); do FOUND=$(pick); [ -n "$FOUND" ] && break; sleep 5; done
  xcrun simctl list runtimes
fi
read -r RUNTIME TYPE BUILD <<< "$FOUND"
[ -n "$TYPE" ] || { echo "no iOS $IOS with an iPhone in this Xcode"; exit 1; }
echo "runtime $RUNTIME ($BUILD), device $TYPE"
if [ -n "$BOOT_AFTER" ]; then until [ -f "$BOOT_AFTER" ]; do sleep 2; done; fi
UDID=$(xcrun simctl create fg "$TYPE" "$RUNTIME")
date "+boot started %H:%M:%S"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b | tail -2
date "+boot finished %H:%M:%S"
touch boot.done

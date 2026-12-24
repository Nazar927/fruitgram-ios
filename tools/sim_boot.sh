#!/bin/bash
# Creates and boots a fresh simulator with the newest iOS runtime.
set -e
RUNTIME=$(xcrun simctl list runtimes | grep -E "^iOS" | tail -1 | awk '{print $NF}')
TYPE=$(xcrun simctl list devicetypes | grep -E "iPhone 1[67] \(" | tail -1 | sed -E 's/.*\((com[^)]*)\)/\1/')
echo "runtime $RUNTIME, device $TYPE"
UDID=$(xcrun simctl create fg "$TYPE" "$RUNTIME")
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b | tail -2

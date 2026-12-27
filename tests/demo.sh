#!/bin/bash
# Test build (FRUITGRAM_DEMO=1) in the simulator: the app opens a made-up local
# account, checks the core and walks through its screens; here every screen gets
# a picture. Results: out/demo-*.png, out/demo-checks.txt.
APP=$(ls -d Payload/*.app | head -1)
ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")
mkdir -p out
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }
xcrun simctl install booted "$APP"
export SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=/tmp/fg-inject.dylib
export SIMCTL_CHILD_FG_REPORT="$PWD/out/demo-crash.txt"
LINE=$(limit 300 xcrun simctl launch booted "$ID" --fruitgram-demo $RUSSIAN 2>&1); echo "$LINE"
PID=$(echo "$LINE" | tail -1 | sed -nE 's/^.*: ([0-9]+)$/\1/p')
DOCS="$(xcrun simctl get_app_container booted "$ID" data)/Documents"
LAST=""; QUIET=0; COUNT=0
while [ $QUIET -lt $((150 * ${SLOW:-1})) ]; do
  NOW=$(cat "$DOCS/demo-now.txt" 2>/dev/null)
  if [ "$NOW" = "end" ]; then echo "all screens shown"; ENDED=1; break; fi
  if ! kill -0 "$PID" 2>/dev/null; then echo "the app is gone on the screen after $LAST"; break; fi
  if [ -n "$NOW" ] && [ "$NOW" != "$LAST" ] && [ "$NOW" != "start" ]; then
    limit 90 xcrun simctl io booted screenshot "out/demo-$NOW.png" >/dev/null 2>&1 && COUNT=$((COUNT + 1))
    LAST="$NOW"; QUIET=0
    echo "$NOW" >> "$DOCS/demo-taken.txt"
  else
    QUIET=$((QUIET + 1)); sleep 0.2
  fi
done
cp "$DOCS/demo-checks.txt" out/ 2>/dev/null; cat out/demo-checks.txt
echo "pictures: $COUNT, last: $LAST"
[ -f out/demo-crash.txt ] && { echo "--- crash report"; cat out/demo-crash.txt; }
[ -z "$ENDED" ] && [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null && limit 200 sudo sample "$PID" 3 -mayDie -file "$PWD/out/demo-sample.txt" >/dev/null 2>&1
sudo chown "$(id -u)" out/* 2>/dev/null
xcrun simctl terminate booted "$ID" >/dev/null 2>&1
if [ -n "$ENDED" ] && [ ! -f out/demo-crash.txt ] && ! grep -q FAIL out/demo-checks.txt; then echo "DEMO RESULT: OK"; else echo "DEMO RESULT: LOOK AT IT"; fi
exit 0

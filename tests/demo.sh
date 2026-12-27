#!/bin/bash
# Test build (FRUITGRAM_DEMO=1) in the simulator: the app opens a made-up local
# account, checks the core and walks through its screens; here every screen gets
# a picture. Then it starts once more with the switches it was left with, now
# in the dark.
# Results: out/demo-*.png, out/demo-checks.txt.
APP=$(ls -d Payload/*.app | head -1)
ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")
mkdir -p out
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }
xcrun simctl install booted "$APP"
export SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=/tmp/fg-inject.dylib

walk() { # walk <launch argument>: 0 when the app came to the end
  export SIMCTL_CHILD_FG_REPORT="$PWD/out/demo-crash$1.txt"
  DOCS="$(xcrun simctl get_app_container booted "$ID" data)/Documents"
  rm -f "$DOCS/demo-now.txt"
  LINE=$(limit 300 xcrun simctl launch booted "$ID" "$1" $RUSSIAN 2>&1); echo "$LINE"
  PID=$(echo "$LINE" | tail -1 | sed -nE 's/^.*: ([0-9]+)$/\1/p')
  local LAST="" QUIET=0 COUNT=0 ENDED="" NOW
  sleep 3
  while [ $QUIET -lt $((200 * ${SLOW:-1})) ]; do
    NOW=$(cat "$DOCS/demo-now.txt" 2>/dev/null)
    if [ "$NOW" = "end" ]; then ENDED=1; break; fi
    if ! kill -0 "$PID" 2>/dev/null; then echo "the app is gone, last screen: $LAST"; break; fi
    if [ -n "$NOW" ] && [ "$NOW" != "$LAST" ] && [ "$NOW" != "start" ]; then
      limit 90 xcrun simctl io booted screenshot "out/demo-$NOW.png" >/dev/null 2>&1 && COUNT=$((COUNT + 1))
      LAST="$NOW"; QUIET=0
      echo "$NOW" >> "$DOCS/demo-taken.txt"
    else
      QUIET=$((QUIET + 1)); sleep 0.2
    fi
  done
  echo "pictures: $COUNT, last: $LAST, came to the end: ${ENDED:-no}"
  if [ -z "$ENDED" ] && kill -0 "$PID" 2>/dev/null; then
    limit 90 xcrun simctl io booted screenshot "out/demo-stuck$1.png" >/dev/null 2>&1
    limit 200 sudo sample "$PID" 3 -mayDie -file "$PWD/out/demo-sample$1.txt" >/dev/null 2>&1
  fi
  limit 60 xcrun simctl terminate booted "$ID" >/dev/null 2>&1
  [ -n "$ENDED" ]
}

BAD=""
walk --fruitgram-demo || BAD=1
xcrun simctl ui booted appearance dark
walk --fruitgram-demo-again || BAD=1
cp "$DOCS/demo-checks.txt" out/ 2>/dev/null; cat out/demo-checks.txt
for f in out/demo-crash*.txt; do [ -f "$f" ] && { BAD=1; echo "--- $f"; cat "$f"; }; done
grep -q "CHECK FAIL" out/demo-checks.txt && BAD=1
[ "$(grep -c "CHECK OK" out/demo-checks.txt)" -gt 10 ] || BAD=1
sudo chown "$(id -u)" out/* 2>/dev/null
if [ -z "$BAD" ]; then echo "DEMO RESULT: OK"; else echo "DEMO RESULT: LOOK AT IT"; fi
exit 0

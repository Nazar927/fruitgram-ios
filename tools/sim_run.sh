#!/bin/bash
# Runs an installed app in the booted simulator and reports whether it lives.
# Usage: sim_run.sh <bundle id> <label> <seconds> [launch arguments]
# INJECT=1 adds the crash recorder from tests/inject, PRESS=1 also presses the
# start button. PREFS=<file> prints the error LiveContainer remembered.
BUNDLE="$1"; LABEL="$2"; SECONDS_TO_LIVE="$3"; shift 3
OUT="${OUT:-out}"; mkdir -p "$OUT"
if [ -n "$INJECT" ]; then
  export SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=/tmp/fg-inject.dylib
  export SIMCTL_CHILD_FG_REPORT="$PWD/$OUT/$LABEL-crash.txt"
  export SIMCTL_CHILD_FG_KEY="$TEST_KEY"
  [ -n "$PRESS" ] && export SIMCTL_CHILD_FG_PRESS_START=1
fi
LINE=$(xcrun simctl launch booted "$BUNDLE" "$@" 2>&1)
echo "[$LABEL] $LINE"
PID=$(echo "$LINE" | awk '{print $NF}')
for i in $(seq 1 "$SECONDS_TO_LIVE"); do
  kill -0 "$PID" 2>/dev/null || { echo "[$LABEL] RESULT: DIED after ~${i}s"; DIED=1; break; }
  [ "$i" = 5 ] && xcrun simctl io booted screenshot "$OUT/$LABEL-early.png" >/dev/null 2>&1
  sleep 1
done
xcrun simctl io booted screenshot "$OUT/$LABEL-final.png" >/dev/null 2>&1
[ -z "$DIED" ] && echo "[$LABEL] RESULT: ALIVE after ${SECONDS_TO_LIVE}s"
cat "$OUT/$LABEL-crash.txt.key" 2>/dev/null
if [ -f "$OUT/$LABEL-crash.txt" ]; then echo "--- crash report"; cat "$OUT/$LABEL-crash.txt"; fi
[ -n "$PREFS" ] && plutil -extract error raw "$PREFS" 2>/dev/null | grep -v "No value" | head -30
[ -n "$PID" ] && xcrun simctl terminate booted "$BUNDLE" >/dev/null 2>&1
exit 0

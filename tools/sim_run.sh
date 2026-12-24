#!/bin/bash
# Runs an installed app in the booted simulator and reports whether it lives.
# Usage: sim_run.sh <bundle id> <label> <seconds> [launch arguments]
# INJECT=1 adds the crash recorder from tests/inject, PRESS=1 also presses the
# start button. PREFS=<file> prints the error LiveContainer remembered.
# SLOW=3 waits three times longer. Results are collected in out/results.txt.
BUNDLE="$1"; LABEL="$2"; SECONDS_TO_LIVE=$(($3 * ${SLOW:-1})); shift 3
OUT="${OUT:-out}"; mkdir -p "$OUT"
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }
picture() { limit 90 xcrun simctl io booted screenshot "$OUT/$LABEL-$1.png" >/dev/null 2>&1; }
result() { echo "[$LABEL] RESULT: $*"; echo "$LABEL $*" >> "$OUT/results.txt"; }
if [ -n "$INJECT" ]; then
  export SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=/tmp/fg-inject.dylib
  export SIMCTL_CHILD_FG_REPORT="$PWD/$OUT/$LABEL-crash.txt"
  export SIMCTL_CHILD_FG_KEY="$TEST_KEY"
  [ -n "$PRESS" ] && export SIMCTL_CHILD_FG_PRESS_START=1
fi
LINE=$(limit 400 xcrun simctl launch booted "$BUNDLE" "$@" 2>&1)
echo "[$LABEL] $LINE"
PID=$(echo "$LINE" | tail -1 | sed -nE 's/^.*: ([0-9]+)$/\1/p')
if [ -z "$PID" ]; then
  result "NOT STARTED"
else
  for i in $(seq 1 "$SECONDS_TO_LIVE"); do
    kill -0 "$PID" 2>/dev/null || { result "DIED after ~${i}s"; DIED=1; break; }
    [ "$i" = $((5 * ${SLOW:-1})) ] && picture early
    sleep 1
  done
  picture final
  [ -z "$DIED" ] && result "ALIVE after ${SECONDS_TO_LIVE}s"
fi
cat "$OUT/$LABEL-crash.txt.key" 2>/dev/null
if [ -f "$OUT/$LABEL-crash.txt" ]; then echo "--- crash report"; cat "$OUT/$LABEL-crash.txt"; fi
[ -n "$PREFS" ] && plutil -extract error raw "$PREFS" 2>/dev/null | grep -v "No value" | head -30
[ -n "$PID" ] && limit 90 xcrun simctl terminate booted "$BUNDLE" >/dev/null 2>&1
exit 0

#!/bin/bash
# Runs an installed app in the booted simulator and reports whether it lives.
# Usage: sim_run.sh <bundle id> <label> <seconds> [launch arguments]
# INJECT=1 adds the crash recorder from tests/inject, PRESS=1 also presses the
# start button. PREFS=<file> prints the error LiveContainer remembered.
# SLOW=3 waits three times longer. Results are collected in out/results.txt.
# SAMPLE=1 also writes down what every thread is doing at the end.
BUNDLE="$1"; LABEL="$2"; SECONDS_TO_LIVE=$(($3 * ${SLOW:-1})); shift 3
OUT="${OUT:-out}"; mkdir -p "$OUT"
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }
picture() { # a busy Mac sometimes gives no picture at the first attempt
  for attempt in 1 2 3; do
    limit 90 xcrun simctl io booted screenshot "$OUT/$LABEL-$1.png" >/dev/null 2>&1
    [ -s "$OUT/$LABEL-$1.png" ] && return
    sleep 2
  done
}
result() { echo "[$LABEL] RESULT: $*"; echo "$LABEL $*" >> "$OUT/results.txt"; }
if [ -n "$INJECT" ]; then
  export SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=/tmp/fg-inject.dylib
  export SIMCTL_CHILD_FG_REPORT="$PWD/$OUT/$LABEL-crash.txt"
  export SIMCTL_CHILD_FG_KEY="$TEST_KEY"
  [ -n "$PRESS" ] && export SIMCTL_CHILD_FG_PRESS_START=1
  [ -n "$PREWARM" ] && export SIMCTL_CHILD_FG_PREWARM="$PREWARM"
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
  if [ -z "$DIED" ]; then
    if [ ! -s "$OUT/$LABEL-final.png" ]; then
      result "ALIVE after ${SECONDS_TO_LIVE}s, but there is NO PICTURE"
    elif python3 "$(dirname "$0")/blank_screen.py" "$OUT/$LABEL-final.png"; then
      result "ALIVE after ${SECONDS_TO_LIVE}s, but the screen is EMPTY"; SAMPLE=1
    else
      result "ALIVE after ${SECONDS_TO_LIVE}s"
    fi
    if [ -n "$SAMPLE" ]; then
      limit 240 sudo sample "$PID" 3 -mayDie -file "$PWD/$OUT/$LABEL-sample.txt" >/dev/null 2>&1
      sudo chown "$(id -u)" "$OUT/$LABEL-sample.txt" 2>/dev/null
    fi
  fi
fi
cat "$OUT/$LABEL-crash.txt.key" "$OUT/$LABEL-crash.txt.load" 2>/dev/null
if [ -f "$OUT/$LABEL-crash.txt" ]; then echo "--- crash report"; cat "$OUT/$LABEL-crash.txt"; fi
[ -n "$PREFS" ] && plutil -extract error raw "$PREFS" 2>/dev/null | grep -v "No value" | head -30
[ -n "$PID" ] && limit 90 xcrun simctl terminate booted "$BUNDLE" >/dev/null 2>&1
exit 0

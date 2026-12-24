#!/bin/bash
# Runs an installed app in the booted simulator and reports whether it lives.
# Usage: sim_run.sh <bundle id> <label> <seconds> [process name]
BUNDLE="$1"; LABEL="$2"; SECONDS_TO_LIVE="$3"; PROCESS="${4:-}"
OUT="${OUT:-out}"; mkdir -p "$OUT"
REPORTS="$HOME/Library/Logs/DiagnosticReports"; mkdir -p "$REPORTS"
touch "$OUT/.start-$LABEL"; sleep 1
LINE=$(xcrun simctl launch --stdout="$PWD/$OUT/$LABEL-stdout.txt" --stderr="$PWD/$OUT/$LABEL-stderr.txt" booted "$BUNDLE" 2>&1)
echo "[$LABEL] $LINE"
PID=$(echo "$LINE" | awk '{print $NF}')
for i in $(seq 1 "$SECONDS_TO_LIVE"); do
  kill -0 "$PID" 2>/dev/null || { echo "[$LABEL] RESULT: DIED after ~${i}s"; DIED=1; break; }
  [ "$i" = 4 ] && xcrun simctl io booted screenshot "$OUT/$LABEL-early.png" >/dev/null 2>&1
  sleep 1
done
xcrun simctl io booted screenshot "$OUT/$LABEL-final.png" >/dev/null 2>&1
if [ -z "$DIED" ]; then echo "[$LABEL] RESULT: ALIVE after ${SECONDS_TO_LIVE}s"; else sleep 8; fi
find "$REPORTS" -name "*.ips" -newer "$OUT/.start-$LABEL" -print0 | while IFS= read -r -d '' f; do
  cp "$f" "$OUT/$LABEL-$(basename "$f")"
  python3 "$(dirname "$0")/crash_summary.py" "$f"
done
tail -c 1500 "$OUT/$LABEL-stderr.txt" 2>/dev/null | tail -n 12
[ -n "$PID" ] && xcrun simctl terminate booted "$BUNDLE" >/dev/null 2>&1
exit 0

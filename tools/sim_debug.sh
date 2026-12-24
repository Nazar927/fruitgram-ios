#!/bin/bash
# Starts the app under the debugger and prints where it stops.
# Usage: sim_debug.sh <bundle id> <process name> <label>
BUNDLE="$1"; EXE="$2"; LABEL="$3"; OUT="${OUT:-out}"; mkdir -p "$OUT"
LINE=$(xcrun simctl launch --wait-for-debugger booted "$BUNDLE"); PID=$(echo "$LINE" | awk '{print $NF}')
echo "[$LABEL] $LINE"
cat > /tmp/fg.lldb <<LLDB
settings set auto-confirm true
process attach --pid $PID
breakpoint set -n objc_exception_throw
breakpoint set -n abort
breakpoint set -n exit
breakpoint set -n _exit
continue
thread info
bt 40
register read x0 x1 x2 x8 pc lr
po \$x0
thread backtrace all -c 12
quit
LLDB
( xcrun lldb -b -s /tmp/fg.lldb > "$OUT/$LABEL-lldb.txt" 2>&1 & echo $! > /tmp/fg.pid; wait ) &
for i in $(seq 1 75); do sleep 1; kill -0 "$(cat /tmp/fg.pid 2>/dev/null)" 2>/dev/null || [ "$i" -lt 3 ] || break; done
kill "$(cat /tmp/fg.pid)" 2>/dev/null
sed -n '/continue/,$p' "$OUT/$LABEL-lldb.txt" | cut -c1-260 | head -75
xcrun simctl terminate booted "$BUNDLE" >/dev/null 2>&1
exit 0

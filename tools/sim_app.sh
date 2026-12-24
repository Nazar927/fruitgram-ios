#!/bin/bash
# Makes the app in ./Payload ready for the simulator (shaders, marks, signature
# without any permissions). Prints nothing useful; the app stays in place.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
APP=$(ls -d Payload/*.app | head -1)
rm -rf "$APP/PlugIns"
bash "$HERE/metal_toolchain.sh"
bash "$HERE/sim_shaders.sh" "$APP"
python3 "$HERE/to_simulator.py" "$APP"
for f in "$APP"/Frameworks/*; do codesign -f -s - "$f" 2>/dev/null; done
codesign -f -s - "$APP" 2>/dev/null

#!/bin/bash
# P8: launches build/Penumbra.app 15 times per menu bar variant (1 s gap) with PENUMBRA_TRACE, the shade held off
# through the argument domain (nothing written to settings). Logs the app's own status item trace and, from outside,
# the window server's on-screen Penumbra windows at the status bar layer (25). Usage: statusitem_trial.sh OUT_DIR
set -uo pipefail
cd "$(dirname "$0")/.."
OUT=${1:-docs/evidence}; N=${N:-15}
for variant in ${VARIANTS:-menubarextra appkit}; do
    log="$OUT/p8-statusitem-$variant.txt"; : > "$log"
    for i in $(seq 1 "$N"); do
        env PENUMBRA_TRACE=1 PENUMBRA_STATUS_ITEM=$([ $variant = appkit ] && echo appkit || echo menubarextra) \
            build/Penumbra.app/Contents/MacOS/Penumbra -isOn '<false/>' > "$OUT/.run.log" 2>&1 &
        pid=$!
        sleep 2.6
        echo "launch $i" >> "$log"
        grep -o 'Penumbra statusitem.*' "$OUT/.run.log" >> "$log"
        build/tools/windows | grep 'layer=25' | sed 's/^/  windowserver /' >> "$log"
        kill "$pid"; wait "$pid" 2>/dev/null
        sleep 1
    done
    rm -f "$OUT/.run.log"
done

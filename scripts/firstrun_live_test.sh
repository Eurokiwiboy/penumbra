#!/bin/bash
# P9 Fix 1 live test. Backs up the settings, runs build/Penumbra.app for 4 s in two states, restores the settings exactly.
#   existing: only firstRunDone removed (a user from before P9): expect no first-run panel.
#   first:    firstRunDone and isOn removed (a new user): expect the panel and overlays at alpha 0.
# Prints every window of the build instance (onscreen=1 means drawn): overlays at layer 1000, panel at 1001.
swiftc -O scripts/allwin.swift -o build/tools/allwin
set -uo pipefail
cd "$(dirname "$0")/.."
D=com.ekblabs.penumbra; B=build/settings-backup-p9.plist
defaults export $D "$B"; plutil -convert xml1 -o build/settings-backup-p9.xml "$B"
for case in existing first; do
    defaults delete $D firstRunDone 2>/dev/null
    [ $case = first ] && defaults delete $D isOn 2>/dev/null
    PENUMBRA_TRACE=1 build/Penumbra.app/Contents/MacOS/Penumbra > build/tools/.fr.log 2>&1 & p=$!
    sleep 4
    echo "== case $case (pid $p)"
    grep -oE 'Penumbra (first run|panel).*' build/tools/.fr.log || echo "(no first-run log line)"
    build/tools/allwin $p
    kill $p; wait $p 2>/dev/null
    defaults import $D "$B"
    for k in firstRunDone; do grep -q "<key>$k</key>" build/settings-backup-p9.xml || defaults delete $D $k 2>/dev/null; done
    sleep 1
done
defaults export $D - | plutil -convert xml1 -o - - | diff - build/settings-backup-p9.xml && echo "settings restored: identical to backup"

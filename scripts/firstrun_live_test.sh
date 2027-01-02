#!/bin/bash
# P9 Fix 1 live test. Backs up the settings, runs build/hooks/Lampdown.app for 4 s in two states, restores the settings exactly.
#   existing: only firstRunDone removed (a user from before P9): expect no first-run panel.
#   first:    firstRunDone and isOn removed (a new user): expect the panel and no overlay on screen.
# Prints every window of the build instance (onscreen=1 means drawn): overlays at layer 1000, panel at 1001.
mkdir -p build/tools; swiftc -O scripts/allwin.swift -o build/tools/allwin
set -uo pipefail
cd "$(dirname "$0")/.."
D=com.ekblabs.lampdown; B=build/settings-backup-p9.plist
defaults export $D "$B"; plutil -convert xml1 -o build/settings-backup-p9.xml "$B"
for case in existing first; do
    defaults delete $D firstRunDone 2>/dev/null
    [ $case = first ] && defaults delete $D isOn 2>/dev/null
    LAMPDOWN_TRACE=1 build/hooks/Lampdown.app/Contents/MacOS/Lampdown > build/tools/.fr.log 2>&1 & p=$!
    sleep 4
    echo "== case $case (pid $p)"
    grep -oE 'Lampdown (first run|panel).*' build/tools/.fr.log || echo "(no first-run log line)"
    build/tools/allwin $p
    kill $p; wait $p 2>/dev/null
    defaults import $D "$B"
    for k in firstRunDone; do grep -q "<key>$k</key>" build/settings-backup-p9.xml || defaults delete $D $k 2>/dev/null; done
    sleep 1
done
defaults export $D - | plutil -convert xml1 -o - - | diff - build/settings-backup-p9.xml && echo "settings restored: identical to backup"

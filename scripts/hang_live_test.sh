#!/bin/bash
# P9 Fix 2 live test: LAMPDOWN_TEST_HANG=1 blocks the main thread 3 s after launch; the watchdog must end the process
# within 10 s of launch and leave no window. Then a normal launch must still work. The shade is held off through the
# argument domain, so nothing is dimmed and nothing is written to the settings.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tools; swiftc -O scripts/allwin.swift -o build/tools/allwin
APP=build/hooks/Lampdown.app/Contents/MacOS/Lampdown
for run in 1 2 3; do
    start=$(date +%s)
    LAMPDOWN_TEST_HANG=1 $APP -isOn '<false/>' > build/tools/.hang.log 2>&1 & p=$!
    gone=""
    for i in $(seq 1 24); do sleep 0.5; kill -0 $p 2>/dev/null || { gone=$(( $(date +%s) - start )); break; }; done
    wait $p 2>/dev/null; code=$?
    echo "hang run $run: pid $p gone after ${gone:-NOT GONE (>12 s)} s, exit status $code, windows left: $(build/tools/allwin $p | wc -l | tr -d ' ')"
    grep -o 'Lampdown watchdog.*' build/tools/.hang.log
    [ -z "$gone" ] && kill $p
done
$APP -isOn '<false/>' > build/tools/.hang.log 2>&1 & p=$!
sleep 7
echo "normal launch: pid $p running=$(kill -0 $p 2>/dev/null && echo yes || echo no) windows: $(build/tools/allwin $p | wc -l | tr -d ' ')"
kill $p; wait $p 2>/dev/null

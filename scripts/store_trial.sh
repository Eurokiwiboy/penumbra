#!/bin/bash
# Does Lampdown still work inside the App Sandbox? Builds the sandboxed version and runs it. Throwaway Macs (CI) only.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=$1; mkdir -p "$OUT"; fail() { echo "FAIL: $*"; exit 1; }
sw_vers
STORE=1 ./scripts/build.sh >/dev/null
echo "What the store rules say about the build:"; ./scripts/store_check.sh build/Lampdown.app LAMPDOWN_
HOOKS=1 STORE=1 ./scripts/build.sh >/dev/null
APP=build/hooks/Lampdown.app/Contents/MacOS/Lampdown
env LAMPDOWN_CAPTURE=1 LAMPDOWN_COLOUR=60 "$APP" >"$OUT/app.log" 2>&1 & HP=$!
sleep 7; kill -0 $HP || { cat "$OUT/app.log"; fail "did not start in the sandbox"; }
[ -d ~/Library/Containers/com.ekblabs.lampdown ] || fail "no container, so it was not sandboxed"
swift scripts/windows.swift | tee "$OUT/windows.txt"
grep -q 'layer=1000' "$OUT/windows.txt" || fail "no shade in the sandbox"
screencapture -x "$OUT/red.png"; swift scripts/redcheck.swift "$OUT/red.png" || fail "the colour does not filter the screen in the sandbox"
swift scripts/press0.swift; sleep 1
if swift scripts/windows.swift | grep -q 'layer=1000'; then fail "Control-Option-Command-0 does not work in the sandbox"; fi
echo "Open at login in the sandbox:"; "$APP" --login-item status || true
kill $HP
echo "Sandbox refusals:"; log show --last 2m --style compact --predicate 'eventMessage CONTAINS "Sandbox: Lampdown"' | grep deny | sed 's/.*deny/deny/' | sort | uniq -c | head -20 || echo none
echo "STORE TRIAL PASS"

#!/bin/bash
# Tests a DMG as a new user's Mac would see it: mounts it, copies the app to /Applications, checks it, runs it and takes a
# screenshot. For a throwaway Mac (CI) only: refuses if Lampdown is already installed. Usage: smoke.sh DMG OUT_DIR HOOKS_ZIP
# HOOKS_ZIP holds the same app built with HOOKS=1, for the hang test only.
set -euo pipefail
DMG=$1; OUT=$2; HOOKS=$3; mkdir -p "$OUT"
APP=/Applications/Lampdown.app; BIN=$APP/Contents/MacOS/Lampdown
[ ! -e "$APP" ] || { echo "Lampdown is already installed here, stopping"; exit 1; }
fail() { echo "FAIL: $*"; exit 1; }
sw_vers; uname -m
hdiutil verify "$DMG" 2>&1 | tail -1
MNT=$(mktemp -d); hdiutil attach "$DMG" -readonly -nobrowse -mountpoint "$MNT" >/dev/null
ls -l "$MNT"; ditto "$MNT/Lampdown.app" "$APP"; hdiutil detach "$MNT" >/dev/null
codesign --verify --strict --verbose=2 "$APP"
lipo -archs "$BIN"
[ -f "$APP/Contents/Resources/Assets.car" ] || fail "layered icon missing"
echo "Private strings in the app:"; if grep -rlaE '/Users/ej|@gmail' "$APP"; then fail "private data in the app"; else echo none; fi
echo "Gatekeeper on a downloaded copy (rejected is expected, it is not notarised):"
cp -R "$APP" "$OUT/q.app"; xattr -w com.apple.quarantine "0083;00000000;Safari;" "$OUT/q.app"; spctl -a -vv "$OUT/q.app" 2>&1 || true; rm -rf "$OUT/q.app"
windows() { swift "$(dirname "$0")/windows.swift"; }
open "$APP"; sleep 12
PID=$(pgrep -x Lampdown) || fail "not running after 12 s"
echo "First run windows:"; windows | tee "$OUT/first-run.txt"
grep -q 'layer=1001' "$OUT/first-run.txt" || fail "panel not on screen"
if grep -q 'layer=0 ' "$OUT/first-run.txt"; then fail "an extra window opened at launch"; fi
awk '/layer=1000 /{split($2,a,"="); if (a[2]>0) exit 1}' "$OUT/first-run.txt" || fail "screen dimmed on first run"
screencapture -x "$OUT/first-run.png" || echo "no screenshot"
echo "Network:"; if lsof -nP -i -a -p "$PID"; then fail "network socket open"; else echo none; fi
osascript -e 'tell application id "com.ekblabs.lampdown" to quit' || kill "$PID"; sleep 2
pgrep -x Lampdown && fail "did not quit"
defaults delete com.ekblabs.lampdown  # as if new here, coming from Penumbra 0.3.0
defaults write com.ekblabs.penumbra isOn -bool true; defaults write com.ekblabs.penumbra level -float 0.6
open "$APP"; sleep 6
echo "Settings carried over from Penumbra, shade on at 60 %:"; windows | tee "$OUT/on.txt"
awk '/layer=1000 /{split($2,a,"="); if (a[2]>0.59 && a[2]<0.61) ok=1} END{exit !ok}' "$OUT/on.txt" || fail "shade not at 60 %"
pkill -9 -x Lampdown; sleep 1; [ -z "$(windows)" ] || fail "overlay left behind"
echo "Hang test:"; HD=$(mktemp -d); ditto -x -k "$HOOKS" "$HD"
env LAMPDOWN_TEST_HANG=1 "$HD/Lampdown.app/Contents/MacOS/Lampdown" >/dev/null 2>&1 & HP=$!
sleep 14; if kill -0 $HP 2>/dev/null; then fail "hang not ended"; else echo "ended by itself"; fi
echo "Release build ignores the test switches:"; env LAMPDOWN_TEST_HANG=1 "$BIN" >/dev/null 2>&1 & HP=$!
sleep 14; kill -0 $HP 2>/dev/null || fail "release build obeyed a test switch"; kill $HP; echo "still running"
echo "ALL PASS"

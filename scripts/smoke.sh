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
if grep -q 'layer=1000' "$OUT/first-run.txt"; then fail "a shade window on first run"; fi
screencapture -x "$OUT/first-run.png" || echo "no screenshot"
echo "Network:"; if lsof -nP -i -a -p "$PID"; then fail "network socket open"; else echo none; fi
osascript -e 'tell application id "com.ekblabs.lampdown" to quit' || kill "$PID"; sleep 2
pgrep -x Lampdown && fail "did not quit"
defaults delete com.ekblabs.lampdown  # as if new here, coming from Penumbra 0.3.0
defaults write com.ekblabs.penumbra isOn -bool true; defaults write com.ekblabs.penumbra level -float 0.6
open "$APP"; sleep 6
echo "Settings carried over from Penumbra, shade on at 60 %:"; windows | tee "$OUT/on.txt"
grep -q 'layer=1000' "$OUT/on.txt" || fail "no shade window"
[ "$(defaults read com.ekblabs.lampdown level)" = "0.6" ] || fail "level not carried over"
pkill -9 -x Lampdown; sleep 1; [ -z "$(windows)" ] || fail "overlay left behind"
echo "After a forced end it opens with the shade off:"
open "$APP"; sleep 6; windows | tee "$OUT/after-force.txt"
grep -q 'layer=1001' "$OUT/after-force.txt" || fail "no panel after a forced end"
if grep -q 'layer=1000' "$OUT/after-force.txt"; then fail "the shade came back after a forced end"; fi
echo "A second copy leaves:"; env "$BIN" >/dev/null 2>&1 & SP=$!
sleep 4; if kill -0 $SP 2>/dev/null; then fail "two copies run"; fi; [ "$(pgrep -x Lampdown | wc -l)" -eq 1 ] || fail "not exactly one copy"
pkill -9 -x Lampdown; sleep 1
HD=$(mktemp -d); ditto -x -k "$HOOKS" "$HD"
echo "Red in the real app, 30 % (the test switch lets screenshots see the shade):"
defaults write com.ekblabs.lampdown level -float 0.3
env LAMPDOWN_CAPTURE=1 LAMPDOWN_COLOUR=60 "$HD/Lampdown.app/Contents/MacOS/Lampdown" >/dev/null 2>&1 & HP=$!
sleep 6; screencapture -x "$OUT/red.png"; windows | tee "$OUT/red.txt"
swift "$(dirname "$0")/redcheck.swift" "$OUT/red.png" || fail "the screen is not red"
grep -q 'layer=1001' "$OUT/red.txt" || fail "the panel is not above the red shade"
echo "Nobody answers, so after 15 s the screen is back to normal:"
sleep 14; if windows | grep -q 'layer=1000'; then fail "still red"; else echo "back"; fi
kill $HP; sleep 1
echo "Red saved by 0.6, shade on, then a restart:"
defaults write com.ekblabs.lampdown colour -int 60; defaults write com.ekblabs.lampdown isOn -bool true; defaults write com.ekblabs.lampdown running -bool false
env LAMPDOWN_CAPTURE=1 "$HD/Lampdown.app/Contents/MacOS/Lampdown" >/dev/null 2>&1 & HP=$!
sleep 6; screencapture -x "$OUT/restart.png"; kill $HP; sleep 1
if swift "$(dirname "$0")/redcheck.swift" "$OUT/restart.png" >/dev/null; then fail "a restart opened in Red"; else echo "not red"; fi
echo "Hang test:"
env LAMPDOWN_TEST_HANG=1 "$HD/Lampdown.app/Contents/MacOS/Lampdown" >/dev/null 2>&1 & HP=$!
sleep 14; if kill -0 $HP 2>/dev/null; then fail "hang not ended"; else echo "ended by itself"; fi
echo "Release build ignores the test switches:"; env LAMPDOWN_TEST_HANG=1 "$BIN" >/dev/null 2>&1 & HP=$!
sleep 14; kill -0 $HP 2>/dev/null || fail "release build obeyed a test switch"; kill $HP; echo "still running"
echo "ALL PASS"

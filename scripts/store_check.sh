#!/bin/bash
# Checks a built .app against the Mac App Store rules that a script can judge. It reads only, needs no Apple account and sends
# nothing. A pass is not an approval: a person at Apple still decides. Usage: store_check.sh APP [word that must not be in the app]
set -uo pipefail
APP=$1; BAD=${2:-}; P="$APP/Contents/Info.plist"; fails=0
key() { /usr/libexec/PlistBuddy -c "Print $1" "$P" 2>/dev/null; }
check() { if [ "$2" = 0 ]; then echo "PASS  $1"; else echo "FAIL  $1"; fails=$((fails + 1)); fi; }
BIN="$APP/Contents/MacOS/$(key CFBundleExecutable)"
ENT=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -convert json -o - - 2>/dev/null)
codesign --verify --deep --strict "$APP" 2>/dev/null; check "signature is intact" $?
[[ "$ENT" == *'"com.apple.security.app-sandbox":true'* ]]; check "App Sandbox is on (guideline 2.4.5)" $?
echo "      entitlements, each needs a reason: ${ENT:-none}"
[[ "$ENT" != *get-task-allow* ]]; check "no debugging entitlement" $?
[[ "$(key CFBundleIdentifier)" =~ ^[A-Za-z0-9.-]+$ ]]; check "bundle id is valid" $?
[[ "$(key CFBundleShortVersionString)" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; check "version is plain numbers" $?
[[ "$(key CFBundleVersion)" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; check "build number is plain numbers" $?
[[ "$(key LSApplicationCategoryType)" == public.app-category.* ]]; check "category is set" $?
[ -n "$(key LSMinimumSystemVersion)" ]; check "minimum macOS is set" $?
[ -n "$(key ITSAppUsesNonExemptEncryption)" ]; check "export question is answered" $?
plutil -lint "$APP/Contents/Resources/PrivacyInfo.xcprivacy" >/dev/null 2>&1; check "privacy manifest is there and valid" $?
I=$(mktemp -d); iconutil -c iconset "$APP/Contents/Resources/$(key CFBundleIconFile | sed 's/\.icns$//').icns" -o "$I/i.iconset" 2>/dev/null
[ -f "$I/i.iconset/icon_512x512@2x.png" ]; check "icon goes up to 1024 pixels" $?
[[ "$(lipo -archs "$BIN")" == *arm64* ]]; check "runs on Apple silicon ($(lipo -archs "$BIN"))" $?
! otool -L "$BIN" | tail -n +2 | grep -vE '^\S.*:$|/System/Library/Frameworks/|/usr/lib/' | grep -q .; check "uses only public system libraries" $?
! find "$APP" -name '*.entitlements' -o -name '*.xctest' -o -name Sparkle.framework | grep -q .; check "no test files, entitlement files or own updater inside" $?
! grep -rlaqE '/Users/[a-z]|@gmail\.com' "$APP"; check "no home folder or private address inside" $?
if [ -n "$BAD" ]; then ! grep -rlaq "$BAD" "$APP"; check "no \"$BAD\" inside" $?; fi
echo "$fails failed"
[ "$fails" = 0 ]

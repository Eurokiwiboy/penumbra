#!/bin/bash
# Builds build/Lampdown.app, ad-hoc signed ("Sign to Run Locally"). Overwrites files in place; no deletes.
# STORE=1 adds the App Sandbox that the Mac App Store requires (a trial: it is still ad-hoc signed and cannot be submitted).
# HOOKS=1 builds build/hooks/Lampdown.app instead, with the test switches (LAMPDOWN_TRACE and so on). Never ship that one.
set -euo pipefail
cd "$(dirname "$0")/.."
ARCHS=(--arch arm64 --arch x86_64)  # universal: Apple silicon and Intel
APP=build/Lampdown.app
if [ "${HOOKS:-}" = 1 ]; then ARCHS+=(-Xswiftc -DTEST_HOOKS --scratch-path .build/hooks); APP=build/hooks/Lampdown.app; fi
swift build -c release "${ARCHS[@]}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# App icon: an .iconset from the brand PNGs (each size and its @2x), then AppIcon.icns.
SET=build/AppIcon.iconset
mkdir -p "$SET"
for s in 16 32 128 256 512; do
    cp -f "assets/brand/icon_$s.png" "$SET/icon_${s}x${s}.png"
    cp -f "assets/brand/icon_$((s * 2)).png" "$SET/icon_${s}x${s}@2x.png"
done
iconutil -c icns "$SET" -o "$APP/Contents/Resources/AppIcon.icns"
# Layered icon for macOS 26 and later (light, dark, clear, tinted). Needs Xcode 26; older macOS uses AppIcon.icns.
CAR=build/icon-car; mkdir -p "$CAR"
xcrun actool assets/brand/AppIcon.icon --compile "$CAR" --app-icon AppIcon --platform macosx --target-device mac \
    --minimum-deployment-target 14.0 --output-partial-info-plist "$CAR/partial.plist" --output-format human-readable-text --errors --warnings
cp -f "$CAR/Assets.car" "$APP/Contents/Resources/Assets.car"
# Menu bar glyph (template image), 18 pt at @2x and @4x.
install -m 644 assets/brand/glyph_36.png assets/brand/glyph_72.png "$APP/Contents/Resources/"
cp -f "$(swift build -c release "${ARCHS[@]}" --show-bin-path)/Lampdown" "$APP/Contents/MacOS/Lampdown"
cp -f scripts/Info.plist "$APP/Contents/Info.plist"
install -m 644 scripts/PrivacyInfo.xcprivacy "$APP/Contents/Resources/PrivacyInfo.xcprivacy"
strip -S "$APP/Contents/MacOS/Lampdown" 2>/dev/null  # drop debug symbols: they hold the build folder path (the user name)
SIGN=(--force --sign -)
if [ "${STORE:-}" = 1 ]; then SIGN+=(--entitlements scripts/store.entitlements --options runtime); fi
codesign "${SIGN[@]}" "$APP"
codesign --verify --verbose "$APP"
echo "Built $APP"

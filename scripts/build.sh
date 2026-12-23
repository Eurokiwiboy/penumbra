#!/bin/bash
# Builds build/Penumbra.app, ad-hoc signed ("Sign to Run Locally"). Overwrites files in place; no deletes.
set -euo pipefail
cd "$(dirname "$0")/.."
ARCHS=(--arch arm64 --arch x86_64)  # universal: Apple silicon and Intel
swift build -c release "${ARCHS[@]}"
APP=build/Penumbra.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# App icon: an .iconset from the brand PNGs (each size and its @2x), then AppIcon.icns.
SET=build/AppIcon.iconset
mkdir -p "$SET"
for s in 16 32 128 256 512; do
    cp -f "assets/brand/icon_$s.png" "$SET/icon_${s}x${s}.png"
    cp -f "assets/brand/icon_$((s * 2)).png" "$SET/icon_${s}x${s}@2x.png"
done
iconutil -c icns "$SET" -o "$APP/Contents/Resources/AppIcon.icns"
# Menu bar glyph (template image), 18 pt at @2x and @4x.
install -m 644 assets/brand/glyph_36.png assets/brand/glyph_72.png "$APP/Contents/Resources/"
cp -f "$(swift build -c release "${ARCHS[@]}" --show-bin-path)/Penumbra" "$APP/Contents/MacOS/Penumbra"
cp -f scripts/Info.plist "$APP/Contents/Info.plist"
strip -S "$APP/Contents/MacOS/Penumbra" 2>/dev/null  # drop debug symbols: they hold the build folder path (the user name)
codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"
echo "Built $APP"

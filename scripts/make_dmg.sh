#!/bin/bash
# Builds build/Lampdown-<version>.dmg: Lampdown.app plus an Applications link and a short read-me, compressed, with hdiutil only.
# The app inside is ad hoc signed and not notarised. Prints the SHA-256.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
V=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' build/Lampdown.app/Contents/Info.plist)
STAGE=$(mktemp -d build/dmg-stage.XXXXXX)  # a new folder each time, so nothing is ever deleted
DMG="build/Lampdown-$V.dmg"
ditto build/Lampdown.app "$STAGE/Lampdown.app"
ln -s /Applications "$STAGE/Applications"
cp scripts/read-me-first.txt "$STAGE/Read me first.txt"
hdiutil create -volname "Lampdown $V" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
echo "Built $DMG"
shasum -a 256 "$DMG"

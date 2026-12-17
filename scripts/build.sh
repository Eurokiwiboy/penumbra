#!/bin/bash
# Builds build/Penumbra.app, ad-hoc signed ("Sign to Run Locally"). Overwrites files in place; no deletes.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP=build/Penumbra.app
mkdir -p "$APP/Contents/MacOS"
cp -f "$(swift build -c release --show-bin-path)/Penumbra" "$APP/Contents/MacOS/Penumbra"
cp -f scripts/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"
echo "Built $APP"

#!/bin/bash
# Builds Penumbra and installs it to /Applications/Penumbra.app.
# An existing copy is moved to build/backup-<date>/ first, never deleted. Launch at login stays as it was (off by default).
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
DEST=/Applications/Penumbra.app
osascript -e 'quit app "Penumbra"' 2>/dev/null || true
sleep 1
if [ -e "$DEST" ]; then
  B="build/backup-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$B"; mv "$DEST" "$B/"
  echo "Moved the old copy to $B/Penumbra.app"
fi
ditto build/Penumbra.app "$DEST"
codesign --verify --verbose "$DEST"
echo "Installed $DEST. Open it with: open $DEST"

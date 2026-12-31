#!/bin/bash
# Builds Lampdown and installs it to /Applications/Lampdown.app.
# An existing copy is moved to build/backup-<date>/ first, never deleted. Launch at login stays as it was (off by default).
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
DEST=/Applications/Lampdown.app
OLD=/Applications/Penumbra.app  # the name up to 0.3.0; two copies would dim twice and fight over the shortcuts
osascript -e 'quit app "Lampdown"' 2>/dev/null || true
[ ! -e "$OLD" ] || osascript -e 'quit app id "com.ekblabs.penumbra"' 2>/dev/null || true
sleep 1
if [ -e "$OLD" ]; then
  B="build/backup-$(date +%Y%m%d-%H%M%S)-penumbra"; mkdir -p "$B"; mv "$OLD" "$B/"
  echo "Moved Penumbra to $B/. Its settings stay where they are and are copied on first launch."
fi
if [ -e "$DEST" ]; then
  B="build/backup-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$B"; mv "$DEST" "$B/"
  echo "Moved the old copy to $B/Lampdown.app"
fi
ditto build/Lampdown.app "$DEST"
codesign --verify --verbose "$DEST"
echo "Installed $DEST. Open it with: open $DEST"

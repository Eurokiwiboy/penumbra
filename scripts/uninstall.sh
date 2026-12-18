#!/bin/bash
# Removes Penumbra: switches launch at login off, moves the app to the Trash, deletes its settings.
# Usage: scripts/uninstall.sh [--keep-settings]
set -uo pipefail
APP=/Applications/Penumbra.app
osascript -e 'quit app "Penumbra"' 2>/dev/null; sleep 1
pkill -x Penumbra 2>/dev/null
if [ -x "$APP/Contents/MacOS/Penumbra" ]; then "$APP/Contents/MacOS/Penumbra" --unregister-login-item; echo "Launch at login switched off"; fi
if [ -e "$APP" ]; then trash "$APP" && echo "Moved $APP to the Trash"; else echo "No $APP"; fi
if [ "${1:-}" != "--keep-settings" ]; then defaults delete com.ekblabs.penumbra 2>/dev/null && echo "Settings deleted"; fi
exit 0

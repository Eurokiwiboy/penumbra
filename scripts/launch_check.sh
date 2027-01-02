#!/bin/bash
# Launches the app N times and counts launches where the menu bar item is missing.
# Usage: scripts/launch_check.sh [N]
cd "$(dirname "$0")/.."
n=${1:-15}; missing=0
for i in $(seq "$n"); do
  pkill -x Lampdown; sleep 1
  open build/Lampdown.app; sleep 3
  mb=$(osascript -e 'tell application "System Events" to tell process "Lampdown" to return count of menu bars' 2>/dev/null)
  wins=$(swift -e 'import CoreGraphics
let l = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
print(l.filter { ($0[kCGWindowOwnerName as String] as? String) == "Lampdown" }.map { "\($0[kCGWindowLayer as String]!)" }.joined(separator: ","))' 2>/dev/null)
  [ "$mb" = "2" ] || missing=$((missing+1))
  echo "launch $i menubars=$mb windowLayers=$wins"
done
pkill -x Lampdown
echo "missing $missing of $n"
[ "$missing" = 0 ]

#!/bin/bash
# Live P1 checks on a real Mac. Needs Accessibility for the terminal. Exits non-zero on any failure.
set -u
cd "$(dirname "$0")/.."
fail=0
check() { if [ "$2" = "$3" ]; then echo "PASS $1 (got $2)"; else echo "FAIL $1 (want $3, got $2)"; fail=1; fi; }
alphas() { swift scripts/windows.swift | grep 'layer=1000' | sed 's/.*alpha=\([0-9.]*\).*/\1/' | awk '{printf "%.2f ", $1}'; }
ax() { for _ in 1 2 3; do out=$(ax1 "$@" 2>/dev/null) && { echo "$out"; return 0; }; sleep 1; done; echo "ax failed: $*"; return 1; }
ax1() { osascript - "$@" <<'OSA'
on run argv
tell application "System Events" to tell process "Penumbra"
	set ws to missing value
	repeat 6 times
		try
			repeat with i from 1 to count of windows
				if (item 1 of (get size of window i)) < 1000 then set ws to window i
			end repeat
		end try
		if ws is not missing value then exit repeat
		click menu bar item 1 of menu bar 2
		delay 0.8
	end repeat
	set g to UI element 1 of ws
	set cmd to item 1 of argv
	if cmd is "slider" then
		set sl to (first UI element of g whose role is "AXSlider")
		-- step from the current value so the level never passes through 0 (which reorders windows)
		set cur to (round (((value of sl) as real) * 20)) as integer
		set target to (item 2 of argv) as integer
		repeat (target - cur) times
			perform action "AXIncrement" of sl
		end repeat
		repeat (cur - target) times
			perform action "AXDecrement" of sl
		end repeat
	end if
	if cmd is "toggle" then click (first UI element of g whose role is "AXCheckBox")
	delay 0.5
	return value of (first UI element of g whose role is "AXStaticText")
end tell
end run
OSA
}
menubars() { osascript -e 'tell application "System Events" to tell process "Penumbra" to return count of menu bars' 2>/dev/null; }
pkill -x Penumbra; sleep 1
open build/Penumbra.app; sleep 2
check "status item present after launch" "$(menubars)" "2"
n=$(swift scripts/windows.swift | grep -c 'layer=1000'); screens=$(swift -e 'import AppKit; print(NSScreen.screens.count)' 2>/dev/null || echo "?")
check "one overlay per screen" "$n" "$screens"
check "default level" "$(alphas)" "$(printf '0.30 %.0s' $(seq "$screens"))"
for lv in 0.9 0.55 0.05; do
  label=$(ax slider "$(awk -v l=$lv 'BEGIN{printf "%d", l*20+0.5}')"); want=$(printf '%.2f ' $(for _ in $(seq "$screens"); do echo $lv; done))
  check "slider $lv label=[$label]" "$(alphas)" "$want"
done
ax toggle >/dev/null; check "toggle off hides overlays" "$(swift scripts/windows.swift | grep -c 'layer=1000')" "0"
t=$(ax toggle); check "toggle on restores [ax: $t]" "$(alphas)" "$(printf '0.05 %.0s' $(seq "$screens"))"
for t in 1 2 3; do
  open build/Penumbra.app; sleep 2
  pkill -9 -x Penumbra; sleep 0.3
  check "kill -9 trial $t removes overlays" "$(swift scripts/windows.swift | grep -c 'layer=1000')" "0"
done
open build/Penumbra.app; sleep 3
check "status item present after relaunch following kill -9" "$(menubars)" "2"
exit $fail

#!/bin/bash
# Live P1 checks on a real Mac. Needs Accessibility for the terminal. Exits non-zero on any failure.
set -u
cd "$(dirname "$0")/.."
fail=0
check() { if [ "$2" = "$3" ]; then echo "PASS $1 (got $2)"; else echo "FAIL $1 (want $3, got $2)"; fail=1; fi; }
alphas() { swift scripts/windows.swift | grep 'layer=1000' | sed 's/.*alpha=\([0-9.]*\).*/\1/' | awk '{printf "%.2f ", $1}'; }
ax() { for _ in 1 2 3; do out=$(ax1 "$@" 2>/dev/null) && { echo "$out"; return 0; }; sleep 1; done; echo "ax failed: $*"; return 1; }
ax1() { open build/Lampdown.app; sleep 0.5   # opening the running app shows its control panel
osascript - "$@" <<'OSA'
on run argv
tell application "System Events" to tell process "Lampdown"
	set g to UI element 1 of (first window whose title is "Lampdown")
	set cmd to item 1 of argv
	if cmd is "slider" then
		-- argv: slider TARGET_STEPS [INDEX]; no index means every display's slider
		set sls to (every UI element of g whose role is "AXSlider")
		set target to (item 2 of argv) as integer
		repeat with n from 1 to count of sls
			if (count of argv) < 3 or n = ((item 3 of argv) as integer) then
				set sl to item n of sls
				-- SwiftUI sliders ignore "set value"; step from the current value instead
				set cur to (round (((value of sl) as real) * 20)) as integer
				repeat (target - cur) times
					perform action "AXIncrement" of sl
				end repeat
				repeat (cur - target) times
					perform action "AXDecrement" of sl
				end repeat
			end if
		end repeat
	end if
	if cmd is "toggle" then click (first UI element of g whose role is "AXCheckBox") -- the first checkbox is "Shade on"
	delay 0.5
	return value of (first UI element of g whose role is "AXStaticText")
end tell
end run
OSA
}
menubars() { osascript -e 'tell application "System Events" to tell process "Lampdown" to return count of menu bars' 2>/dev/null; }
pkill -x Lampdown; sleep 1
defaults delete com.ekblabs.lampdown levels 2>/dev/null; defaults write com.ekblabs.lampdown level -float 0.3; defaults write com.ekblabs.lampdown isOn -bool true  # known start state
open build/Lampdown.app; sleep 2
echo "INFO menu bars seen by System Events after launch: $(menubars) (2 = icon exposed; macOS 27 hides some items, so not a pass/fail check)"
n=$(swift scripts/windows.swift | grep -c 'layer=1000'); screens=$(swift -e 'import AppKit; print(NSScreen.screens.count)' 2>/dev/null || echo "?")
check "one overlay per screen" "$n" "$screens"
check "default level" "$(alphas)" "$(printf '0.30 %.0s' $(seq "$screens"))"
for lv in 0.9 0.55 0.05; do
  label=$(ax slider "$(awk -v l=$lv 'BEGIN{printf "%d", l*20+0.5}')"); want=$(printf '%.2f ' $(for _ in $(seq "$screens"); do echo $lv; done))
  check "slider $lv label=[$label]" "$(alphas)" "$want"
done
ax slider 18 1 >/dev/null; ax slider 4 2 >/dev/null
check "each display keeps its own level" "$(alphas | tr ' ' '\n' | sort -u | grep -c .)" "$screens"
ax slider 1 >/dev/null
ax toggle >/dev/null; check "toggle off sets overlays to alpha 0" "$(alphas)" "$(printf '0.00 %.0s' $(seq "$screens"))"
t=$(ax toggle); check "toggle on restores [ax: $t]" "$(alphas)" "$(printf '0.05 %.0s' $(seq "$screens"))"
for t in 1 2 3; do
  open build/Lampdown.app; sleep 2
  pkill -9 -x Lampdown; sleep 0.3
  check "kill -9 trial $t removes overlays" "$(swift scripts/windows.swift | grep -c 'layer=1000')" "0"
done
open build/Lampdown.app; sleep 3
echo "INFO menu bars after relaunch: $(menubars)"
exit $fail

# Test results

Machine: MacBook Pro 16-inch (Nov 2023), Apple M3 Max, macOS 27.3 (26C62), Xcode 27.3, Swift 6.4.4.
Displays: built-in Retina (2056 x 1329 points) and a Samsung 4K (3840 x 2160) to its left.
Date: 18 Dec 2026.

## P0

| Check | Result | Evidence |
| --- | --- | --- |
| Release build and ad-hoc signature | PASS | `evidence/p0-build.log` |
| Process runs after `open` | PASS | `evidence/p0-pgrep.txt` |
| Menu bar item exists, Quit ends the process | PASS | `evidence/p0-menubar-quit.txt` (read through System Events) |
| Menu bar screenshot | NOT DONE | The shell has no Screen Recording permission, so `screencapture` fails. Needs Elliott's eyes |

## P1

Window level used: `.screenSaver` (CGWindow layer 1000). `sharingType = .none` is set.

| Check | Result | Evidence |
| --- | --- | --- |
| Level snaps to 5 % steps within 0 to 90 % | PASS. Unit test; it fails when the cap is changed to 95 % | `evidence/p1-unit-tests.log` |
| One overlay per screen, opacity equals the level | PASS (2 screens) | `evidence/p1-live-tests.txt` |
| Slider 90, 55 and 5 % set overlay opacity to match | PASS in 4 of 6 runs; the 2 failures are runs where the menu bar item never appeared (see open issue) | `evidence/p1-live-tests*.txt` |
| Toggle off removes the overlays, toggle on restores | Off PASS in every run that reached it. On failed once with the item present (run 3, cause not found, may be the test harness) | same |
| Clicks pass through the shade | PASS. A real mouse click reaches a test window under the shade. Negative control: with a mouse-catching window above it, the click does not arrive | `evidence/p1-clickprobe.txt`, `scripts/clickprobe.swift` |
| Shade stays on over a full-screen window in its own Space | PASS. Both overlays on screen while the probe window is full screen, and the click still passes through | same |
| `kill -9` restores full brightness at once | PASS, 3 of 3 trials per run, overlays gone within 0.3 s | `evidence/p1-live-tests*.txt` |
| Overlays rebuilt on display change and Space change | Code in place, not exercised (no display was plugged or unplugged) | `Sources/Penumbra/Shade.swift` |
| Full-screen Safari, switching Spaces by hand | NOT DONE. Needs Elliott | |
| Cmd-Shift-3 screenshot dimmed or not | NOT DONE. Needs Elliott | |
| It looks dimmed to the eye | NOT DONE. Needs Elliott | |

## Open issue found in P1

The menu bar item sometimes does not appear after launch: 3 of about 15 launches, in a run of tests that relaunch the app repeatedly. The overlay still dims, so the only way to turn it off is `killall Penumbra`. Cause not confirmed. One guess is a crowded menu bar on a notched display, where macOS drops items that do not fit. P2 should add a global shortcut that sets the level to 0 so a missing icon never traps the user.

## P2 (18 Dec 2026)

G1, checked by Elliott on 18 Dec: menu icon present and both screens dimmed; the shade stays over full-screen Safari across Spaces; a Cmd-Shift-3 screenshot is not dimmed.

Shortcuts are Control-Option-Command plus a key, registered with Carbon `RegisterEventHotKey` (no Accessibility permission): Down dims 5 %, Up brightens 5 %, S turns the shade on or off, 0 sets the level to 0 (panic), P opens the control panel.

| Check | Result | Evidence |
| --- | --- | --- |
| Unit tests: 5 % steps, settings survive a relaunch, shortcut actions step and clamp | PASS, 3 tests. The persistence test fails when the save line is removed | `evidence/p2-unit-tests.log` |
| Every shortcut changes the overlay, timed from key event to the overlay reading the new value | PASS, 84 presses over 3 runs, 0 failures, slowest 68.3 ms (under 100 ms). Timing includes about 4 ms of polling | `evidence/p2-hotkeys-run1..3.txt`, `scripts/hotkey_test.swift` |
| Panic shortcut | PASS, overlays at alpha 0 within 23 ms | same |
| Level and on/off survive quit and relaunch | PASS (65 % before and after) | `evidence/p2-persist-login.txt` |
| Launch at login toggle in the panel | PASS. On added a Penumbra login item; off left it disabled. Left off | same |
| Control panel opens when the app is opened again (Finder, Spotlight, `open`) | PASS. The live tests now drive the panel | `evidence/p2-live-tests-run*.txt` |
| Slider, toggle and `kill -9` through the panel | PASS in 3 of 3 runs (10 checks each) | same |
| Click-through, full-screen and negative control | PASS, unchanged from P1 | `evidence/p2-clickprobe.txt` |
| Menu bar icon present after launch | FAIL as read by System Events: 15 of 15 launches show no status item | `evidence/p2-launch-before.txt`, `evidence/p2-launch-after.txt` |
| Idle memory under 50 MB (AC7, P3 target) | Not met yet: 80 MB resident, 0.0 % CPU | read with `ps` |

### The missing menu icon

On macOS 27.3 status items are hosted by MenuBarAgent, not drawn by the app. Its log shows Penumbra's status-item scene being created while the menu bar reported 22 trailing items. My working theory is that a full menu bar, next to the notch, leaves no room, so macOS hides the item. I have not confirmed this, because I cannot see the screen, and System Events may simply not expose items hosted this way. P1 saw the icon in most launches; today none.

What changed so it never traps you: every action has a shortcut, Control-Option-Command-0 always undims, and opening Penumbra again (or Control-Option-Command-P) shows a control panel above the shade.

### Bug caught by the new tests

`level` clamped itself inside `didSet`. With `@Published` that re-entered `didSet` forever and crashed. It now clamps once and stops.

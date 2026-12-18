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

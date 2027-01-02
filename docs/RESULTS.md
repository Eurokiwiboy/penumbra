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

## P3 (18 Dec 2026)

G2 (screenshots): Elliott confirmed on 18 Dec that a Cmd-Shift-3 screenshot is not dimmed. Passed.

| Check | Result | Evidence |
| --- | --- | --- |
| Each display keeps its own level, keyed by display UUID, saved across relaunch | PASS. Unit test, plus a live run with the two sliders set to 90 % and 20 %, which gave two different overlay values | `evidence/p3-unit-tests.log`, `evidence/p3-live-tests.txt` |
| A display seen for the first time takes the old single level | PASS (unit test) | same |
| A screen-change notification rebuilds the overlays within 2 s | PASS in a unit test; the test fails when the observer is removed. This simulates the notification and is not a real plug | `evidence/p3-unit-tests.log` |
| Real plug and unplug of a display | Not done in P3, see P7 | |
| All P2 checks after the change | PASS. Live run 11 of 11 checks; shortcuts 28 presses, 0 failures, slowest 80.4 ms | `evidence/p3-live-tests.txt`, `evidence/p3-hotkeys.txt` |
| Memory under 50 MB (AC7) | PASS. Footprint 18 MB, peak 19 MB, read with `footprint`, the measure Activity Monitor shows. RSS is 77 MB because it counts shared system frameworks; the 80 MB in P2 was that RSS figure | `evidence/p3-memory-cpu.txt` |
| Idle CPU under 1 % over 60 s (AC7) | NOT MET. Four 60 s readings gave 0.7, 1.4, 1.9 and 2.5 %. A 3 s sample showed the main thread idle in 2,248 of 2,276 samples and no overlay rebuilds. The Mac was in use during some readings, so the cause is open for P5 | same |

### Menu bar icon

The macOS 27.3 Menu Bar settings pane (its English strings, read from the system on 18 Dec) has an "Allow in the Menu Bar" list with a switch per app, and per-item choices "Always Show in Menu Bar", "When Space Allows" and "Don't Show in Menu Bar". So an item can be hidden by that switch, or dropped when the bar is full. I could not find where the setting is stored, so I cannot read Penumbra's state. Elliott to check in System Settings, Menu Bar.

## P4 (18 Dec 2026)

| Check | Result | Evidence |
| --- | --- | --- |
| `scripts/install.sh` builds and copies to /Applications/Penumbra.app, signature valid | PASS | `evidence/p4-install.txt`, `evidence/p5-install.txt` |
| An existing copy is moved to `build/backup-<date>/`, not deleted | PASS (two backups made) | `build/` (not tracked) |
| `scripts/uninstall.sh`: login item off, app to the Trash, settings deleted | PASS, then reinstalled and settings restored from an export | `evidence/p4-uninstall.txt` |
| Launch at login from /Applications | FAIL on this Mac: "Operation not permitted (status 3)". The same toggle works from `build/`. A disabled login item record pinned to the `build/` path stays after unregistering, and macOS refuses a second copy with the same bundle id. Clearing it needs System Settings, General, Login Items (or `sfltool resetbtm`, which wipes every login item, so not run) | panel text read through System Events |

## P5 verification (18 Dec 2026)

Elliott was using the Mac during this run (a game was frontmost). I stopped the click tests once I saw some probe clicks had landed in his window, and the probe window now floats above other apps so that cannot recur.

| AC | Criterion | Result | Numbers and evidence |
| --- | --- | --- | --- |
| AC1 | 0 to 90 % in 5 % steps, opacity within 1 % | PASS | Unit tests 5 of 5 (`evidence/p5-unit-tests.log`); live 90, 55, 5 % (`evidence/p3-live-tests.txt`) |
| AC2 | Shortcuts react under 100 ms | PASS | 112 presses over 4 runs, 0 failures, slowest 80.4 ms (`evidence/p2-hotkeys-run*.txt`, `evidence/p3-hotkeys.txt`). Not re-run in P5 because it changes the shade while Elliott works; the code paths did not change |
| AC3 | Covers full-screen Safari, full-screen video, every Space, each display, 10 of 10 | PARTLY. Automated: 10 of 10 full-screen trials with both overlays on screen. Elliott: Safari full screen across Spaces, once. Full-screen video: see P7 | `evidence/p5-ac3-ac4-probes.txt` |
| AC4 | Clicks and scrolls reach apps underneath, 20 of 20 | PARTLY. Full screen 10 of 10 click and scroll. Windowed 15 of 20: all 5 misses were with another app's window above the probe, not the shade; control run without Penumbra passed. Negative control blocked 3 of 3 | same |
| AC5 | Own level per display; plug and unplug handled within 2 s, 5 cycles | Per display PASS. Screen-change rebuild PASS in a unit test. Real plug cycles: see P7 | `evidence/p3-unit-tests.log`, `evidence/p3-live-tests.txt` |
| AC6 | Settings survive relaunch and reboot; launch at login works | Relaunch PASS. Reboot: see P7. Login item: failed from /Applications in P4, passes since P6 | `evidence/p2-persist-login.txt` |
| AC7 | Idle CPU under 1 % over 60 s; memory under 50 MB | Memory PASS, 18 MB footprint. CPU FAIL while the mouse moves: 1.3, 1.3 and 1.6 % over three minutes with about 2,200 to 2,800 mouse-moved events a minute (10 s counts summed in sixes; the windows line up with the minutes only roughly) | `evidence/p3-memory-cpu.txt`, `evidence/p5-cpu-minutes.txt`, `evidence/p5-cpu-events.txt` |
| AC8 | `kill -9` restores full brightness, 3 trials | PASS, 3 of 3 in every live run, overlays gone within 0.3 s | `evidence/p3-live-tests.txt` |
| AC9 | Screenshots undimmed or accepted | PASS, Elliott confirmed Cmd-Shift-3 is not dimmed | G2 |
| AC10 | No network connections | PASS. No entitlements, no networking calls in the source, no Network or CFNetwork link | `evidence/p5-ac10-network.txt` |
| AC11 | Clean-room log kept, no other app's code, name or images | PASS. `docs/CLEANROOM.md`; no other dimmer is named in any tracked file | `evidence/p5-ac11-cleanroom.txt` |

### Idle CPU cause

With the overlays on screen, macOS sends Penumbra a mouse-moved event for every pointer movement, even though the windows ignore mouse events. Without the overlays the count is 0. Tried with no change: `acceptsMouseMovedEvents = false`, no content view, `disableCursorRects`, and a non-activating panel. The cost is about 1.5 % of one core while the mouse moves, and near 0 when it is still. Not fixed. Options for later: accept it, or test a CALayer-only overlay in a helper process.

## P6 (18 Dec 2026): the two open faults

### Fault A, launch at login from /Applications: PASS

| Step | Result | Evidence |
| --- | --- | --- |
| `sfltool dumpbtm` (read only) before the run | No record mentioning Penumbra. The stale `build/` record blamed in P4 is gone; I do not know what cleared it | `evidence/p6-login-item.txt` |
| Switch on from /Applications, `--login-item on` (new test hook) | `enabled` (1); BTM record `2.com.ekblabs.penumbra`, URL /Applications/Penumbra.app | same |
| Real path: `open /Applications/Penumbra.app`, panel toggle through System Events | On gave `enabled` (1), off gave `notRegistered` (0). Left off | same |

`build/Penumbra.app` was still present, so moving it (step 2 of the plan) and the unregister retry were not needed. The P4 failure could not be reproduced, so its cause stays unconfirmed. `sfltool resetbtm` was not run and System Settings was not opened.

### Fault B, idle CPU while the mouse moves: NOT FIXED, recommend accepting the cost

`scripts/overlayprobe.swift` builds the overlays exactly as `Shade.makeWindow` does, with one change per variant, and counts the events it receives for 60 s. `scripts/cursorticks.swift` samples the pointer every 50 ms alongside, so runs with different amounts of movement can be compared. The Mac was in use, so the movement is Elliott's own, not a script: I did not post synthetic moves, to keep out of his windows. Alpha 0.05.

| Exp | Variant | Pointer moving (% of samples) | mouseMoved events | Events per moving sample | CPU % | CPU ms per 1,000 events |
| --- | --- | --- | --- | --- | --- | --- |
| E1 | Baseline (copy of Shade) | 10 | 714 | 6.6 | 0.33 | 275 |
| E2 | Overlays ordered out | 38 | 0 | 0 | 0.00 | n/a |
| E3 | NSPanel, `.nonactivatingPanel`, `acceptsMouseMovedEvents = false` | 44 | 2,810 | 5.7 | 1.30 | 278 |
| E4a | Level `.statusBar` | 56 | 3,382 | 5.4 | 1.52 | 269 |
| E4b | Level `.popUpMenu` | 56 | 3,251 | 5.2 | 1.47 | 272 |
| E5a | Plain layer-backed NSView, clear window background | 30 | 1,943 | 5.7 | 0.87 | 268 |
| E5b | `contentView = nil` | 62 | 2,919 | 4.2 | 1.28 | 263 |

Raw lines: `evidence/p6-cpu-experiments.txt`; per-event figures: `evidence/p6-cpu-normalised.txt`.

What this shows: E2 proves the ordered-in overlay is the cause (0 events, 0.00 % CPU). No variant changed the cost. Every ordered-in variant got about 4 to 7 events per moving sample, at 263 to 278 ms of CPU per 1,000 events, so the CPU % follows how much the pointer moved, not the window setup. E5a's 0.87 % is under 1 % only because the pointer moved less in that minute. At the P5 rate of about 2,500 events a minute, every variant costs about 1.1 to 1.2 % even in this bare AppKit probe, so trimming Penumbra's own code cannot reach 1 % either. E4 was not adopted, so I did not run its full-screen check.

Recommendation: accept about 1 to 1.5 % of one core while the pointer moves, and near 0 when it is still. The only window-free route is dimming through the display gamma (`CGSetDisplayTransferByTable`). That is a different design: it also dims the cursor, may clash with Night Shift and HDR, and needs its own checks. So it is not done here.

### Checks after P6

| Check | Result | Evidence |
| --- | --- | --- |
| Unit tests | PASS, 5 of 5 | `evidence/p6-unit-tests.log` |
| Live checks (`scripts/live_test.sh`) | NOT RE-RUN. The only app change is a command-line path that exits before any window exists. The live script sets the shade to 90 % and steals focus, and the Mac was in use | |
| Elliott's settings | Exported before, re-imported after, matched the backup byte for byte (as XML). Penumbra left not running, as found | `build/settings-backup-p6.plist` |

## P7 (20 Dec 2026): Elliott's manual checks and final status

Elliott reported on 20 Dec that the manual checks "all passed". They cover full-screen video with the shade on, five display plug and unplug cycles, settings after a restart, and launch at login. He gave no numbers, timings or evidence files, so the rows below say "reported" and are not measurements.

What I read on the Mac afterwards (20 Dec, about 18:56): the last boot was 19 Dec 15:04, and the saved levels (25 % and 70 %, shade on) match the backup from 18 Dec. Penumbra was not running and its login item read `notFound` (3), so launch at login was not on at that moment. I did not see it working after a restart myself.

| AC | Criterion | Final status | Basis |
| --- | --- | --- | --- |
| AC1 | 0 to 90 % in 5 % steps, opacity within 1 % | PASS | Unit and live tests (P5) |
| AC2 | Shortcuts react under 100 ms | PASS | 112 presses, 0 failures, slowest 80.4 ms (P2, P3) |
| AC3 | Covers full-screen Safari, full-screen video, every Space, each display, 10 of 10 | PASS, part reported | Automated full-screen trials 10 of 10 (P5). Safari across Spaces checked by Elliott (G1). Full-screen video reported by Elliott, number of trials not given |
| AC4 | Clicks and scrolls reach apps underneath, 20 of 20 | PARTLY | Full screen 10 of 10. Windowed 15 of 20: the 5 misses had another app's window above the probe. Not re-run since P5 |
| AC5 | Own level per display; plug and unplug handled within 2 s, 5 cycles | PASS, part reported | Per display and rebuild tested (P3). Real plug cycles reported by Elliott, the 2 s limit was not timed |
| AC6 | Settings survive relaunch and reboot; launch at login works | PASS, part reported | Relaunch tested (P2). Login item switches on and off from /Applications (P6). Reboot and launch at login reported by Elliott |
| AC7 | Idle CPU under 1 % over 60 s; memory under 50 MB | Memory PASS. CPU NOT MET, accepted | 18 MB footprint (P3). About 1 to 1.5 % of one core while the pointer moves (P5, P6). Elliott chose to accept this on 18 Dec |
| AC8 | `kill -9` restores full brightness, 3 trials | PASS | 3 of 3 (P3) |
| AC9 | Screenshots undimmed or accepted | PASS | Elliott confirmed Cmd-Shift-3 is not dimmed (G2) |
| AC10 | No network connections | PASS | `evidence/p5-ac10-network.txt` |
| AC11 | Clean-room log kept, no other app's code, name or images | PASS | `evidence/p5-ac11-cleanroom.txt` |

## P8 (20 Dec 2026): brand icon, menu bar glyph, menu bar visibility

Named P8 because P7 above already holds Elliott's manual checks.

### App icon: PASS

`scripts/build.sh` builds `AppIcon.iconset` from `assets/brand/icon_*.png` (16 to 512 and each @2x, 10 files), runs `iconutil`, puts `AppIcon.icns` in `Contents/Resources` and `scripts/Info.plist` sets `CFBundleIconFile`. This runs on every build.

`qlmanage -t -s 256` hung with no output twice (killed after 120 s and 25 s), so the thumbnail comes from `scripts/iconthumb.swift`, which renders the icon Icon Services gives Finder (`NSWorkspace.icon(forFile:)`).

| Check | Result | Evidence |
| --- | --- | --- |
| Built app's icon vs `assets/brand/icon_256.png`, mean absolute difference per channel | 0.00 of 255 (TextEdit as control: 91.92) | `evidence/p8-icon-thumb.png`, `evidence/p8-icon-compare.txt` |

### Menu bar glyph: built, not seen by eye

`menuBarImage()` loads `glyph_36.png` and `glyph_72.png` from the bundle as one 18 pt template image (`isTemplate = true`), and falls back to the SF Symbol `circle.lefthalf.filled` when the files are missing (as under `swift test`).

### Menu bar visibility: AppKit NSStatusItem kept

Two variants behind one code path, chosen by `PENUMBRA_STATUS_ITEM`: SwiftUI `MenuBarExtra` and an AppKit `NSStatusItem` (fixed length 24, `autosaveName`, popover with the same controls). `scripts/statusitem_trial.sh` launches `build/Penumbra.app` 15 times per variant with a 1 s gap, the shade held off through the argument domain (`-isOn '<false/>'`, nothing written). With `PENUMBRA_TRACE` the app logs, 2 s after launch, every `NSStatusBarWindow` it owns: frame, `isVisible`, `occlusionState` and screen. "Visible" below means at least one such window inside that display's menu bar with `occlusionState` containing `.visible`. `scripts/statusitem_summary.py` counts it.

| Run | Variant | Traced | Visible on SAMSUNG (external) | Visible on built-in |
| --- | --- | --- | --- | --- |
| 1 | MenuBarExtra | 14 of 15 | 14 of 15 | 0 of 15 |
| 1 | NSStatusItem | 15 of 15 | 15 of 15 | 0 of 15 |
| 2 | MenuBarExtra | 15 of 15 | 15 of 15 | 0 of 15 |
| 2 | NSStatusItem | 15 of 15 | 15 of 15 | 0 of 15 |

Run 1 overlapped `swift test`; its one MenuBarExtra miss logged nothing within 2.6 s, so it was a slow launch, not proof of a hidden item. Run 2 had nothing else running. Raw logs: `evidence/p8-statusitem-*.txt`, `evidence/p8-run2/`, summary `evidence/p8-statusitem-summary.txt`.

Correction (21 Dec, after a red team): every "visible" figure in this section is the app's own report about its windows (`isVisible` and `occlusionState`). No person saw the item and no picture was taken, so none of it proves the item could be seen. The window-server probe cannot see the system's own menu bar items either (`evidence/p9-redteam-log.txt`, T1), so finding no Penumbra window there proves nothing. `screencapture` fails on this Mac without Screen Recording permission. The logged x of -1225 is 1225 pt from the Samsung's right edge; why the item sat there is not explained.

Findings (self-reported):
- On the external display both variants were shown every time in run 2. The NSStatusItem sat at the same x (-1225) in all 30 launches; MenuBarExtra's copies moved between launches. NSStatusItem is now the default (30 of 30); `PENUMBRA_STATUS_ITEM=menubarextra` brings back the old one.
- On the built-in display neither variant was ever shown: its copy is parked at y = -39, below the screen. This matches the macOS behaviour of hiding items that do not fit beside the notch. It is not something either variant fixes; the fixes are fewer menu bar items, or the panel (⌃⌥⌘P, or opening the app again).
- The window server's own list (`scripts/windows.swift`) shows no status bar window owned by Penumbra on this macOS (27.3), so the outside check I planned gave nothing. The figures rest on the app's own AppKit view, not a screenshot.

Not tested: clicking the item (no click tests run), so the NSStatusItem popover is untested.

### Checks after P8

| Check | Result | Evidence |
| --- | --- | --- |
| Unit tests | PASS, 5 of 5 | `evidence/p8-unit-tests.log` |
| Elliott's settings | Exported before. The trials added one key (`NSStatusItem VisibleCC Item-0`); I deleted it, and the domain then matched the backup line for line as XML. Penumbra left not running | `build/settings-backup-p8.plist` |
| Installed app | Not touched. Everything ran from `build/` | |

## P9 (21 Dec 2026): fixes from the red team

Red team: `docs/REDTEAM-P8.md` and the read-only checks T1 to T7 (`evidence/p9-redteam-log.txt`). Everything ran from `build/`; `/Applications/Penumbra.app` was not changed in P9. Before each test that could touch the settings I exported them and afterwards compared them, as XML, with the export: identical every time.

### Fix 1, first run and hidden icon (commit 69f57bd): PASS

- First run (no `firstRunDone`, no saved `isOn`): shade off, panel open, until the user switches the shade on. Users with saved settings see no change.
- From 1 s to 8 s after launch the app looks for a status bar window inside a screen's menu bar strip (top 50 pt). If none appears, it opens the panel once. The 8 s window is longer than the 2 s asked for, because P8 showed a slow launch can look like a hidden item.
- Bug found while testing: the panel never appeared when opened at launch. It was ordered in but not drawn, because an `NSPanel` hides when its app is not active and macOS did not activate the app. Fixed with `hidesOnDeactivate = false`.

| Test | Result | Evidence |
| --- | --- | --- |
| Unit tests: first run starts off, ends when switched on; saved settings are not a first run; menu bar strip check (in the strip, parked at y = -39, on screen but not in the strip, covered, no window) | PASS, 10 of 10 tests in the suite | `evidence/p9-unit-tests.log` |
| Live, existing user (only `firstRunDone` removed) | PASS: no first-run panel; overlays follow the saved `isOn` (off at the time, so alpha 0) | `evidence/p9-firstrun-live.txt` |
| Live, new user (`firstRunDone` and `isOn` removed) | PASS: panel on screen (layer 1001, onscreen 1), both overlays alpha 0 | same |
| Live, menu bar item found | PASS: "on screen after 2 s", no panel | `evidence/p9-menubar-fallback-live.txt` |
| Live, item forced hidden (`PENUMBRA_ASSUME_HIDDEN=1`) | PASS with a caveat: panel opened at 8 s. In one of three runs it faded out about 3 s later, cause not found (a person closing it is possible, not checked) | same |

### Fix 2, hang watchdog (commit baaacbd): PASS

A background thread posts a ping to the main queue every 0.5 s. No answer within 5 s: one log line, then `_exit(1)`. It pings instead of reading a main-thread timer, as the brief asked, because App Nap can delay timers and DispatchTime does not count system sleep.

| Test | Result | Evidence |
| --- | --- | --- |
| `PENUMBRA_TEST_HANG=1` (main thread blocked 3 s after launch), 3 runs | PASS: 3 of 3 gone after 9 s, exit status 1, 0 windows left | `evidence/p9-hang-live.txt` |
| Normal launch afterwards | PASS: running at 7 s, 2 overlay windows | same |
| 60 s idle, no false exit | PASS: still running | same |
| CPU, same 60 s side by side | New build 0.37 s CPU; installed build without the watchdog 0.58 s. No sign of extra cost; one minute only | same |

Not fixable inside the app: a process stopped as a whole (SIGSTOP, a debugger). In T5 the overlays stayed while it was stopped. The README now says to run `killall -9 Penumbra` or use Activity Monitor.

### Fix 3, claims (this commit)

README: tested on one Mac only (MacBook Pro M3 Max, macOS 27.3; M5 and other Macs untested), the first-run behaviour, the panel fallback, the notch and full menu bar note, the hang limit. It already said "written from observed behaviour only"; no "reverse engineered" wording was found. P8 above has a correction note.

### AppKit status item trial, re-run once (self-reported)

| Variant | Traced | Visible on SAMSUNG | Visible on built-in |
| --- | --- | --- | --- |
| NSStatusItem | 15 of 15 | 6 of 15 | 0 of 15 |

Worse than P8's 15 of 15. Differences from P8: the installed Penumbra was running alongside (its own item takes a menu bar slot), and the item now sat at x -2096 or -2056 on the Samsung and 1275 on the built-in display, not -1225. Each launch was checked once, at 2.6 s. These are the app's own reports, so they say nothing about what a person sees; the Fix 1 panel covers the hidden case. Raw: `evidence/p9-trial/`.

## P10 (21 Dec 2026): a normal Mac app, a DMG, installed from the DMG

Commits: 3cd8154 (Dock app, panel on launch, 0.2.0), e162291 (`scripts/make_dmg.sh`), and this one (tests and docs).

- `LSUIElement` is now false: Penumbra has a Dock icon and is in Command-Tab. The menu bar icon stays.
- The panel opens on every launch except a login item launch (`keyAELaunchedAsLogInItem` in the open event). Not tested at a real login.
- I paused at 12:47 because OBS and a game were open and the tests open the panel; I went on after Elliott's "Go".

| Test | Result | Evidence |
| --- | --- | --- |
| Unit tests | PASS, 10 of 10 | `evidence/p10-unit-tests.log` |
| 10 launches through LaunchServices (`open -n`), 1 s gap, shade held off | PASS, 10 of 10: activation policy regular (Dock app), panel on screen, overlays alpha 0, no crash report. App's own and window-server reports, not seen by eye | `evidence/p10-launches.txt` |
| Hang (`PENUMBRA_TEST_HANG=1`), 3 runs | PASS: 3 of 3 gone after 9 s, no windows left; normal launch runs | `evidence/p10-hang-live.txt` |
| DMG | PASS: `hdiutil verify` VALID; mounted read-only it holds Penumbra.app and an Applications link; app code hash 1f9bbea4... equals `build/Penumbra.app`. SHA-256 4f3eff08ac67baea3d426b2d5d8d7849254fc2771764ef28d2b636e4ce5e00b2 | `evidence/p10-dmg.txt` |
| Install from the mounted DMG | PASS: old copy moved to `build/backup-20261221-125711-p10/`; installed copy verifies, same code hash, version 0.2.0; opened as pid 56549, regular policy, panel on screen, overlays alpha 0 | `evidence/p10-install.txt` |
| Network, 3 samples 5 s apart | PASS: 0 sockets each | same |
| Elliott's settings | Unchanged (XML diff against the export), shade off at 5 % | same |

Not done: notarisation (needs the paid Apple Developer Program), a real login launch, a person looking at the Dock and menu bar.

## 0.4.0 (Lampdown), 1 January 2027

Build cf6cfec. Clean GitHub Macs: 23 unit tests (the drawing test is skipped there) and `smoke.sh` on macOS 15 (Apple silicon, Intel) and macOS 26, all passed. MacBook Pro M3 Max, macOS 27.3, with a second display LP-Y9:

| Check | Result |
| --- | --- |
| Shade over another app's full-screen Space (Chrome on LP-Y9) | Pass. Failed in the first 0.4.0 build (ccf496d), fixed in cf6cfec |
| Panel while that Space shows | Pass, opens on the built-in display |
| Settings carried over from Penumbra 0.3.0 | Pass (ccf496d) |
| Fade on and off | 0.23 s and 0.22 s, no steps back |
| Schedule | On and off about 1.5 s after the minute |
| Names and values for VoiceOver, read through the accessibility interface | Pass. VoiceOver itself not run |
| Main-thread freeze | 3 of 3 (ccf496d), 1 of 1 (cf6cfec) |
| Network, idle CPU | No sockets, 0.01 s CPU in 30 s (ccf496d) |
| Look and colours by eye, flash on Space change, macOS 14, M5 | Not tested |

## 0.4.1, shade colours (2 Jan 2027)

Elliott reported that Neutral, Warm and Amber looked the same. Two causes: the old tints were almost black, and the only connected screen was saved at 0 %, where no colour can show. The 0.4.0 test had checked the setting, not the screen.

White and black areas measured from a real screenshot on a clean macOS 26 Mac, at 30 %:

| Colour | Old, white | New, white | New, black |
| --- | --- | --- | --- |
| Neutral | 191, 191, 191 | 191, 191, 191 | 0, 0, 0 |
| Warm | 198, 194, 191 | 192, 183, 173 | 28, 13, 0 |
| Amber | 204, 197, 191 | 193, 174, 154 | 57, 30, 0 |

Known limit: a window can cover the screen but not filter it, so Warm and Amber make black areas glow faintly.

Correction (0.5.0): a window can filter the screen after all, so this limit is gone. See below.

## 0.5.0, true Red and the late-night switch (2 Jan 2027)

Warm, Amber and Red now multiply the picture behind the window (`CALayer.compositingFilter`). Apple documents the property, not its effect on other windows, so `PixelTests` measures it on every macOS version we can get.

White, green, blue and black areas from a real screenshot on a clean macOS 27 Mac, at 30 %, in the screen's own numbers:

| Colour | White | Green | Blue | Black |
| --- | --- | --- | --- | --- |
| Neutral | 178, 178, 178 | 0, 178, 0 | 0, 0, 178 | 0, 0, 0 |
| Warm | 178, 149, 114 | 0, 149, 0 | 0, 0, 114 | 0, 0, 0 |
| Amber | 178, 103, 39 | 0, 103, 0 | 0, 0, 39 | 0, 0, 0 |
| Red | 178, 0, 0 | 105, 0, 0 | 20, 0, 0 | 0, 0, 0 |

Found on the way: on macOS 15 a still window with filters shows solid colour after every second change. Two runs failed on it (b5a276a, e8b235e). A window that keeps drawing does not do it, so there an invisible animation runs while a colour is on. macOS 26 and 27 do not need it.

MacBook Pro M3 Max, macOS 27.3, e8b235e, WindowServer processor time over 10 s per state (one run, other work on the Mac not controlled): no Lampdown 38.2 %, off 30.2 %, Neutral 31.4 % and 33.3 %, Red 29.4 % and 30.6 %. Red costs no more than Neutral. Graphics load and battery were not measured.

Installed on the same Mac from 9fb66e2 (build 7): settings carried over unchanged, no shade window while off, `kill -9` in Red clears the screen, the watchdog ends a frozen app in Red. Red by eye on the built-in screen: waiting for Elliott.

Clean Macs, 9fb66e2: all jobs passed on macOS 15 (Apple silicon, Intel) and 26; pixels also on macOS 15 and 27.

## 0.6.0, one colour slider (2 Jan 2027)

Commit b412d1c, build 8. 41 tests, 2 skipped per run, 0 failed. Pixels measured on clean macOS 15 and 27 Macs, `smoke.sh` on macOS 15 (Apple silicon, Intel) and 26, all passed. White areas at 30 %, in the screen's own numbers:

| Colour | White |
| --- | --- |
| Neutral | 178, 178, 178 |
| halfway | 178, 164, 146 |
| Warm | 178, 149, 114 |
| halfway | 178, 126, 77 |
| Amber | 178, 103, 39 |
| halfway | 178, 52, 20 |
| Red | 178, 0, 0 |

Black stayed 0, 0, 0 throughout. Installed on the MacBook Pro M3 Max, settings unchanged. Click test on the same Mac (test build, its own settings, 2 Jan 2027, about 09:25 UTC): one step up gives 5 and switches the shade on; Warm, Amber, Red and Neutral give 20, 40, 60 and 0; a real mouse drag to the far right gives 60; Control-Option-Command-0 removes the shade window. All passed. Not done: setting the slider to the middle, because macOS refused the accessibility call. What VoiceOver says was not checked.

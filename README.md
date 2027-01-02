# Lampdown

A small macOS app that dims each display with a click-through overlay window. Called Penumbra up to 0.3.0; settings carry over on first launch. Personal use. No network code, no gamma tables, no system settings changed.

## Install

Needs Xcode (tested with Xcode 27.3, Swift 6.4, macOS 27.3 on a MacBook Pro M3 Max). Used by hand on that one Mac only. The DMG also passes automated tests on macOS 15 (Apple silicon and Intel) and macOS 26. M5 models and macOS 14 are untested.

```bash
./scripts/install.sh
open /Applications/Lampdown.app
```

`install.sh` builds the app and copies it to /Applications/Lampdown.app. An older copy there is moved to `build/backup-<date>/`, never deleted. Launch at login stays off until you switch it on in Settings.

For a development run without installing: `./scripts/build.sh && open build/Lampdown.app`.

### Installer (DMG)

`./scripts/make_dmg.sh` builds `build/Lampdown-<version>.dmg` (Lampdown.app, an Applications shortcut and a short read-me; Apple silicon and Intel) with `hdiutil` only, and prints its SHA-256. Drag Lampdown to Applications.

The app is ad hoc signed and not notarised. On this Mac it opens normally. On any other Mac, macOS blocks it the first time; the owner has to choose Open Anyway in System Settings, Privacy & Security.

`.github/workflows/dmg.yml` builds the same DMG on a clean GitHub Mac and runs `scripts/smoke.sh` on it (macOS 15 on Apple silicon and Intel, macOS 26): install, first run, 60 % dimming, no network, hang test. Never run `smoke.sh` on a Mac you use.

## Uninstall

```bash
./scripts/uninstall.sh
```

It switches launch at login off, moves /Applications/Lampdown.app to the Trash and deletes the settings (`defaults delete com.ekblabs.lampdown`). Add `--keep-settings` to keep them.

The build is ad-hoc signed ("Sign to Run Locally"), bundle id `com.ekblabs.lampdown`, minimum macOS 14, with a Dock icon (since 0.2.0) and a menu bar icon.

## Shortcuts

Control-Option-Command plus:

| Key | Action |
| --- | --- |
| Down | Dim 5 % more |
| Up | Brighten 5 % |
| S | Shade on or off |
| 0 | Shade off and level to 0 (panic) |
| P | Show the control panel |

The control panel opens on every launch except a launch at login, and when you click the Dock icon or open the app again. Quit with Command-Q, the panel, or the Dock menu. The first time Lampdown runs, it opens the panel with the shade off; nothing dims until you switch it on or move a slider. Level and on/off are remembered. The gear in the panel (or Command-comma) opens Settings: a daily schedule and Open at login. 

## Colours

One slider goes from Neutral to Red, with less green and blue light the further it goes. Warm, Amber and Red sit on the way; click a name to jump to it. Picking a colour switches the shade on, and it shows at 0 % dimming too. Black stays black. Red leaves no green or blue in the picture and turns coloured text into shades of red, so it stays readable. Pure blue text is the darkest.

Red is for comfort in a dark room. Lampdown makes no claim that it improves sleep. Red on black has less contrast than white on black, status colours look alike, and people with red colour blindness may not be able to read it. Amber is the better choice then.

## Late nights and quiet apps

Settings can switch the shade on and off by time, and turn it Red later in the night. The morning brings the evening's colour back. Changes made by the clock fade over 30 seconds.

The shade leaves every screen while an app on the "Pause in these apps" list is in front. App Store is on the list from the start, because macOS can hide its purchase button under a shade. If a button is missing in another app, switch the shade off with Control-Option-Command-S; that takes its window off the screen.

## If the screen stays dark

Press Control-Option-Command-0. The overlay only exists while the process runs, so Quit, or `killall Lampdown`, also restores the screen.

If Lampdown hangs (its main thread stops answering for 5 s), a watchdog ends the process and the screen comes back by itself within about 6 s.

The watchdog cannot help if the whole process is stopped, for example by a debugger or `kill -STOP`: then nothing in it runs and the dimming stays. Run `killall -9 Lampdown` in Terminal, or open Activity Monitor, select Lampdown and Force Quit.

## Known limits

- Launch at login is tied to the first copy that switched it on. If Settings says "Operation not permitted (status 3)", remove the old Lampdown entry in System Settings, General, Login Items, then switch it on again from the copy you use.

- The cursor is not dimmed or coloured (an overlay window cannot cover it). Its colour can be changed in System Settings, Accessibility, Display, Pointer.
- The colours use a macOS behaviour that Apple does not document. Neutral does not. If a future macOS shows a solid colour instead, press Control-Option-Command-0 and use Neutral.
- On macOS 14 and 15 a colour keeps the screen redrawing, because a still filter goes wrong there. Expect some extra battery use. macOS 14 is untested.
- Sidecar, AirPlay and DisplayLink screens are untested.
- The menu bar icon may be hidden, most often on a laptop display, where the notch leaves less room: macOS drops items when the bar is full. On macOS 14 to 26, if the icon is in no menu bar 8 s after launch, Lampdown opens the panel once by itself. The panel is always Control-Option-Command-P, or open the app again.
- Details on the hidden icon: On macOS 27 check System Settings, Menu Bar: the "Allow in the Menu Bar" list must have Lampdown switched on, and items set to "When Space Allows" drop out when the bar is full, which happens sooner next to the notch. Fewer menu bar items, or Command-dragging Lampdown's icon to the right, gives it room. Otherwise use the shortcuts, or open the app again for the panel.
- Each display has its own level, saved by display. The shortcuts move every display together.
- See `docs/RESULTS.md` for what has been tested and how.

## Clean room

Written from observed behaviour only. See `docs/CLEANROOM.md`.

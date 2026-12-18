# Penumbra

A small macOS menu bar app that dims each display with a black, click-through overlay window. Personal use. No network code, no gamma tables, no system settings changed.

## Build and run

Needs Xcode (tested with Xcode 27.3, Swift 6.4, macOS 27.3 on a MacBook Pro M3 Max).

```bash
./scripts/build.sh
open build/Penumbra.app
```

The build is ad-hoc signed ("Sign to Run Locally"), bundle id `com.ekblabs.penumbra`, minimum macOS 14, no Dock icon (`LSUIElement`).

## Shortcuts

Control-Option-Command plus:

| Key | Action |
| --- | --- |
| Down | Dim 5 % more |
| Up | Brighten 5 % |
| S | Shade on or off |
| 0 | Level to 0 (panic) |
| P | Show the control panel |

Opening Penumbra again while it runs also shows the control panel. Level and on/off are remembered. Launch at login is a toggle in the panel.

## If the screen stays dark

Press Control-Option-Command-0. The overlay only exists while the process runs, so Quit, or `killall Penumbra`, also restores the screen.

## Known limits

- The cursor is not dimmed (an overlay window cannot cover it).
- The menu bar icon may be hidden. On macOS 27 check System Settings, Menu Bar: the "Allow in the Menu Bar" list must have Penumbra switched on, and items set to "When Space Allows" drop out when the bar is full, which happens sooner next to the notch. Fewer menu bar items, or Command-dragging Penumbra's icon to the right, gives it room. Otherwise use the shortcuts, or open the app again for the panel.
- Each display has its own level, saved by display. The shortcuts move every display together.
- See `docs/RESULTS.md` for what has been tested and how.

## Clean room

Written from observed behaviour only. See `docs/CLEANROOM.md`.

# Penumbra

A small macOS menu bar app that dims each display with a black, click-through overlay window. Personal use. No network code, no gamma tables, no system settings changed.

## Build and run

Needs Xcode (tested with Xcode 27.3, Swift 6.4, macOS 27.3 on a MacBook Pro M3 Max).

```bash
./scripts/build.sh
open build/Penumbra.app
```

The build is ad-hoc signed ("Sign to Run Locally"), bundle id `com.ekblabs.penumbra`, minimum macOS 14, no Dock icon (`LSUIElement`).

## If the screen stays dark

The overlay only exists while the process runs. Choose Quit from the menu bar icon, or run `killall Penumbra`.

## Known limits

- The cursor is not dimmed (an overlay window cannot cover it).
- See `docs/RESULTS.md` for what has been tested and how.

## Clean room

Written from observed behaviour only. See `docs/CLEANROOM.md`.

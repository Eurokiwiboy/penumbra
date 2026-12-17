# Clean-room record

Penumbra is a fresh implementation of a common idea: a software screen dimmer. It was written from a behaviour spec, not from another app's code.

## Sources used for the spec

- The public Mac App Store listing of an existing dimmer (description, version history and user reviews), read on 17 Dec 2026.
- The public AlternativeTo listing of similar apps.
- Apple's public AppKit documentation for `NSWindow`, `NSScreen` and `MenuBarExtra`.

## What was not done

- No binary of any other app was opened, disassembled, decompiled, traced or inspected.
- No other app's name, icon, text, images or resources were copied.
- No other app's code, open source or closed, was copied.

## Behaviour spec (what the app should do)

1. A menu bar icon, no Dock icon.
2. A dimming level from 0 to 90 % in 5 % steps.
3. An on or off toggle for the shade.
4. The shade covers every display, full-screen apps and every Space.
5. Clicks and scrolls pass through the shade to the apps underneath.
6. Quitting or a crash restores full brightness at once.
7. Later phases: global shortcuts, remembered settings, launch at login, a level per display, screenshots without the shade where macOS allows it.

Gaps noted in public reviews of existing dimmers, treated as goals or known limits: the cursor is not dimmed; screenshots come out dimmed; no per-display level.

// Presses Control-Option-Command-0 with a real key event. Needs the Accessibility permission, which GitHub's Macs have.
import CoreGraphics
import Foundation
for down in [true, false] {
    let e = CGEvent(keyboardEventSource: nil, virtualKey: 0x1D, keyDown: down)!
    e.flags = [.maskControl, .maskAlternate, .maskCommand]
    e.post(tap: .cghidEventTap)
}
usleep(200_000)

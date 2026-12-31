// Click-through probe. Opens its own window, optionally goes full screen, posts a real
// mouse click at the window centre and reports whether the window received it, plus
// which Lampdown overlays are on screen at that moment.
// Usage: swift scripts/clickprobe.swift [--fullscreen] [--blocker]
//   --blocker puts a mouse-catching window above the probe: the click must NOT arrive.
//   It proves the probe can fail.
import AppKit

let args = CommandLine.arguments
let fullscreen = args.contains("--fullscreen"), blocker = args.contains("--blocker")

final class ProbeView: NSView {
    var hits = 0, scrolls = 0
    override func mouseDown(with event: NSEvent) { hits += 1 }
    override func scrollWheel(with event: NSEvent) { scrolls += 1 }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

func lampdownOverlays() -> [String] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.filter { ($0[kCGWindowOwnerName as String] as? String) == "Lampdown" && ($0[kCGWindowLayer as String] as? Int) == 1000 }
        .map { "alpha=\($0[kCGWindowAlpha as String] ?? "?")" }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let screen = NSScreen.main!
let rect = NSRect(x: screen.frame.midX - 200, y: screen.frame.midY - 150, width: 400, height: 300)
let win = NSWindow(contentRect: rect, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
win.collectionBehavior = [.fullScreenPrimary]
win.level = .floating   // above other apps' windows, still below the shade (screenSaver), so a stray click never lands in another app
let view = ProbeView(frame: NSRect(origin: .zero, size: rect.size))
win.contentView = view
win.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
var block: NSWindow?
if blocker {
    block = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
    block!.level = .screenSaver; block!.alphaValue = 0.05; block!.backgroundColor = .red
    block!.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    block!.orderFrontRegardless()
}
if fullscreen { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { win.toggleFullScreen(nil) } }

DispatchQueue.main.asyncAfter(deadline: .now() + (fullscreen ? 3 : 1)) {
    let f = win.frame
    let primaryH = NSScreen.screens[0].frame.height
    let p = CGPoint(x: f.midX, y: primaryH - f.midY)   // Quartz coords, origin top-left
    let saved = CGEvent(source: nil)?.location
    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
    }
    if let sc = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -3, wheel2: 0, wheel3: 0) {
        sc.location = p   // aim the scroll at the probe window, not wherever the pointer drifted
        sc.post(tap: .cghidEventTap)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
        if let s = saved { CGWarpMouseCursorPosition(s) }
        let overlays = lampdownOverlays()
        print("fullscreen=\(fullscreen) blocker=\(blocker) probeFullScreen=\(win.styleMask.contains(.fullScreen)) clickReceived=\(view.hits > 0) scrollReceived=\(view.scrolls > 0) lampdownOverlaysOnScreen=\(overlays.count) \(overlays)")
        if fullscreen { win.toggleFullScreen(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + (fullscreen ? 1.5 : 0)) { exit(0) }
    }
}
app.run()

// Idle-CPU probe for fault B. Builds overlays like Shade.makeWindow, with one change per variant,
// counts the events the process receives for SECONDS, and prints its own CPU time.
// Usage: swift scripts/overlayprobe.swift VARIANT [SECONDS] [ALPHA]
//   base       copy of Shade.makeWindow (.screenSaver, default content view)
//   out        same windows, ordered out
//   panel      NSPanel, .nonactivatingPanel, acceptsMouseMovedEvents = false
//   statusbar  level .statusBar        popup  level .popUpMenu
//   layer      plain layer-backed NSView, window background clear
//   nocontent  contentView = nil
// Pair it with scripts/cursorticks.swift to know how much the pointer moved meanwhile.
import AppKit

let args = CommandLine.arguments
let variant = args.count > 1 ? args[1] : "base"
let seconds = args.count > 2 ? Double(args[2])! : 60
let alpha = args.count > 3 ? Double(args[3])! : 0.05

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

func make(_ screen: NSScreen) -> NSWindow {
    let w: NSWindow
    if variant == "panel" {
        let p = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.becomesKeyOnlyIfNeeded = true
        w = p
    } else {
        w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
    }
    w.isOpaque = false
    w.backgroundColor = .black
    w.ignoresMouseEvents = true
    w.hasShadow = false
    w.isReleasedWhenClosed = false
    w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    w.level = variant == "statusbar" ? .statusBar : variant == "popup" ? .popUpMenu : .screenSaver
    w.sharingType = .none
    if variant == "panel" { w.acceptsMouseMovedEvents = false }
    if variant == "layer" {
        let v = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.black.cgColor
        w.backgroundColor = .clear
        w.contentView = v
    }
    if variant == "nocontent" { w.contentView = nil }
    w.setFrame(screen.frame, display: false)
    w.alphaValue = alpha
    return w
}

let windows = NSScreen.screens.map(make)
if variant != "out" { windows.forEach { $0.orderFrontRegardless() } }

var counts: [UInt: Int] = [:]
_ = NSEvent.addLocalMonitorForEvents(matching: .any) { e in counts[e.type.rawValue, default: 0] += 1; return e }

func cpu() -> Double {
    var u = rusage(); getrusage(RUSAGE_SELF, &u)
    return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
}
var cpu0 = 0.0
// Start the clock after 2 s so window setup is not counted.
DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    counts = [:]; cpu0 = cpu()
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
        let c = cpu() - cpu0
        let layers = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [])
            .filter { ($0[kCGWindowOwnerPID as String] as? Int32) == getpid() }.map { "\($0[kCGWindowLayer as String] ?? "?")" }
        print(String(format: "variant=%@ seconds=%.0f cpu_s=%.3f cpu_pct=%.2f mouseMoved=%d other=%@ onscreen_layers=%@",
                     variant, seconds, c, c / seconds * 100, counts[5] ?? 0, "\(counts.filter { $0.key != 5 })", "\(layers)"))
        exit(0)
    }
}
app.run()

import AppKit
import Metal
import QuartzCore

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
setvbuf(stdout, nil, _IONBF, 0)
let screen = NSScreen.screens[0], f = screen.frame
let strips: [(String, NSColor)] = [("white", .white), ("grey", NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)), ("black", .black),
    ("red", NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)), ("green", NSColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)), ("blue", NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))]
var keep: [NSWindow] = []
for (i, s) in strips.enumerated() {
    let w = NSWindow(contentRect: NSRect(x: f.minX + CGFloat(i) * f.width / 6, y: f.minY, width: f.width / 6, height: f.height), styleMask: .borderless, backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false; w.backgroundColor = s.1; w.level = NSWindow.Level(rawValue: 999); w.orderFrontRegardless(); keep.append(w)
}
func wait(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
func shoot(_ name: String) {
    let url = URL(fileURLWithPath: "/tmp/s.png"); try? FileManager.default.removeItem(at: url)
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-m", url.path]
    try! p.run(); p.waitUntilExit()
    guard let d = try? Data(contentsOf: url), let rep = NSBitmapImageRep(data: d) else { print(name, "no screenshot"); return }
    var out = name.padding(toLength: 34, withPad: " ", startingAt: 0)
    for (i, s) in strips.enumerated() {
        let c = rep.colorAt(x: Int((Double(i) + 0.5) * Double(rep.pixelsWide) / 6), y: rep.pixelsHigh / 2)!.usingColorSpace(.sRGB)!
        out += " \(s.0)(\(Int(c.redComponent*255+0.5)),\(Int(c.greenComponent*255+0.5)),\(Int(c.blueComponent*255+0.5)))"
    }
    print(out)
}
func panel(_ level: Int = 1000) -> NSPanel {
    let w = NSPanel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false
    w.ignoresMouseEvents = true; w.level = NSWindow.Level(rawValue: level); w.sharingType = .readOnly
    w.contentView!.wantsLayer = true
    return w
}
func cg(_ r: Double, _ g: Double, _ b: Double) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
func fill(_ c: CGColor, _ filter: Any?) -> CALayer { let l = CALayer(); l.frame = CGRect(origin: .zero, size: f.size); l.backgroundColor = c; l.compositingFilter = filter; return l }
func run(_ name: String, _ ws: [NSWindow]) { ws.forEach { $0.orderFrontRegardless() }; wait(1); shoot(name); ws.forEach { $0.orderOut(nil) }; wait(0.3) }

wait(1); shoot("nothing")
for n in ["multiplyBlendMode", "multiply"] {
    let a = panel(); a.contentView!.layer!.backgroundColor = cg(1, 0, 0); a.contentView!.layer!.compositingFilter = n; run("A root layer \(n)", [a])
    let b = panel(); b.contentView!.layer!.addSublayer(fill(cg(1, 0, 0), n)); run("B sublayer \(n)", [b])
    let h = panel(); let v = NSView(frame: CGRect(origin: .zero, size: f.size)); v.layer = fill(cg(1, 0, 0), n); v.wantsLayer = true; h.contentView = v; run("H hosted layer \(n)", [h])
    if let dev = MTLCreateSystemDefaultDevice() {
        let c = panel(); let m = CAMetalLayer(); m.device = dev; m.frame = CGRect(origin: .zero, size: f.size); m.drawableSize = CGSize(width: 64, height: 64); m.isOpaque = false; m.compositingFilter = n
        let v = NSView(frame: m.frame); v.layer = m; v.wantsLayer = true; c.contentView = v; c.orderFrontRegardless(); wait(0.2)
        m.drawableSize = CGSize(width: 64, height: 64)
        if let d = m.nextDrawable(), let q = dev.makeCommandQueue(), let cb = q.makeCommandBuffer() {
            let rp = MTLRenderPassDescriptor(); rp.colorAttachments[0].texture = d.texture; rp.colorAttachments[0].loadAction = .clear; rp.colorAttachments[0].storeAction = .store; rp.colorAttachments[0].clearColor = MTLClearColor(red: 1, green: 0, blue: 0, alpha: 1)
            cb.makeRenderCommandEncoder(descriptor: rp)!.endEncoding(); cb.present(d); cb.commit()
        } else { print("no drawable") }
        run("C metal \(n)", [c])
    } else { print("no metal device") }
}
func one(_ c: CGColor, _ n: String, _ level: Int = 1000) -> NSPanel { let p = panel(level); p.contentView!.layer!.addSublayer(fill(c, n)); return p }
run("multiply grey 0.5", [one(cg(0.5, 0.5, 0.5), "multiplyBlendMode")])
run("multiply 1,0.25,0", [one(cg(1, 0.25, 0), "multiplyBlendMode")])
run("saturation alone", [one(cg(0.5, 0.5, 0.5), "saturationBlendMode")])
run("color alone", [one(cg(0.5, 0.5, 0.5), "colorBlendMode")])
run("saturation window + multiply window", [one(cg(0.5, 0.5, 0.5), "saturationBlendMode", 1000), one(cg(1, 0, 0), "multiplyBlendMode", 1001)])
let two = panel(); two.contentView!.layer!.addSublayer(fill(cg(0.5, 0.5, 0.5), "saturationBlendMode")); two.contentView!.layer!.addSublayer(fill(cg(1, 0, 0), "multiplyBlendMode")); run("both in one window", [two])
// Private route, for comparison only.
if let BL = NSClassFromString("CABackdropLayer") as? CALayer.Type, let CF = NSClassFromString("CAFilter") as? NSObject.Type,
   let flt = CF.perform(NSSelectorFromString("filterWithType:"), with: "colorMatrix")?.takeUnretainedValue() as? NSObject {
    var m: [Float] = [0.2126, 0.7152, 0.0722, 0, 0,  0, 0, 0, 0, 0,  0, 0, 0, 0, 0,  0, 0, 0, 1, 0]
    flt.setValue(NSValue(bytes: &m, objCType: "{CAColorMatrix=ffffffffffffffffffff}"), forKey: "inputColorMatrix")
    let l = BL.init(); l.frame = CGRect(origin: .zero, size: f.size); l.setValue(true, forKey: "windowServerAware"); l.filters = [flt]
    let p = panel(); p.contentView!.layer!.addSublayer(l); run("private backdrop colorMatrix", [p])
}
wait(0.5); shoot("nothing after")

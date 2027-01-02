import AppKit
let app = NSApplication.shared; app.setActivationPolicy(.accessory); setvbuf(stdout, nil, _IONBF, 0)
let f = NSScreen.screens[0].frame
var keep: [NSWindow] = []
for (i, c) in [NSColor.white, .black, NSColor(deviceRed: 0, green: 1, blue: 0, alpha: 1)].enumerated() {
    let w = NSWindow(contentRect: NSRect(x: f.minX + CGFloat(i) * f.width / 3, y: f.minY, width: f.width / 3, height: f.height), styleMask: .borderless, backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false; w.backgroundColor = c; w.level = NSWindow.Level(rawValue: 999); w.orderFrontRegardless(); keep.append(w)
}
func wait(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
func shoot(_ expect: [Int]) -> String {
    let url = URL(fileURLWithPath: "/tmp/s.png"); try? FileManager.default.removeItem(at: url)
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-m", url.path]; try! p.run(); p.waitUntilExit()
    let rep = NSBitmapImageRep(data: try! Data(contentsOf: url))!
    var v: [[Int]] = []
    for i in 0..<3 { var c = [Int](repeating: 0, count: 5); rep.getPixel(&c, atX: Int((Double(i) + 0.5) * Double(rep.pixelsWide) / 3), y: rep.pixelsHigh / 2); v.append(Array(c.prefix(3))) }
    let ok = zip(v[0], expect).allSatisfy { abs($0 - $1) <= 2 } && v[1].max()! <= 1
    return ok ? "ok" : "BAD w\(v[0]) k\(v[1]) g\(v[2])"
}
struct V { var name = ""; var alpha = 1.0; var inset = 0.0; var alwaysOn = false; var winAlpha = 1.0; var bg = false; var darkFirst = false; var split = false; var layerOpacity: Float = 1; var nudge = false }
func run(_ v: V) {
    func win() -> NSPanel {
        let w = NSPanel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.isOpaque = false; w.hasShadow = false; w.ignoresMouseEvents = true
        w.backgroundColor = v.bg ? NSColor(white: 0, alpha: 0.002) : .clear; w.alphaValue = v.winAlpha
        w.level = .screenSaver; w.sharingType = .readOnly; w.contentView!.wantsLayer = true; return w
    }
    let w = win(), root = w.contentView!.layer!
    func layer(_ r: Double, _ g: Double, _ b: Double, _ a: Double, _ flt: String?) -> CALayer {
        let l = CALayer(); l.backgroundColor = CGColor(srgbRed: r, green: g, blue: b, alpha: a); l.compositingFilter = flt
        l.frame = CGRect(origin: .zero, size: f.size).insetBy(dx: v.inset, dy: v.inset); return l }
    let grey = layer(0.5, 0.5, 0.5, v.alpha, "saturationBlendMode"), colour = layer(1, 1, 1, v.alpha, "multiplyBlendMode"), dark = layer(0, 0, 0, 1, nil)
    for l in v.darkFirst ? [dark, grey, colour] : [grey, colour, dark] { root.addSublayer(l) }
    grey.opacity = 0; grey.isHidden = !v.alwaysOn; colour.isHidden = !v.alwaysOn; dark.opacity = 0
    func set(_ g: Double, _ b: Double, _ level: Double) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let red = g == 0, plain = g == 1
        if !v.alwaysOn { grey.isHidden = plain; colour.isHidden = plain }
        grey.opacity = red ? v.layerOpacity : 0; colour.opacity = v.layerOpacity
        colour.backgroundColor = CGColor(srgbRed: 1, green: g, blue: b, alpha: v.alpha); dark.opacity = Float(level)
        CATransaction.commit()
    }
    var out = v.name.padding(toLength: 30, withPad: " ", startingAt: 0)
    w.orderFrontRegardless()
    for (n, g, b, l) in [("neutral.3", 1, 1, 0.3), ("warm.3", 0.84, 0.64, 0.3), ("amber.3", 0.58, 0.22, 0.3), ("red.3", 0, 0, 0.3), ("red0", 0, 0, 0), ("neutral0", 1, 1, 0), ("warm0", 0.84, 0.64, 0), ("red.9", 0, 0, 0.9)] as [(String, Double, Double, Double)] {
        set(g, b, l); if v.nudge { w.setFrame(f.insetBy(dx: -1, dy: -1), display: true); w.setFrame(f, display: true) }
        wait(0.45)
        out += " \(n):" + shoot([255 * (1 - l), 255 * (1 - l) * g, 255 * (1 - l) * b].map { Int($0.rounded()) })
    }
    print(out); w.orderOut(nil); wait(0.2)
}
wait(0.5)
run(V(name: "as it is"))
run(V(name: "colour alpha 0.996", alpha: 0.996))
run(V(name: "layer opacity 0.996", layerOpacity: 0.996))
run(V(name: "never hidden", alwaysOn: true))
run(V(name: "inset 1 point", inset: 1))
run(V(name: "window alpha 0.999", winAlpha: 0.999))
run(V(name: "window background 0.002", bg: true))
run(V(name: "dark layer first", darkFirst: true))
run(V(name: "larger than window", inset: -2))

import AppKit

/// The colour of the shade, from Neutral to Red in 60 small steps. The colours filter the screen: they take green and blue
/// out of the picture itself, so black stays black. They are for comfort in a dark room; Lampdown makes no claim about sleep.
struct Tint: Hashable {
    static let last = 60
    static let neutral = Tint(step: 0), warm = Tint(step: 20), amber = Tint(step: 40), red = Tint(step: 60)
    /// The named colours, and how much green and blue each leaves, as parts of 1. Red light is left alone.
    static let stops: [(tint: Tint, name: String, green: Double, blue: Double)] =
        [(neutral, "Neutral", 1, 1), (warm, "Warm", 0.84, 0.64), (amber, "Amber", 0.58, 0.22), (red, "Red", 0, 0)]

    let step: Int
    init(step: Int) { self.step = min(max(step, 0), Self.last) }

    /// From the slider, 0 to 1. Close to a named colour it lands on it, so true Red and the others are easy to hit.
    init(slider v: Double) {
        let t = Tint(step: v.isFinite ? Int((v * Double(Self.last)).rounded()) : 0)
        self = Self.stops.first { abs($0.tint.step - t.step) <= 2 }?.tint ?? t
    }

    /// What was saved: a step since 0.6, a name before that.
    init?(saved: Any?) {
        if let n = saved as? Int { self.init(step: n) }
        else if let s = saved as? String, let stop = Self.stops.first(where: { $0.name.lowercased() == s }) { self = stop.tint }
        else { return nil }
    }

    /// Past Amber, where text loses so much contrast that controls can be hard to find.
    var isDeep: Bool { step > Self.amber.step }
    var slider: Double { Double(step) / Double(Self.last) }
    private var place: (from: Int, part: Double) {
        let i = min(step / 20, 2)
        return (i, Double(step - i * 20) / 20)
    }
    var name: String {
        let (i, part) = place
        return part == 0 ? Self.stops[i].name : part == 1 ? Self.stops[i + 1].name : "\(Self.stops[i].name) to \(Self.stops[i + 1].name)"
    }
    var left: (green: Double, blue: Double) {
        let (i, part) = place, a = Self.stops[i], b = Self.stops[i + 1]
        return (a.green + (b.green - a.green) * part, a.blue + (b.blue - a.blue) * part)
    }
    /// How far colours are turned to shades of grey first, so green and blue text stays readable. Starts after Amber.
    var grey: Double { max(0, Double(step - 40) / 20) }
}

/// The click-through window over one display. It dims with a black layer and colours with two filter layers.
/// The filters use `compositingFilter`, which the window server also applies to what is behind the window. Apple does not
/// document that, so Neutral keeps them hidden: plain dimming works even if a future macOS ignores them.
final class ShadeWindow: NSPanel {
    let grey = CALayer()    // from Amber to Red: turns colours into shades of grey first
    let colour = CALayer()  // multiplies the picture by the tint
    let dark = CALayer()    // the dimming
    private var change = 0
    private var goal = ""

    init(screen: NSScreen) {
        // A non-activating panel: an ordinary window of an app with a Dock icon stays out of other apps' full-screen Spaces.
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        ignoresMouseEvents = true
        hasShadow = false
        isReleasedWhenClosed = false
        canHide = false  // Hide Others in another app must not take the shade away and bring it back later
        collectionBehavior = Shade.everywhere.union([.stationary, .ignoresCycle])
        level = .screenSaver
        sharingType = TestHooks.value("CAPTURE") == nil ? .none : .readOnly  // screenshots stay clear
        grey.backgroundColor = CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        grey.compositingFilter = "saturationBlendMode"
        grey.opacity = 0
        colour.backgroundColor = Self.cgColor(.neutral)
        colour.compositingFilter = "multiplyBlendMode"
        dark.backgroundColor = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        dark.opacity = 0
        contentView?.wantsLayer = true
        for l in [grey, colour, dark] { contentView?.layer?.addSublayer(l) }
        grey.isHidden = true
        colour.isHidden = true
        fit(to: screen.frame)
    }

    static func cgColor(_ t: Tint) -> CGColor { CGColor(srgbRed: 1, green: t.left.green, blue: t.left.blue, alpha: 1) }

    func fit(to frame: NSRect) {
        if self.frame != frame { setFrame(frame, display: true) }
        still { for l in [grey, colour, dark] { l.frame = CGRect(origin: .zero, size: frame.size) } }
    }

    /// Goes to a level and colour over `time` seconds, or off. When off, the window leaves the screen: macOS hides the
    /// App Store's purchase button under any see-through window, even one that shows nothing.
    func show(_ on: Bool, tint: Tint, level: Double, over time: Double) {
        let tint = on ? tint : .neutral, next = "\(on) \(tint.step) \(on ? level : 0)"
        if time > 0, next == goal { return }  // on its way already: starting again would cut a slow change short
        goal = next
        change += 1
        let this = change
        if on, !isVisible { orderFrontRegardless() }
        if tint != .neutral, colour.isHidden { still { grey.isHidden = false; colour.isHidden = false }; keepDrawing(true) }
        move(grey, "opacity", to: NSNumber(value: Float(tint.grey)), over: time)
        move(colour, "backgroundColor", to: Self.cgColor(tint), over: time)
        move(dark, "opacity", to: NSNumber(value: Float(on ? level : 0)), over: time)
        let finish = { [weak self] in
            guard let self, self.change == this else { return }  // something newer took over
            if tint == .neutral { self.still { self.grey.isHidden = true; self.colour.isHidden = true }; self.keepDrawing(false) }
            if !on { self.orderOut(nil) }
        }
        if time == 0 { finish() } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + time) { MainActor.assumeIsolated { finish() } }
        }
    }

    /// Before macOS 26, a still window with filters shows solid colour after every second change (measured on macOS 15).
    /// A window that never stops drawing does not. So there, and only while a colour is on, an animation nobody can see runs.
    /// It has to sit on a layer that shows: macOS skips it on `dark` at 0 %.
    private func keepDrawing(_ on: Bool) {
        if #available(macOS 26, *) { return }
        colour.removeAnimation(forKey: "alive")
        guard on else { return }
        let a = CABasicAnimation(keyPath: "zPosition")
        a.fromValue = 0
        a.toValue = 0.001
        a.duration = 5
        a.repeatCount = .infinity
        a.isRemovedOnCompletion = false
        colour.add(a, forKey: "alive")
    }

    /// Changes layers without macOS's own quarter-second fade.
    private func still(_ body: () -> Void) {
        CATransaction.begin(); CATransaction.setDisableActions(true); body(); CATransaction.commit()
    }

    /// Sets the end value at once and lets the screen catch up, from wherever a running change has got to.
    private func move(_ layer: CALayer, _ key: String, to value: Any, over time: Double) {
        let now = (layer.animation(forKey: key) == nil ? nil : layer.presentation()?.value(forKey: key)) ?? layer.value(forKey: key)
        still { layer.setValue(value, forKey: key) }
        layer.removeAnimation(forKey: key)
        guard time > 0 else { return }
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = now
        a.toValue = value
        a.duration = time
        layer.add(a, forKey: key)
    }
}

import AppKit

/// The colour of the shade. Warm, Amber and Red filter the screen: they take green and blue out of the picture itself,
/// so black stays black. They are for comfort in a dark room; Lampdown makes no claim about sleep.
enum Tint: String, CaseIterable, Identifiable {
    case neutral, warm, amber, red
    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    /// How much green and blue is left, as parts of 1. Red light is left alone.
    var left: (green: Double, blue: Double) {
        switch self {
        case .neutral: (1, 1)
        case .warm: (0.84, 0.64)
        case .amber: (0.58, 0.22)
        case .red: (0, 0)
        }
    }
}

/// The click-through window over one display. It dims with a black layer and colours with two filter layers.
/// The filters use `compositingFilter`, which the window server also applies to what is behind the window. Apple does not
/// document that, so Neutral keeps them hidden: plain dimming works even if a future macOS ignores them.
final class ShadeWindow: NSPanel {
    let grey = CALayer()    // Red only: turns colours into shades of grey first, so green and blue text stays readable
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
        let tint = on ? tint : .neutral, next = "\(on) \(tint) \(on ? level : 0)"
        if time > 0, next == goal { return }  // on its way already: starting again would cut a slow change short
        goal = next
        change += 1
        let this = change
        if on, !isVisible { orderFrontRegardless() }
        if tint != .neutral, colour.isHidden { still { grey.isHidden = false; colour.isHidden = false }; keepDrawing(true) }
        move(grey, "opacity", to: NSNumber(value: tint == .red ? Float(1) : 0), over: time)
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

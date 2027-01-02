import AppKit

/// The colour of the shade. It tints the dimming; it is not a blue light filter.
enum Tint: String, CaseIterable, Identifiable {
    case neutral, warm, amber
    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    /// How much green and blue the colour takes out of white, as parts of 1. Red is left alone.
    private var cut: (green: Double, blue: Double) {
        switch self {
        case .neutral: (0, 0)
        case .warm: (0.055, 0.12)
        case .amber: (0.11, 0.24)
        }
    }

    /// The window colour and opacity that dim white by `level` and tint what is left.
    /// A window can only cover the screen, not filter it: on the screen, result = content x (1 - opacity) + colour x opacity.
    /// So blue is dimmed by the opacity alone, and the colour puts red and green back. Black areas pick up a faint glow,
    /// never brighter than the tint itself. The tint grows from nothing at 0 % and is stronger on a very dark screen,
    /// where the eye sees less colour.
    func cover(at level: Double) -> (color: NSColor, opacity: Double) {
        let strength = min(1, level / 0.2) * (1 + 0.8 * max(0, (level - 0.5) / 0.4))
        let green = (1 - level) * (1 - cut.green * strength), blue = (1 - level) * (1 - cut.blue * strength)
        let opacity = 1 - blue
        guard self != .neutral, opacity > 0 else { return (.black, level) }
        return (NSColor(srgbRed: (1 - level - blue) / opacity, green: (green - blue) / opacity, blue: 0, alpha: 1), opacity)
    }
}

/// One borderless click-through window per screen, each with its own saved level.
@MainActor
final class Shade: ObservableObject {
    static let step = 0.05
    static let maxLevel = 0.9
    static let defaultLevel = 0.3
    /// Every Space, including other apps' full-screen ones.
    static let everywhere: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary]
    static let fadeTime = 0.25
    struct Display: Identifiable, Equatable { let id: String; let name: String }

    private let defaults: UserDefaults
    /// Level per display, keyed by the display's UUID so it survives replugging and reboots.
    @Published private(set) var levels: [String: Double]
    @Published var isOn: Bool {
        didSet { defaults.set(isOn, forKey: "isOn"); if isOn { defaults.set(true, forKey: "firstRunDone") }; apply(fade: true) }
    }
    @Published var tint: Tint {
        didSet { defaults.set(tint.rawValue, forKey: "tint"); apply() }
    }
    @Published var schedule: Schedule {
        didSet {
            guard schedule != oldValue else { return }
            defaults.set(schedule.enabled, forKey: "scheduleOn")
            defaults.set(schedule.start, forKey: "scheduleStart")
            defaults.set(schedule.end, forKey: "scheduleEnd")
            // A new schedule that covers this moment switches the shade on; it never switches it off by being edited.
            let last = schedule.boundary(.backward, of: Date())
            if last?.turnsOn == true, !isOn { isOn = true }
            handled(last)
            startTimer()
        }
    }
    /// First run: no `firstRunDone` and no saved on/off. Users with saved settings never count as first run.
    let isFirstRun: Bool
    @Published private(set) var displays: [Display] = []
    private(set) var rebuildCount = 0
    private(set) var lastRebuild = Date.distantPast

    private(set) var windows: [String: NSWindow] = [:]
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        levels = (defaults.dictionary(forKey: "levels") as? [String: Double]) ?? [:]
        isFirstRun = defaults.object(forKey: "firstRunDone") == nil && defaults.object(forKey: "isOn") == nil
        isOn = defaults.object(forKey: "isOn") as? Bool ?? false  // first run starts off until the user switches it on
        tint = Tint(rawValue: defaults.string(forKey: "tint") ?? "") ?? .neutral
        var s = Schedule()
        s.enabled = defaults.bool(forKey: "scheduleOn")
        s.start = Self.minute(defaults.object(forKey: "scheduleStart"), else: s.start)
        s.end = Self.minute(defaults.object(forKey: "scheduleEnd"), else: s.end)
        schedule = s
        rebuild()
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { $0.rebuild() }
        // The windows already join every Space, so a Space change only puts them back in front; nothing is taken down.
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.activeSpaceDidChangeNotification) { $0.bringForward() }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification) { $0.followSchedule() }
        observe(NotificationCenter.default, .NSSystemClockDidChange) { $0.followSchedule() }
        observe(NotificationCenter.default, .NSSystemTimeZoneDidChange) { $0.followSchedule() }
        followSchedule()
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor @Sendable (Shade) -> Void) {
        observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in if let self { action(self) } }
        })
    }

    private static func minute(_ saved: Any?, else fallback: Int) -> Int {
        guard let m = saved as? Int, (0..<1440).contains(m) else { return fallback }
        return m
    }

    // MARK: Levels

    /// The level a display uses; a display seen for the first time takes the old single level, else 30 %.
    func level(for id: String) -> Double {
        levels[id] ?? Self.clamp(defaults.object(forKey: "level") as? Double ?? Self.defaultLevel)
    }

    func setLevel(_ v: Double, for id: String) {
        levels[id] = Self.clamp(v)
        defaults.set(levels, forKey: "levels")
        apply()
    }

    /// The panel's sliders: moving one switches the shade on, so it never looks broken while the shade is off.
    func dim(to v: Double, for id: String) {
        setLevel(v, for: id)
        if !isOn { isOn = true }
    }

    /// The panel's colour buttons. Like the sliders, picking Warm or Amber shows at once: it switches the shade on,
    /// and takes displays that are all at 0 % to the usual level. Picking Neutral never switches anything on.
    func pick(_ t: Tint) {
        tint = t
        guard t != .neutral else { return }
        if displays.allSatisfy({ level(for: $0.id) == 0 }) { displays.forEach { setLevel(Self.defaultLevel, for: $0.id) } }
        if !isOn { isOn = true }
    }

    /// Shortcuts act on every display.
    func dimmer() { displays.forEach { setLevel(level(for: $0.id) + Self.step, for: $0.id) }; if !isOn { isOn = true } }
    func brighter() { displays.forEach { setLevel(level(for: $0.id) - Self.step, for: $0.id) } }
    func toggle() { isOn.toggle() }
    /// The way out of a screen that is too dark: no fade.
    func panic() { displays.forEach { setLevel(0, for: $0.id) } }

    /// Snap to 5 % steps within 0...90 %.
    nonisolated static func clamp(_ v: Double) -> Double {
        (min(max(v, 0), 0.9) * 20).rounded() / 20
    }

    // MARK: Schedule

    /// Applies a switch that is due and not yet applied. A change made by hand stays until the next switch.
    func followSchedule(now: Date = Date()) {
        if let last = schedule.boundary(.backward, of: now),
           last.date.timeIntervalSinceReferenceDate > defaults.double(forKey: "scheduleHandled") {
            handled(last)
            if isOn != last.turnsOn { isOn = last.turnsOn }
        }
        startTimer()
    }

    private func handled(_ b: Schedule.Boundary?) {
        if let b { defaults.set(b.date.timeIntervalSinceReferenceDate, forKey: "scheduleHandled") }
    }

    private func startTimer() {
        timer?.invalidate()
        guard let next = schedule.boundary(.forward, of: Date()) else { timer = nil; return }
        let t = Timer(fire: next.date.addingTimeInterval(0.5), interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.followSchedule() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// One line for the panel, such as "On until 07:00".
    var status: String {
        if isOn, !displays.isEmpty, displays.allSatisfy({ level(for: $0.id) == 0 }) { return "On at 0 %, so nothing shows" }
        let state = isOn ? "On" : "Off"
        guard schedule.isUsable else { return state }
        return "\(state) until \(Schedule.text(isOn ? schedule.end : schedule.start))"
    }

    // MARK: Windows

    /// Matches the windows to the connected displays. Windows of displays that stay are kept, so they never blink.
    func rebuild() {
        var kept: [String: NSWindow] = [:]
        displays = NSScreen.screens.map { screen in
            let id = Self.uuid(of: screen)
            let w = windows[id] ?? makeWindow(for: screen)
            if w.frame != screen.frame { w.setFrame(screen.frame, display: true) }
            kept[id] = w
            return Display(id: id, name: screen.localizedName)
        }
        for (id, w) in windows where kept[id] == nil { w.orderOut(nil) }
        windows = kept
        rebuildCount += 1
        if TestHooks.trace { NSLog("Lampdown rebuild %d", rebuildCount) }
        lastRebuild = Date()
        apply()
    }

    private func bringForward() { windows.values.forEach { $0.orderFrontRegardless() } }

    nonisolated static func uuid(of screen: NSScreen) -> String {
        let num = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        guard let u = CGDisplayCreateUUIDFromDisplayID(num)?.takeRetainedValue() else { return "display-\(num)" }
        return CFUUIDCreateString(nil, u) as String
    }

    private func makeWindow(for screen: NSScreen) -> NSWindow {
        // A non-activating panel: an ordinary window of an app with a Dock icon stays out of other apps' full-screen Spaces.
        let w = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.hidesOnDeactivate = false
        w.isOpaque = false
        w.backgroundColor = .black
        w.alphaValue = 0
        w.ignoresMouseEvents = true
        w.hasShadow = false
        w.isReleasedWhenClosed = false
        w.collectionBehavior = Self.everywhere.union([.stationary, .ignoresCycle])
        w.level = .screenSaver
        w.sharingType = .none
        w.setFrame(screen.frame, display: false)
        return w
    }

    /// Sets every window's opacity. Fades only when switching on or off, and never when Reduce Motion is on.
    private func apply(fade: Bool = false) {
        let time = fade && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? Self.fadeTime : 0
        for (id, w) in windows {
            // Windows stay ordered in at alpha 0 when off: re-ordering them in took up to 105 ms.
            if !w.isVisible { w.orderFrontRegardless() }
            let cover = tint.cover(at: level(for: id))
            w.backgroundColor = cover.color
            let alpha = isOn ? cover.opacity : 0
            // Through the animator even without a fade: a zero-length animation replaces one still running.
            NSAnimationContext.runAnimationGroup { c in c.duration = time; w.animator().alphaValue = alpha }
            if time == 0 { w.alphaValue = alpha }
        }
    }
}

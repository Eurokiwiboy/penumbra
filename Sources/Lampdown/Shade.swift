import AppKit

/// One borderless click-through window per screen, each with its own saved level.
@MainActor
final class Shade: ObservableObject {
    static let step = 0.05
    static let maxLevel = 0.9
    static let defaultLevel = 0.3
    /// Every Space, including other apps' full-screen ones.
    static let everywhere: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary]
    static let fadeTime = 0.25
    /// Switches made by the clock are slow, so nobody working gets a flash.
    static let slowFade = 30.0
    struct Display: Identifiable, Equatable { let id: String; let name: String }

    private let defaults: UserDefaults
    /// Level per display, keyed by the display's UUID so it survives replugging and reboots.
    @Published private(set) var levels: [String: Double]
    @Published var isOn: Bool {
        didSet { defaults.set(isOn, forKey: "isOn"); if isOn { defaults.set(true, forKey: "firstRunDone") }; apply(over: pace ?? Self.fadeTime) }
    }
    @Published var tint: Tint {
        didSet { defaults.set(tint.step, forKey: "colour"); apply(over: pace ?? 0) }
    }
    /// Apps that get a clear screen while they are in front: bundle id and name. The App Store is there from the start,
    /// because macOS hides its purchase button under a shade.
    @Published var quietApps: [String: String] {
        didSet { defaults.set(quietApps, forKey: "quietApps"); followFront(front) }
    }
    /// The quiet app in front now, if any.
    @Published private(set) var pausedFor: String?
    private var front: String?
    private var pace: Double?
    @Published var schedule: Schedule {
        didSet {
            guard schedule != oldValue else { return }
            defaults.set(schedule.enabled, forKey: "scheduleOn")
            defaults.set(schedule.start, forKey: "scheduleStart")
            defaults.set(schedule.end, forKey: "scheduleEnd")
            defaults.set(schedule.lateOn, forKey: "scheduleLateOn")
            defaults.set(schedule.late, forKey: "scheduleLate")
            // A new schedule that covers this moment switches the shade on; it never switches it off by being edited.
            let last = schedule.boundary(.backward, of: Date())
            if last?.to == .red { turnRed() } else { leaveRed() }
            if let last, last.to != .off, !isOn { isOn = true }
            handled(last)
            startTimer()
        }
    }
    /// First run: no `firstRunDone` and no saved on/off. Users with saved settings never count as first run.
    let isFirstRun: Bool
    @Published private(set) var displays: [Display] = []
    private(set) var rebuildCount = 0
    private(set) var lastRebuild = Date.distantPast

    private(set) var windows: [String: ShadeWindow] = [:]
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        levels = (defaults.dictionary(forKey: "levels") as? [String: Double]) ?? [:]
        isFirstRun = defaults.object(forKey: "firstRunDone") == nil && defaults.object(forKey: "isOn") == nil
        isOn = defaults.object(forKey: "isOn") as? Bool ?? false  // first run starts off until the user switches it on
        tint = Tint(saved: defaults.object(forKey: "colour")) ?? Tint(saved: defaults.object(forKey: "tint")) ?? .neutral  // "tint" up to 0.5
        var s = Schedule()
        s.enabled = defaults.bool(forKey: "scheduleOn")
        s.start = Self.minute(defaults.object(forKey: "scheduleStart"), else: s.start)
        s.end = Self.minute(defaults.object(forKey: "scheduleEnd"), else: s.end)
        s.lateOn = defaults.bool(forKey: "scheduleLateOn")
        s.late = Self.minute(defaults.object(forKey: "scheduleLate"), else: s.late)
        schedule = s
        quietApps = defaults.dictionary(forKey: "quietApps") as? [String: String] ?? ["com.apple.AppStore": "App Store"]
        followFront(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        rebuild()
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { $0.rebuild() }
        // The windows already join every Space, so a Space change only puts them back in front; nothing is taken down.
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.activeSpaceDidChangeNotification) { $0.bringForward() }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didActivateApplicationNotification) {
            $0.followFront(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        }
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

    /// The panel's colour slider and its named stops. Like the dimming sliders, picking a colour shows at once: it
    /// switches the shade on. Picking Neutral never switches anything on.
    func pick(_ t: Tint) {
        if t != tint { tint = t }
        if t != .neutral, !isOn { isOn = true }
    }

    /// Shortcuts act on every display.
    func dimmer() { displays.forEach { setLevel(level(for: $0.id) + Self.step, for: $0.id) }; if !isOn { isOn = true } }
    func brighter() { displays.forEach { setLevel(level(for: $0.id) - Self.step, for: $0.id) } }
    func toggle() { isOn.toggle() }
    /// The way out of a screen that is too dark or too red: no fade, and nothing left over the screen.
    func panic() {
        pace = 0; defer { pace = nil }
        isOn = false
        displays.forEach { setLevel(0, for: $0.id) }
    }

    /// Snap to 5 % steps within 0...90 %.
    nonisolated static func clamp(_ v: Double) -> Double {
        (min(max(v, 0), 0.9) * 20).rounded() / 20
    }

    // MARK: Schedule

    /// Applies a switch that is due and not yet applied. A change made by hand stays until the next switch.
    func followSchedule(now: Date = Date()) {
        let done = defaults.double(forKey: "scheduleHandled")
        if let last = schedule.boundary(.backward, of: now), last.date.timeIntervalSinceReferenceDate > done {
            // Slow only when the switch is due now. After a wake the screen should be right at once.
            pace = now.timeIntervalSince(last.date) < 60 ? Self.slowFade : Self.fadeTime
            defer { pace = nil }
            handled(last)
            switch last.to {
            case .on: leaveRed(); if !isOn { isOn = true }
            case .off: if isOn { isOn = false }; leaveRed()
            case .red:
                turnRed()
                // Switched off by hand this evening stays off. If the Mac slept through the start, switch on now.
                let start = schedule.boundary(.backward, of: now, only: .on)?.date.timeIntervalSinceReferenceDate ?? 0
                if start > done, !isOn { isOn = true }
            }
        }
        startTimer()
    }

    /// The clock turns the shade Red and keeps the evening's colour for the next day.
    private func turnRed() {
        guard tint != .red else { return }
        defaults.set(tint.step, forKey: "eveningTint")
        tint = .red
    }

    /// A colour picked by hand in the Red hours is kept.
    private func leaveRed() {
        guard let evening = Tint(saved: defaults.object(forKey: "eveningTint")) else { return }
        defaults.removeObject(forKey: "eveningTint")
        if tint == .red { tint = evening }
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
        if isOn, let pausedFor { return "Paused while \(pausedFor) is in front" }
        if isOn, tint == .neutral, !displays.isEmpty, displays.allSatisfy({ level(for: $0.id) == 0 }) { return "On at 0 %, so nothing shows" }
        let state = isOn ? "On" : "Off"
        guard schedule.isUsable else { return state }
        return "\(state) until \(Schedule.text(isOn ? schedule.end : schedule.start))"
    }

    // MARK: Quiet apps

    /// Called with the bundle id of the app in front. Lampdown's own windows never pause the shade.
    func followFront(_ id: String?) {
        front = id
        let name = id.flatMap { quietApps[$0] }
        guard name != pausedFor else { return }
        pausedFor = name
        apply(over: Self.fadeTime)
    }

    // MARK: Windows

    /// Matches the windows to the connected displays. Windows of displays that stay are kept, so they never blink.
    func rebuild() {
        var kept: [String: ShadeWindow] = [:]
        displays = NSScreen.screens.map { screen in
            let id = Self.uuid(of: screen)
            let w = windows[id] ?? ShadeWindow(screen: screen)
            w.fit(to: screen.frame)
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

    private func bringForward() { windows.values.filter(\.isVisible).forEach { $0.orderFrontRegardless() } }

    nonisolated static func uuid(of screen: NSScreen) -> String {
        let num = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        guard let u = CGDisplayCreateUUIDFromDisplayID(num)?.takeRetainedValue() else { return "display-\(num)" }
        return CFUUIDCreateString(nil, u) as String
    }

    /// Brings every window to its level and colour. No fade when Reduce Motion is on.
    private func apply(over time: Double = 0) {
        let time = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : time
        for (id, w) in windows { w.show(isOn && pausedFor == nil, tint: tint, level: level(for: id), over: time) }
    }
}

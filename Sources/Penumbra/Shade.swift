import AppKit

/// One borderless black click-through window per screen, each with its own saved level.
@MainActor
final class Shade: ObservableObject {
    static let step = 0.05
    static let defaultLevel = 0.3
    struct Display: Identifiable { let id: String; let name: String }

    private let defaults: UserDefaults
    /// Level per display, keyed by the display's UUID so it survives replugging and reboots.
    @Published private(set) var levels: [String: Double]
    @Published var isOn: Bool {
        didSet { defaults.set(isOn, forKey: "isOn"); if isOn { defaults.set(true, forKey: "firstRunDone") }; apply() }
    }
    /// First run: no `firstRunDone` and no saved on/off. Users with saved settings never count as first run.
    let isFirstRun: Bool
    @Published private(set) var displays: [Display] = []
    private(set) var rebuildCount = 0
    private(set) var lastRebuild = Date.distantPast

    private var windows: [String: NSWindow] = [:]
    private var observers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        levels = (defaults.dictionary(forKey: "levels") as? [String: Double]) ?? [:]
        isFirstRun = defaults.object(forKey: "firstRunDone") == nil && defaults.object(forKey: "isOn") == nil
        isOn = defaults.object(forKey: "isOn") as? Bool ?? false  // first run starts off until the user switches it on
        rebuild()
        let rebuildOnMain: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in self?.rebuild() }
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: rebuildOnMain))
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main, using: rebuildOnMain))
    }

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

    /// Shortcuts act on every display.
    func dimmer() { displays.forEach { setLevel(level(for: $0.id) + Self.step, for: $0.id) }; isOn = true }
    func brighter() { displays.forEach { setLevel(level(for: $0.id) - Self.step, for: $0.id) } }
    func toggle() { isOn.toggle() }
    func panic() { displays.forEach { setLevel(0, for: $0.id) } }

    func rebuild() {
        windows.values.forEach { $0.orderOut(nil) }
        windows = [:]
        displays = NSScreen.screens.map { screen in
            let id = Self.uuid(of: screen)
            windows[id] = makeWindow(for: screen)
            return Display(id: id, name: screen.localizedName)
        }
        rebuildCount += 1
        if ProcessInfo.processInfo.environment["PENUMBRA_TRACE"] != nil { NSLog("Penumbra rebuild %d", rebuildCount) }
        lastRebuild = Date()
        apply()
    }

    nonisolated static func uuid(of screen: NSScreen) -> String {
        let num = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        guard let u = CGDisplayCreateUUIDFromDisplayID(num)?.takeRetainedValue() else { return "display-\(num)" }
        return CFUUIDCreateString(nil, u) as String
    }

    private func makeWindow(for screen: NSScreen) -> NSWindow {
        let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .black
        w.ignoresMouseEvents = true
        w.hasShadow = false
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        w.level = .screenSaver
        w.sharingType = .none
        w.setFrame(screen.frame, display: false)
        return w
    }

    private func apply() {
        // Windows stay ordered in at alpha 0 when off: re-ordering them in took up to 105 ms.
        for (id, w) in windows {
            w.alphaValue = isOn ? level(for: id) : 0
            if !w.isVisible { w.orderFrontRegardless() }
        }
    }

    /// Snap to 5 % steps within 0...90 %.
    nonisolated static func clamp(_ v: Double) -> Double {
        (min(max(v, 0), 0.9) * 20).rounded() / 20
    }
}

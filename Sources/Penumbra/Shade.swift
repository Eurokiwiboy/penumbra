import AppKit

/// One borderless black click-through window per screen. Opacity = dim level.
@MainActor
final class Shade: ObservableObject {
    static let step = 0.05
    private let defaults: UserDefaults

    @Published var level: Double {
        didSet {
            // @Published re-runs didSet on assignment, so clamp once and stop when already clamped.
            let c = Self.clamp(level)
            if c != level { level = c; return }
            defaults.set(level, forKey: "level"); apply()
        }
    }
    @Published var isOn: Bool { didSet { defaults.set(isOn, forKey: "isOn"); apply() } }

    private var windows: [NSWindow] = []
    private var observers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        level = Self.clamp(defaults.object(forKey: "level") as? Double ?? 0.3)
        isOn = defaults.object(forKey: "isOn") as? Bool ?? true
        rebuild()
        let rebuildOnMain: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in self?.rebuild() }
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: rebuildOnMain))
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main, using: rebuildOnMain))
    }

    func dimmer() { level += Self.step; isOn = true }
    func brighter() { level -= Self.step }
    func toggle() { isOn.toggle() }
    func panic() { level = 0 }

    func rebuild() {
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map(makeWindow)
        apply()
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
        let alpha = isOn ? level : 0
        // Windows stay ordered in at alpha 0 when off: re-ordering them in took up to 105 ms.
        for w in windows {
            w.alphaValue = alpha
            if !w.isVisible { w.orderFrontRegardless() }
        }
    }

    /// Snap to 5 % steps within 0...90 %.
    nonisolated static func clamp(_ v: Double) -> Double {
        (min(max(v, 0), 0.9) * 20).rounded() / 20
    }
}

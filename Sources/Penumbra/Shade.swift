import AppKit

/// One borderless black click-through window per screen. Opacity = dim level.
@MainActor
final class Shade: ObservableObject {
    @Published var level: Double = 0.3 { didSet { apply() } }   // 0...0.9
    @Published var isOn = true { didSet { apply() } }

    private var windows: [NSWindow] = []
    private var observers: [NSObjectProtocol] = []

    init() {
        rebuild()
        let rebuildOnMain: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in self?.rebuild() }
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: rebuildOnMain))
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main, using: rebuildOnMain))
    }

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
        let alpha = isOn ? Self.clamp(level) : 0
        for w in windows {
            w.alphaValue = alpha
            if alpha > 0 { w.orderFrontRegardless() } else { w.orderOut(nil) }
        }
    }

    /// Snap to 5 % steps within 0...90 %.
    nonisolated static func clamp(_ v: Double) -> Double {
        (min(max(v, 0), 0.9) * 20).rounded() / 20
    }

    /// Read-only state for tests and the debug readout.
    var windowAlphas: [CGFloat] { windows.map { $0.isVisible ? $0.alphaValue : 0 } }
}

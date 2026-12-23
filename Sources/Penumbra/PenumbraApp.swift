import SwiftUI
import ServiceManagement

/// The controls, shown in the menu bar popover and in the fallback panel.
struct Controls: View {
    @ObservedObject var shade: Shade
    @ObservedObject var login: LoginItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Shade on", isOn: $shade.isOn)
            ForEach(shade.displays) { d in
                Text("\(d.name): \(Int((shade.level(for: d.id) * 100).rounded())) %")
                Slider(value: Binding(get: { shade.level(for: d.id) }, set: { shade.dim(to: $0, for: d.id) }),
                       in: 0...0.9, step: Shade.step).frame(width: 220)
            }
            Toggle("Launch at login", isOn: Binding(get: { login.enabled }, set: { login.set($0) }))
            if let e = login.lastError { Text(e).font(.caption).foregroundStyle(.red) }
            Text("Hold ⌃⌥⌘ (Control, Option, Command) and press ↓ dimmer, ↑ brighter, S on or off, 0 no dimming, P this panel.")
                .font(.caption).foregroundStyle(.secondary).frame(width: 220, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            Divider()
            Button("Quit Penumbra") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
        }
        .padding(12)
    }
}

/// The menu bar image: the brand glyph as a template image, 18 pt, or the SF Symbol if the resource is missing.
@MainActor func menuBarImage() -> NSImage {
    let reps = ["glyph_36", "glyph_72"].compactMap { Bundle.main.url(forResource: $0, withExtension: "png") }
        .compactMap { NSImageRep(contentsOf: $0) }
    guard !reps.isEmpty else { return NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "Penumbra")! }
    let image = NSImage(size: NSSize(width: 18, height: 18))
    reps.forEach { $0.size = image.size; image.addRepresentation($0) }
    image.isTemplate = true
    image.accessibilityDescription = "Penumbra"
    return image
}

@MainActor
final class AppModel: NSObject, ObservableObject {
    /// AppKit NSStatusItem by default (P8: shown 30 of 30 launches, fixed position); PENUMBRA_STATUS_ITEM=menubarextra uses SwiftUI's MenuBarExtra.
    static let useAppKitItem = ProcessInfo.processInfo.environment["PENUMBRA_STATUS_ITEM"] != "menubarextra"
    let shade = Shade()
    let login = LoginItem()
    private var hotkeys: Hotkeys?
    private var panel: NSPanel?
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?

    private var traceCounts: [UInt: Int] = [:]
    private var traceMonitor: Any?
    private var traceWindows: [String: Int] = [:]

    override init() {
        super.init()
        if ProcessInfo.processInfo.environment["PENUMBRA_TRACE"] != nil {
            // Counts the events the app receives, by type, to find what wakes it while idle.
            traceMonitor = NSEvent.addLocalMonitorForEvents(matching: .any) { [weak self] e in
                self?.traceCounts[e.type.rawValue, default: 0] += 1
                if e.type == .mouseMoved, let w = e.window { self?.traceWindows["\(type(of: w)) \(Int(w.frame.width))x\(Int(w.frame.height)) lvl \(w.level.rawValue)", default: 0] += 1 }
                return e
            }
            Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { NSLog("Penumbra events %@ windows %@", "\(self?.traceCounts ?? [:])", "\(self?.traceWindows ?? [:])"); self?.traceCounts = [:]; self?.traceWindows = [:] }
            }
        }
        hotkeys = Hotkeys([
            .init(keyCode: kVK_ANSI_0Code, action: { [weak self] in self?.shade.panic() }),
            .init(keyCode: 0x7D, action: { [weak self] in self?.shade.dimmer() }),    // down arrow
            .init(keyCode: 0x7E, action: { [weak self] in self?.shade.brighter() }),  // up arrow
            .init(keyCode: 0x01, action: { [weak self] in self?.shade.toggle() }),    // S
            .init(keyCode: 0x23, action: { [weak self] in self?.showPanel() }),       // P
        ])
    }

    func didFinishLaunching() {
        Watchdog.start()
        if ProcessInfo.processInfo.environment["PENUMBRA_TEST_HANG"] == "1" {  // test hook: hang the main thread 3 s after launch
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { sleep(60) }
        }
        if Self.useAppKitItem {
            let item = NSStatusBar.system.statusItem(withLength: 24)
            item.autosaveName = "PenumbraStatusItem"
            item.button?.image = menuBarImage()
            item.button?.target = self
            item.button?.action = #selector(togglePopover)
            statusItem = item
        }
        if ProcessInfo.processInfo.environment["PENUMBRA_TRACE"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { self.traceStatusItem() } }
        }
        // A login item launch carries keyAELaunchedAsLogInItem in its open-application event; then stay quiet.
        let atLogin = NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if shade.isFirstRun || !atLogin {
            trace("launch: panel shown (firstRun=\(shade.isFirstRun) atLogin=\(atLogin) mainMenuItems=\(NSApp.mainMenu?.items.count ?? 0))")
            showPanel()
        }
        checkMenuBarItem(attempt: 1)
    }

    private func trace(_ message: String) {
        if ProcessInfo.processInfo.environment["PENUMBRA_TRACE"] != nil { NSLog("Penumbra %@", message) }
    }

    /// True if any menu bar item window is drawn inside a screen's menu bar strip (the top 50 pt); a hidden item is parked off screen.
    nonisolated static func itemOnScreen(windows: [(frame: NSRect, drawn: Bool)], screens: [NSRect]) -> Bool {
        let strips = screens.map { NSRect(x: $0.minX, y: $0.maxY - 50, width: $0.width, height: 50) }
        return windows.contains { w in w.drawn && strips.contains { $0.contains(NSPoint(x: w.frame.midX, y: w.frame.midY)) } }
    }

    /// Checks once a second from 1 s to 8 s (a slow launch is not a hidden item); if the menu bar item never shows, opens the panel once so the controls are reachable.
    /// PENUMBRA_ASSUME_HIDDEN=1 forces the hidden case (test hook).
    private func checkMenuBarItem(attempt: Int) {
        let windows = NSApp.windows.filter { String(describing: type(of: $0)).contains("StatusBar") }
            .map { (frame: $0.frame, drawn: $0.isVisible && $0.occlusionState.contains(.visible)) }
        let shown = ProcessInfo.processInfo.environment["PENUMBRA_ASSUME_HIDDEN"] == nil
            && Self.itemOnScreen(windows: windows, screens: NSScreen.screens.map(\.frame))
        if shown {
            trace("menu bar item on screen after \(attempt) s: no panel")
        } else if attempt < 8 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { self.checkMenuBarItem(attempt: attempt + 1) } }
        } else {
            trace("menu bar item not on screen after 8 s: panel shown")
            if panel?.isVisible != true { showPanel() }
        }
    }

    @objc private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover?.isShown == true { popover?.performClose(nil); return }
        if popover == nil {
            let p = NSPopover()
            p.behavior = .transient
            p.contentViewController = NSHostingController(rootView: Controls(shade: shade, login: login))
            popover = p
        }
        popover?.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    /// Logs where the menu bar item's window is, for either variant: its frame, whether it is visible, and its screen.
    private func traceStatusItem() {
        let variant = Self.useAppKitItem ? "appkit" : "menubarextra"
        let windows = NSApp.windows.filter { String(describing: type(of: $0)).contains("StatusBar") }
        NSLog("Penumbra statusitem variant=%@ windows=%d", variant, windows.count)
        for w in windows {
            NSLog("Penumbra statusitem variant=%@ class=%@ frame=%@ isVisible=%d occlusionVisible=%d screen=%@", variant, String(describing: type(of: w)),
                  NSStringFromRect(w.frame), w.isVisible ? 1 : 0, w.occlusionState.contains(.visible) ? 1 : 0, w.screen?.localizedName ?? "nil")
        }
    }

    static func makePanel(shade: Shade, login: LoginItem) -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 220),
                        styleMask: [.titled, .closable, .utilityWindow], backing: .buffered, defer: false)
        p.title = "Penumbra"
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false  // a panel shown at launch must stay up even if macOS refuses to activate the app
        p.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1) // above the shade
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // A hosting controller resizes the panel when a display is plugged in or an error line appears.
        let controls = NSHostingController(rootView: Controls(shade: shade, login: login))
        p.contentViewController = controls
        p.setContentSize(controls.view.fittingSize)  // now, not at the next layout: center() needs the real size
        p.center()
        return p
    }

    /// The control panel: shown at launch (not at login), from the Dock icon, ⌃⌥⌘P, and when the menu bar icon is hidden.
    func showPanel() {
        if panel == nil {
            panel = Self.makePanel(shade: shade, login: login)
        }
        panel?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated {
            guard let p = self.panel else { return }
            self.trace("panel frame=\(NSStringFromRect(p.frame)) visible=\(p.isVisible) onActiveSpace=\(p.isOnActiveSpace) occlusionVisible=\(p.occlusionState.contains(.visible)) screen=\(p.screen?.localizedName ?? "nil")")
        } }
    }
}
private let kVK_ANSI_0Code = 0x1D

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var model: AppModel?
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { AppDelegate.model?.didFinishLaunching() }
    }
    /// Opening the app again (Finder, Spotlight, `open`) shows the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated { AppDelegate.model?.showPanel() }
        return false
    }
}

@main
struct PenumbraApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model: AppModel

    init() {
        // Used by scripts/uninstall.sh: switch launch at login off, then exit without showing anything.
        if CommandLine.arguments.contains("--unregister-login-item") {
            try? SMAppService.mainApp.unregister()
            exit(0)
        }
        // Test hook: `--login-item on|off|status` changes or reads launch at login, prints the status, exits.
        if let i = CommandLine.arguments.firstIndex(of: "--login-item"), i + 1 < CommandLine.arguments.count {
            let s = SMAppService.mainApp, arg = CommandLine.arguments[i + 1]
            var err = ""
            do { if arg == "on" { try s.register() } else if arg == "off" { try s.unregister() } } catch { err = " error=\(error.localizedDescription)" }
            let names = [0: "notRegistered", 1: "enabled", 2: "requiresApproval", 3: "notFound"]
            print("login-item \(arg): status=\(s.status.rawValue) \(names[s.status.rawValue] ?? "?")\(err) bundle=\(Bundle.main.bundlePath)")
            exit(err.isEmpty ? 0 : 1)
        }
        let m = AppModel()
        _model = StateObject(wrappedValue: m)
        AppDelegate.model = m
    }

    var body: some Scene {
        MenuBarExtra(isInserted: .constant(!AppModel.useAppKitItem)) {
            Controls(shade: model.shade, login: model.login)
        } label: {
            Image(nsImage: menuBarImage())
        }
        .menuBarExtraStyle(.window)
    }
}

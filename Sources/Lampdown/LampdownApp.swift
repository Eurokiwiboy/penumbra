import Combine
import SwiftUI
import ServiceManagement

/// The menu bar image: the brand glyph as a template image, 18 pt, or the SF Symbol if the resource is missing.
@MainActor func menuBarImage() -> NSImage {
    let reps = ["glyph_36", "glyph_72"].compactMap { Bundle.main.url(forResource: $0, withExtension: "png") }
        .compactMap { NSImageRep(contentsOf: $0) }
    guard !reps.isEmpty else { return NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "Lampdown")! }
    let image = NSImage(size: NSSize(width: 18, height: 18))
    reps.forEach { $0.size = image.size; image.addRepresentation($0) }
    image.isTemplate = true
    image.accessibilityDescription = "Lampdown"
    return image
}

@MainActor
final class AppModel: NSObject, ObservableObject {
    let shade: Shade
    private let store: UserDefaults
    let login = LoginItem()
    private var hotkeys: Hotkeys?
    private var panel: NSPanel?
    private var settings: NSWindow?
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var following: AnyCancellable?

    private var traceCounts: [UInt: Int] = [:]
    private var traceMonitor: Any?
    private var traceWindows: [String: Int] = [:]

    override init() {
        if let suite = TestHooks.value("SUITE"), let d = UserDefaults(suiteName: suite) {
            store = d  // a test run keeps its hands off the real settings
        } else {
            store = .standard
            Migration.run(from: UserDefaults.standard.persistentDomain(forName: Migration.oldDomain), to: store)
        }
        // Set while running and cleared by a normal quit, log-out or shutdown. Still set now means a crash, a Force Quit or a
        // forced restart, and somebody may have done that to get rid of the shade.
        shade = Shade(defaults: store, afterCrash: store.bool(forKey: "running"))
        store.set(true, forKey: "running")
        super.init()
        if TestHooks.trace {
            // Counts the events the app receives, by type, to find what wakes it while idle.
            traceMonitor = NSEvent.addLocalMonitorForEvents(matching: .any) { [weak self] e in
                self?.traceCounts[e.type.rawValue, default: 0] += 1
                if e.type == .mouseMoved, let w = e.window { self?.traceWindows["\(type(of: w)) \(Int(w.frame.width))x\(Int(w.frame.height)) lvl \(w.level.rawValue)", default: 0] += 1 }
                return e
            }
            Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { NSLog("Lampdown events %@ windows %@", "\(self?.traceCounts ?? [:])", "\(self?.traceWindows ?? [:])"); self?.traceCounts = [:]; self?.traceWindows = [:] }
            }
        }
        hotkeys = Hotkeys([
            .init(keyCode: kVK_ANSI_0Code, action: { [weak self] in self?.shade.panic() }),
            .init(keyCode: 0x52, action: { [weak self] in self?.shade.panic() }),     // 0 on a number pad
            .init(keyCode: 0x7D, action: { [weak self] in self?.shade.dimmer() }),    // down arrow
            .init(keyCode: 0x7E, action: { [weak self] in self?.shade.brighter() }),  // up arrow
            .init(keyCode: 0x01, action: { [weak self] in self?.shade.toggle() }),    // S
            .init(keyCode: 0x23, action: { [weak self] in self?.showPanel() }),       // P
        ])
    }

    func willTerminate() { store.set(false, forKey: "running") }

    func didFinishLaunching() {
        Watchdog.start()
        if let step = TestHooks.value("COLOUR").flatMap(Int.init) { shade.pick(Tint(step: step)) }  // test hook: pick a colour
        if TestHooks.value("TEST_HANG") == "1" {  // test hook: hang the main thread 3 s after launch
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { sleep(60) }
        }
        let item = NSStatusBar.system.statusItem(withLength: 24)
        item.autosaveName = "LampdownStatusItem"
        item.button?.image = menuBarImage()
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        statusItem = item
        if TestHooks.trace {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { self.traceStatusItem() } }
        }
        // A login item launch carries keyAELaunchedAsLogInItem in its open-application event; then stay quiet.
        let atLogin = NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if shade.isFirstRun || !atLogin {
            trace("launch: panel shown (firstRun=\(shade.isFirstRun) atLogin=\(atLogin) mainMenuItems=\(NSApp.mainMenu?.items.count ?? 0))")
            showPanel()
        }
        // macOS 27 keeps items that do not fit behind an arrow, so a missing window no longer means a lost icon.
        if #available(macOS 27, *) {} else { checkMenuBarItem(attempt: 1) }
    }

    private func trace(_ message: String) {
        if TestHooks.trace { NSLog("Lampdown %@", message) }
    }

    /// True if any menu bar item window is drawn inside a screen's menu bar strip (the top 50 pt); a hidden item is parked off screen.
    nonisolated static func itemOnScreen(windows: [(frame: NSRect, drawn: Bool)], screens: [NSRect]) -> Bool {
        let strips = screens.map { NSRect(x: $0.minX, y: $0.maxY - 50, width: $0.width, height: 50) }
        return windows.contains { w in w.drawn && strips.contains { $0.contains(NSPoint(x: w.frame.midX, y: w.frame.midY)) } }
    }

    /// Checks once a second from 1 s to 8 s (a slow launch is not a hidden item); if the menu bar item never shows, opens the panel once so the controls are reachable.
    /// LAMPDOWN_ASSUME_HIDDEN=1 forces the hidden case (test hook).
    private func checkMenuBarItem(attempt: Int) {
        let windows = NSApp.windows.filter { String(describing: type(of: $0)).contains("StatusBar") }
            .map { (frame: $0.frame, drawn: $0.isVisible && $0.occlusionState.contains(.visible)) }
        let shown = TestHooks.value("ASSUME_HIDDEN") == nil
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
            p.contentViewController = NSHostingController(rootView: controls())
            popover = p
        }
        popover?.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover?.contentViewController?.view.window?.level = Self.aboveTheShade
        dress()
    }

    /// Logs where the menu bar item's window is, its frame, whether it is visible, and its screen.
    private func traceStatusItem() {
        let windows = NSApp.windows.filter { String(describing: type(of: $0)).contains("StatusBar") }
        NSLog("Lampdown statusitem windows=%d", windows.count)
        for w in windows {
            NSLog("Lampdown statusitem class=%@ frame=%@ isVisible=%d occlusionVisible=%d screen=%@", String(describing: type(of: w)),
                  NSStringFromRect(w.frame), w.isVisible ? 1 : 0, w.occlusionState.contains(.visible) ? 1 : 0, w.screen?.localizedName ?? "nil")
        }
    }

    private func controls() -> Controls {
        Controls(shade: shade, openSettings: { [weak self] in self?.showSettings() },
                 clearKeyWorks: hotkeys?.failed.contains(kVK_ANSI_0Code) != true)
    }

    static func makePanel(_ root: Controls) -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Controls.width, height: 220),
                        styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = "Lampdown"
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false  // a panel shown at launch must stay up even if macOS refuses to activate the app
        p.level = aboveTheShade
        p.collectionBehavior = Shade.everywhere
        // A hosting controller resizes the panel when a display is plugged in or an error line appears.
        let controls = NSHostingController(rootView: root)
        p.contentViewController = controls
        p.setContentSize(controls.view.fittingSize)  // now, not at the next layout: center() needs the real size
        p.center()
        return p
    }

    /// Every control floats above the shade, so it can always be read and clicked, whatever the colour. Up to 0.6 the panel went
    /// under a coloured shade, which left a person in Red looking for red controls on a red screen.
    static let aboveTheShade = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)

    /// With a colour on, the controls are dark, so they do not glare in a dark room.
    private func dress() {
        let look = shade.isOn && shade.tint != .neutral ? NSAppearance(named: .darkAqua) : nil
        for w in [panel, settings] where w?.appearance?.name != look?.name { w?.appearance = look }
        if popover?.appearance?.name != look?.name { popover?.appearance = look }
        // objectWillChange comes before the change, so look on the next turn of the run loop.
        if following == nil { following = shade.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.dress() } }
    }

    @objc func backToNormal() { shade.panic() }

    /// The settings window, above the shade like every other control.
    @objc func showSettings() {
        popover?.performClose(nil)
        panel?.orderOut(nil)  // it would cover the settings
        if settings == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(shade: shade, login: login)))
            w.title = "Lampdown Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.level = Self.aboveTheShade
            w.center()
            settings = w
        }
        dress()
        login.refresh()
        settings?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// The control panel: shown at launch (not at login), from the Dock icon, ⌃⌥⌘P, and when the menu bar icon is hidden.
    func showPanel() {
        if panel == nil {
            panel = Self.makePanel(controls())
        }
        dress()
        panel?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated {
            guard let p = self.panel else { return }
            self.trace("panel frame=\(NSStringFromRect(p.frame)) visible=\(p.isVisible) onActiveSpace=\(p.isOnActiveSpace) occlusionVisible=\(p.occlusionState.contains(.visible)) screen=\(p.screen?.localizedName ?? "nil")")
        } }
    }
}
private let kVK_ANSI_0Code = 0x1D

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) { model.didFinishLaunching() }

    func applicationWillTerminate(_ notification: Notification) { model.willTerminate() }

    /// Right-click on the Dock icon: a way out that needs no shortcut and no panel.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(LampdownApp.backToNormal(model))
        return menu
    }

    /// Opening the app again (Finder, Spotlight, `open`) shows the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        model.showPanel()
        return false
    }
}

/// Plain AppKit start-up: a SwiftUI `Settings` scene opened its own empty window at launch on macOS 27.3.
@main
enum LampdownApp {
    @MainActor private static var delegate: AppDelegate?  // NSApplication keeps only a weak reference

    @MainActor static func main() {
        // Used by scripts/uninstall.sh: switch launch at login off, then exit without showing anything.
        if CommandLine.arguments.contains("--unregister-login-item") {
            try? SMAppService.mainApp.unregister()
            exit(0)
        }
        #if TEST_HOOKS
        // Test hook: `--login-item on|off|status` changes or reads launch at login, prints the status, exits.
        if let i = CommandLine.arguments.firstIndex(of: "--login-item"), i + 1 < CommandLine.arguments.count {
            let s = SMAppService.mainApp, arg = CommandLine.arguments[i + 1]
            var err = ""
            do { if arg == "on" { try s.register() } else if arg == "off" { try s.unregister() } } catch { err = " error=\(error.localizedDescription)" }
            let names = [0: "notRegistered", 1: "enabled", 2: "requiresApproval", 3: "notFound"]
            print("login-item \(arg): status=\(s.status.rawValue) \(names[s.status.rawValue] ?? "?")\(err) bundle=\(Bundle.main.bundlePath)")
            exit(err.isEmpty ? 0 : 1)
        }
        #endif
        // Two copies would shade twice, and quitting one would leave the other's shade. The older one stays.
        if TestHooks.value("SUITE") == nil, let id = Bundle.main.bundleIdentifier,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0.processIdentifier < getpid() }) {
            other.activate()
            exit(0)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let d = AppDelegate()
        delegate = d
        app.delegate = d
        app.mainMenu = makeMenu(model: d.model)
        app.run()
    }

    @MainActor static func backToNormal(_ model: AppModel) -> NSMenuItem {
        let item = NSMenuItem(title: "Back to Normal", action: #selector(AppModel.backToNormal), keyEquivalent: "")
        item.target = model
        return item
    }

    @MainActor static func makeMenu(model: AppModel) -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            top.submenu = menu
            main.addItem(top)
        }
        let settings = NSMenuItem(title: "Settings…", action: #selector(AppModel.showSettings), keyEquivalent: ",")
        settings.target = model
        add("Lampdown", [
            NSMenuItem(title: "About Lampdown", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""),
            .separator(), settings, .separator(), backToNormal(model), .separator(),
            NSMenuItem(title: "Hide Lampdown", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"),
            NSMenuItem(title: "Quit Lampdown", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"),
        ])
        add("Window", [NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")])
        return main
    }
}

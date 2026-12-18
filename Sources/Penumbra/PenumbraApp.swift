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
                Slider(value: Binding(get: { shade.level(for: d.id) }, set: { shade.setLevel($0, for: d.id) }),
                       in: 0...0.9, step: Shade.step).frame(width: 220)
            }
            Toggle("Launch at login", isOn: Binding(get: { login.enabled }, set: { login.set($0) }))
            if let e = login.lastError { Text(e).font(.caption).foregroundStyle(.red) }
            Text("⌃⌥⌘ ↓ dim · ↑ brighten · S on/off · 0 off · P this panel").font(.caption).foregroundStyle(.secondary)
            Divider()
            Button("Quit Penumbra") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
        }
        .padding(12)
    }
}

@MainActor
final class AppModel: ObservableObject {
    let shade = Shade()
    let login = LoginItem()
    private var hotkeys: Hotkeys?
    private var panel: NSPanel?

    private var traceCounts: [UInt: Int] = [:]
    private var traceMonitor: Any?
    private var traceWindows: [String: Int] = [:]

    init() {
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

    /// Fallback when the menu bar icon is hidden (a full menu bar drops items).
    func showPanel() {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 220),
                            styleMask: [.titled, .closable, .utilityWindow], backing: .buffered, defer: false)
            p.title = "Penumbra"
            p.isReleasedWhenClosed = false
            p.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1) // above the shade
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = NSHostingView(rootView: Controls(shade: shade, login: login))
            p.setContentSize(p.contentView!.fittingSize)
            p.center()
            panel = p
        }
        panel?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }
}
private let kVK_ANSI_0Code = 0x1D

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var model: AppModel?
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
        MenuBarExtra("Penumbra", systemImage: "circle.lefthalf.filled") {
            Controls(shade: model.shade, login: model.login)
        }
        .menuBarExtraStyle(.window)
    }
}

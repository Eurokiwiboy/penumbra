import XCTest
import AppKit
import SwiftUI
@testable import Lampdown

/// Draws the panel and the settings to PNG files without showing them. Runs only with LAMPDOWN_SNAPSHOTS=<folder>.
@MainActor
final class SnapshotTests: XCTestCase {
    func testDrawPanelAndSettings() throws {
        guard let path = ProcessInfo.processInfo.environment["LAMPDOWN_SNAPSHOTS"] else { throw XCTSkip("no folder given") }
        let dir = URL(fileURLWithPath: path); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let d = UserDefaults(suiteName: "lampdown.tests.\(UUID())")!
        d.set(true, forKey: "scheduleOn")
        d.set(Date.distantFuture.timeIntervalSinceReferenceDate, forKey: "scheduleHandled")  // no switch is ever due
        let shade = Shade(defaults: d)  // stays off, so nothing on the real screen changes
        XCTAssertFalse(shade.isOn)
        for (name, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            try draw(Controls(shade: shade), look, to: dir.appendingPathComponent("panel-\(name).png"))
            try draw(SettingsView(shade: shade, login: LoginItem()), look, to: dir.appendingPathComponent("settings-\(name).png"))
        }
    }

    /// The panel while it asks about a deep colour. Switches the real screen Red for a moment, so only where pixels are tested.
    func testDrawTheQuestion() throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["LAMPDOWN_SNAPSHOTS"], env["LAMPDOWN_PIXELS"] == "1" else { throw XCTSkip("covers the screen") }
        let shade = Shade(defaults: UserDefaults(suiteName: "lampdown.tests.\(UUID())")!)
        let before = NSHostingView(rootView: Controls(shade: shade)).fittingSize
        shade.pick(.red); defer { shade.panic() }
        XCTAssertEqual(NSHostingView(rootView: Controls(shade: shade)).fittingSize, before, "the panel keeps its size under a held slider")
        try draw(Controls(shade: shade), .darkAqua, to: URL(fileURLWithPath: path).appendingPathComponent("panel-question.png"))
    }

    private func draw(_ view: some View, _ look: NSAppearance.Name, to url: URL) throws {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: look)
        w.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
    }
}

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
            shade.tint = Tint(step: 50); try draw(Controls(shade: shade), look, to: dir.appendingPathComponent("panel-\(name)-50.png")); shade.tint = .red; try draw(Controls(shade: shade), look, to: dir.appendingPathComponent("panel-\(name)-60.png")); shade.tint = .neutral
            try draw(SettingsView(shade: shade, login: LoginItem()), look, to: dir.appendingPathComponent("settings-\(name).png"))
        }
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

import XCTest
import AppKit
@testable import Lampdown

/// Measures what reaches the screen for each shade colour, by taking a real screenshot over windows of plain colour.
/// Covers the screen for about half a minute, so it runs only with LAMPDOWN_PIXELS=1 (the clean Macs on GitHub).
@MainActor
final class PixelTests: XCTestCase {
    private struct RGB { var r, g, b: Double; var text: String { String(format: "(%.0f,%.0f,%.0f)", r, g, b) } }
    private let strips: [(String, NSColor)] = [("white", .white), ("grey", NSColor(deviceWhite: 0.5, alpha: 1)), ("black", .black),
                                              ("green", NSColor(deviceRed: 0, green: 1, blue: 0, alpha: 1)), ("blue", NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1))]

    func testColoursFilterTheScreen() throws {
        guard ProcessInfo.processInfo.environment["LAMPDOWN_PIXELS"] == "1" else { throw XCTSkip("covers the screen") }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.screens.first), f = screen.frame, width = f.width / CGFloat(strips.count)
        let backs = strips.enumerated().map { i, s in
            let w = NSWindow(contentRect: NSRect(x: f.minX + CGFloat(i) * width, y: f.minY, width: width, height: f.height),
                             styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.backgroundColor = s.1
            w.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
            w.orderFrontRegardless()
            return w
        }
        defer { backs.forEach { $0.orderOut(nil) } }
        let s = Shade(defaults: UserDefaults(suiteName: "lampdown.tests.\(UUID())")!)
        defer { s.windows.values.forEach { $0.orderOut(nil) } }
        s.windows.values.forEach { $0.sharingType = .readOnly }  // the real shade stays out of screenshots
        let id = Shade.uuid(of: screen)
        for level in [0, 0.3, 0.5, 0.9] {
            s.dim(to: level, for: id)
            var last: RGB?, plain = RGB(r: 0, g: 0, b: 0)
            // The named colours at every level, and the steps halfway between them at 30 %.
            for tint in stride(from: 0, through: 60, by: level == 0.3 ? 10 : 20).map(Tint.init(step:)) {
                s.pick(tint); s.endTrial()  // what the panel's slider and Keep button call, while the shade is on
                wait(0.7)
                let seen = try shoot("level \(level) \(tint.name)")
                let white = seen["white"]!, black = seen["black"]!
                if tint == .neutral { plain = white }
                XCTAssertEqual(white.r, plain.r, accuracy: 3, "\(tint.name) changes how far red light is dimmed at \(level)")
                XCTAssertLessThanOrEqual(max(black.r, black.g, black.b), 1, "\(tint.name) makes black glow at \(level)")
                if let last { XCTAssertGreaterThan(last.b - white.b, plain.r * 0.09, "\(tint.name) looks like the colour before it at \(level)") }
                last = white
                if tint == .red {
                    for (name, c) in seen { XCTAssertLessThanOrEqual(max(c.g, c.b), 1, "\(name) keeps green or blue in Red at \(level)") }
                    if level < 0.9 {
                        XCTAssertGreaterThan(seen["green"]!.r, 20, "green text vanishes on black at \(level)")
                        XCTAssertGreaterThan(seen["blue"]!.r, 8, "blue text vanishes on black at \(level)")
                    }
                }
            }
        }
        // No flicker: macOS 15 needs help to keep the filters steady.
        s.pick(.red); s.endTrial()
        for i in 1...8 {
            let level = i % 2 == 0 ? 0 : 0.3
            s.setLevel(level, for: id); wait(0.4)
            let seen = try shoot("steady \(i)")
            XCTAssertLessThanOrEqual(seen["black"]!.r, 1); XCTAssertEqual(seen["white"]!.r, 255 * (1 - level), accuracy: 3)
        }
        // A slow change passes through the colours in between and ends where it should.
        s.pick(.neutral); s.setLevel(0, for: id); wait(0.5)
        s.windows[id]!.show(true, tint: .red, level: 0.5, over: 4); wait(1.5)
        let midway = try shoot("midway to red")["white"]!
        XCTAssertTrue(midway.b > 10 && midway.b < 245, "no in-between colour: \(midway.text)")
        wait(4)
        let end = try shoot("after the slow change")["white"]!
        XCTAssertLessThanOrEqual(end.b, 1); XCTAssertEqual(end.r, 127, accuracy: 4)
        s.panic(); wait(0.3)
        XCTAssertEqual(try shoot("after clearing")["white"]!.b, 255, accuracy: 1)
    }

    private func wait(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }

    /// The colour in the middle of every strip, 0 to 255, in the screen's own numbers.
    private func shoot(_ name: String) throws -> [String: RGB] {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lampdown-\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-m", url.path]
        try p.run(); p.waitUntilExit()
        let rep = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: url)))
        XCTAssertEqual(rep.bitsPerSample, 8)
        var seen: [String: RGB] = [:]
        for (i, s) in strips.enumerated() {
            var c = [Int](repeating: 0, count: 5)
            rep.getPixel(&c, atX: Int((Double(i) + 0.5) * Double(rep.pixelsWide) / Double(strips.count)), y: rep.pixelsHigh / 2)
            seen[s.0] = RGB(r: Double(c[0]), g: Double(c[1]), b: Double(c[2]))
        }
        print("PIXELS \(name): " + strips.map { "\($0.0) \(seen[$0.0]!.text)" }.joined(separator: " "))
        return seen
    }
}

import XCTest
import AppKit
@testable import Lampdown

/// Measures what reaches the screen for each shade colour, by taking a real screenshot over a white and a black window.
/// Covers the screen for a few seconds, so it runs only with LAMPDOWN_PIXELS=1 (the clean Macs on GitHub).
@MainActor
final class PixelTests: XCTestCase {
    private struct RGB { var r, g, b: Double; var text: String { String(format: "(%.0f, %.0f, %.0f)", r, g, b) } }

    func testEachColourIsVisibleOnTheScreen() throws {
        guard ProcessInfo.processInfo.environment["LAMPDOWN_PIXELS"] == "1" else { throw XCTSkip("covers the screen") }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let halves = [NSColor.white, .black].enumerated().map { i, colour in
            let f = screen.frame
            let w = NSWindow(contentRect: NSRect(x: f.minX + CGFloat(i) * f.width / 2, y: f.minY, width: f.width / 2, height: f.height),
                             styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.backgroundColor = colour
            w.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
            w.orderFrontRegardless()
            return w
        }
        defer { halves.forEach { $0.orderOut(nil) } }
        let s = Shade(defaults: UserDefaults(suiteName: "lampdown.tests.\(UUID())")!)
        defer { s.windows.values.forEach { $0.orderOut(nil) } }
        s.windows.values.forEach { $0.sharingType = .readOnly }  // the real shade stays out of screenshots
        let id = Shade.uuid(of: screen)
        for (level, warmGap, amberGap) in [(0.1, 6.0, 12.0), (0.3, 15, 30), (0.5, 12, 24), (0.9, 3, 6)] {
            s.dim(to: level, for: id)
            var gap: [Tint: Double] = [:], plain = 0.0
            for tint in Tint.allCases {
                s.pick(tint)  // what the panel's buttons call, while the shade is on
                RunLoop.main.run(until: Date().addingTimeInterval(1))
                let (white, black) = try shoot()
                print("PIXELS level \(level) \(tint.rawValue): white \(white.text) black \(black.text)")
                gap[tint] = white.r - white.b
                if tint == .neutral { plain = white.r }
                XCTAssertEqual(white.r, plain, accuracy: 8, "\(tint) changes how far white is dimmed at \(level)")
            }
            XCTAssertEqual(gap[.neutral]!, 0, accuracy: 3, "neutral has a colour at \(level)")
            XCTAssertGreaterThan(gap[.warm]!, warmGap, "warm looks neutral at \(level)")
            XCTAssertGreaterThan(gap[.amber]!, amberGap, "amber looks neutral at \(level)")
        }
    }

    /// The colours in the middle of the white half and of the black half, in sRGB, 0 to 255.
    private func shoot() throws -> (RGB, RGB) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lampdown-\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-m", url.path]
        try p.run(); p.waitUntilExit()
        let rep = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: url)))
        func at(_ x: Double) throws -> RGB {
            let c = try XCTUnwrap(rep.colorAt(x: Int(Double(rep.pixelsWide) * x), y: rep.pixelsHigh / 2)?.usingColorSpace(.sRGB))
            return RGB(r: c.redComponent * 255, g: c.greenComponent * 255, b: c.blueComponent * 255)
        }
        return (try at(0.25), try at(0.75))
    }
}

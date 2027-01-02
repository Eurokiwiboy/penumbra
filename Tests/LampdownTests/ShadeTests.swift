import XCTest
import AppKit
import SwiftUI
@testable import Lampdown

@MainActor
final class ShadeTests: XCTestCase {
    private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "lampdown.tests.\(UUID())")! }

    func testEachDisplayKeepsItsOwnLevelAcrossARelaunch() throws {
        let d = freshDefaults()
        let a = Shade(defaults: d)
        let first = try XCTUnwrap(a.displays.first).id
        a.setLevel(0.42, for: first)
        a.setLevel(0.75, for: "other-display")
        a.isOn = false
        let b = Shade(defaults: d)
        XCTAssertEqual(b.level(for: first), 0.4, accuracy: 1e-9)
        XCTAssertEqual(b.level(for: "other-display"), 0.75, accuracy: 1e-9)
        XCTAssertFalse(b.isOn)
    }

    func testMovingASliderSwitchesTheShadeOn() throws {
        let s = Shade(defaults: freshDefaults())
        let id = try XCTUnwrap(s.displays.first).id
        XCTAssertFalse(s.isOn)
        s.dim(to: 0.5, for: id)
        XCTAssertTrue(s.isOn)
        XCTAssertEqual(s.level(for: id), 0.5, accuracy: 1e-9)
    }

    func testPanelIsLargeEnoughForItsControls() throws {
        let panel = AppModel.makePanel(Controls(shade: Shade(defaults: freshDefaults())))
        let view = try XCTUnwrap(panel.contentView)
        let needed = NSHostingView(rootView: Controls(shade: Shade(defaults: freshDefaults()))).fittingSize
        print("panel content \(view.frame.size), controls need \(needed)")
        XCTAssertGreaterThan(needed.height, 150)
        XCTAssertGreaterThanOrEqual(view.frame.height + 0.5, needed.height, "the panel cuts off its controls")
        XCTAssertGreaterThanOrEqual(view.frame.width + 0.5, needed.width)
    }

    func testOldSingleLevelSeedsNewDisplays() {
        let d = freshDefaults(); d.set(0.6, forKey: "level")
        XCTAssertEqual(Shade(defaults: d).level(for: "never-seen"), 0.6, accuracy: 1e-9)
    }

    func testShortcutActionsStepAndClampEveryDisplay() throws {
        let s = Shade(defaults: freshDefaults())
        let id = try XCTUnwrap(s.displays.first).id
        s.setLevel(0.85, for: id); s.dimmer(); s.dimmer()
        XCTAssertEqual(s.level(for: id), 0.9, accuracy: 1e-9)
        s.brighter(); XCTAssertEqual(s.level(for: id), 0.85, accuracy: 1e-9)
        s.isOn = false; s.dimmer(); XCTAssertTrue(s.isOn, "dimming turns the shade back on")
        s.toggle(); XCTAssertFalse(s.isOn)
        s.panic(); XCTAssertTrue(s.displays.allSatisfy { s.level(for: $0.id) == 0 })
        s.brighter(); XCTAssertEqual(s.level(for: id), 0)
    }

    func testScreenChangeNotificationRebuildsWithinTwoSeconds() {
        let s = Shade(defaults: freshDefaults())
        let before = s.rebuildCount
        let t0 = Date()
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let done = expectation(description: "rebuilt")
        Task { @MainActor in
            while s.rebuildCount == before && Date().timeIntervalSince(t0) < 2 { try? await Task.sleep(for: .milliseconds(10)) }
            done.fulfill()
        }
        wait(for: [done], timeout: 3)
        XCTAssertGreaterThan(s.rebuildCount, before)
        XCTAssertLessThan(s.lastRebuild.timeIntervalSince(t0), 2)
        XCTAssertEqual(s.displays.count, NSScreen.screens.count)
    }

    /// What the eye gets: white and black content under the cover, 0 to 1 per channel.
    private func seen(_ tint: Tint, _ level: Double, over content: Double) -> [Double] {
        let c = tint.cover(at: level), rgb = [c.color.redComponent, c.color.greenComponent, c.color.blueComponent]
        return rgb.map { content * (1 - c.opacity) + Double($0) * c.opacity }
    }

    func testColoursTintWithoutChangingHowFarWhiteIsDimmed() {
        for step in 1...18 {
            let level = Double(step) * 0.05
            let warm = seen(.warm, level, over: 1), amber = seen(.amber, level, over: 1)
            XCTAssertEqual(Tint.neutral.cover(at: level).opacity, level, accuracy: 1e-9)
            for (name, white) in [("warm", warm), ("amber", amber)] {
                XCTAssertEqual(white[0], 1 - level, accuracy: 1e-6, "\(name) changes the dimming at \(level)")
                XCTAssertTrue(white[0] > white[1] && white[1] > white[2], "\(name) is not warm at \(level)")
            }
            XCTAssertGreaterThan((warm[0] - warm[2]) / warm[0], 0.025, "warm looks neutral at \(level)")
            XCTAssertGreaterThan(warm[2] - amber[2], 0.015, "amber looks like warm at \(level)")
            // Dark areas glow a little; text must stay readable on them.
            XCTAssertLessThan(seen(.amber, level, over: 0)[0], 0.2)
            XCTAssertLessThan(Tint.amber.cover(at: level).opacity, 0.97, "the screen must never go fully dark")
        }
        XCTAssertEqual(Tint.amber.cover(at: 0).opacity, 0, "0 % leaves the screen alone")
    }

    func testPickingAColourShowsAtOnce() throws {
        let s = Shade(defaults: freshDefaults())
        let id = try XCTUnwrap(s.displays.first).id, w = try XCTUnwrap(s.windows[id])
        s.pick(.neutral); XCTAssertFalse(s.isOn, "Neutral switches nothing on")
        s.pick(.amber); XCTAssertTrue(s.isOn)
        XCTAssertEqual(w.backgroundColor, Tint.amber.cover(at: 0.3).color)
        s.pick(.warm); XCTAssertEqual(w.backgroundColor, Tint.warm.cover(at: 0.3).color)
        s.setLevel(0.6, for: id); XCTAssertEqual(w.backgroundColor, Tint.warm.cover(at: 0.6).color, "the colour follows the slider")
        s.panic(); XCTAssertEqual(w.alphaValue, 0, "the way out clears a tinted shade too")
        XCTAssertEqual(s.status, "On at 0 %, so nothing shows")
        s.pick(.amber); XCTAssertEqual(s.level(for: id), Shade.defaultLevel, "a colour picked at 0 % must be visible")
        XCTAssertEqual(s.status, "On")
        s.pick(.neutral); XCTAssertEqual(w.backgroundColor, .black); XCTAssertEqual(s.level(for: id), 0.3)
    }
}

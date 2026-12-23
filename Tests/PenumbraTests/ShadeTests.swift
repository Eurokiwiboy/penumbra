import XCTest
import AppKit
import SwiftUI
@testable import Penumbra

@MainActor
final class ShadeTests: XCTestCase {
    private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "penumbra.tests.\(UUID())")! }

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
        let panel = AppModel.makePanel(shade: Shade(defaults: freshDefaults()), login: LoginItem())
        let view = try XCTUnwrap(panel.contentView)
        let needed = NSHostingView(rootView: Controls(shade: Shade(defaults: freshDefaults()), login: LoginItem())).fittingSize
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
}

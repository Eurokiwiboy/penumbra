import XCTest
import AppKit
@testable import Penumbra

@MainActor
final class ShadeTests: XCTestCase {
    func testLevelAndOnStateSurviveARelaunch() {
        let d = UserDefaults(suiteName: "penumbra.tests.\(UUID())")!
        let a = Shade(defaults: d)
        a.level = 0.42; a.isOn = false
        let b = Shade(defaults: d)
        XCTAssertEqual(b.level, 0.4, accuracy: 1e-9)
        XCTAssertFalse(b.isOn)
    }

    func testShortcutActionsStepAndClamp() {
        let s = Shade(defaults: UserDefaults(suiteName: "penumbra.tests.\(UUID())")!)
        s.level = 0.85; s.dimmer(); s.dimmer()
        XCTAssertEqual(s.level, 0.9, accuracy: 1e-9)
        s.brighter(); XCTAssertEqual(s.level, 0.85, accuracy: 1e-9)
        s.isOn = false; s.dimmer(); XCTAssertTrue(s.isOn, "dimming turns the shade back on")
        s.toggle(); XCTAssertFalse(s.isOn)
        s.panic(); XCTAssertEqual(s.level, 0)
        s.brighter(); XCTAssertEqual(s.level, 0)
    }
}

import XCTest
import AppKit
@testable import Lampdown

final class MenuBarCheckTests: XCTestCase {
    let builtin = NSRect(x: 0, y: 0, width: 2056, height: 1329)
    let samsung = NSRect(x: -3840, y: 0, width: 3840, height: 2160)

    func testItemInAMenuBarCounts() {
        XCTAssertTrue(AppModel.itemOnScreen(windows: [(NSRect(x: -1225, y: 2130, width: 40, height: 30), true)], screens: [builtin, samsung]))
        XCTAssertFalse(AppModel.itemOnScreen(windows: [(NSRect(x: -1225, y: 900, width: 40, height: 30), true)], screens: [samsung]), "on screen but not in the menu bar")
    }

    func testParkedBelowTheScreenDoesNotCount() {  // the built-in copy seen in P8: y = -39
        XCTAssertFalse(AppModel.itemOnScreen(windows: [(NSRect(x: 0, y: -39, width: 40, height: 39), true)], screens: [builtin, samsung]))
    }

    func testCoveredOrNoWindowDoesNotCount() {
        XCTAssertFalse(AppModel.itemOnScreen(windows: [(NSRect(x: -1225, y: 2130, width: 40, height: 30), false)], screens: [samsung]))
        XCTAssertFalse(AppModel.itemOnScreen(windows: [], screens: [samsung]))
    }
}

@MainActor
final class FirstRunTests: XCTestCase {
    private func suite() -> UserDefaults { UserDefaults(suiteName: "lampdown.tests.\(UUID())")! }

    func testFirstRunStartsOffAndEndsWhenSwitchedOn() {
        let d = suite()
        let a = Shade(defaults: d)
        XCTAssertTrue(a.isFirstRun)
        XCTAssertFalse(a.isOn)
        XCTAssertTrue(Shade(defaults: d).isFirstRun, "still first run until switched on")
        a.isOn = true
        let b = Shade(defaults: d)
        XCTAssertFalse(b.isFirstRun)
        XCTAssertTrue(b.isOn)
    }

    func testExistingSettingsAreNotAFirstRun() {
        let d = suite()
        d.set(true, forKey: "isOn")  // a user from before firstRunDone existed
        let s = Shade(defaults: d)
        XCTAssertFalse(s.isFirstRun)
        XCTAssertTrue(s.isOn)
    }
}

import XCTest
import AppKit
@testable import Lampdown

final class ScheduleTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2027, month: 1, day: day, hour: h, minute: m))! }
    private let night = Schedule(enabled: true, start: 21 * 60, end: 7 * 60)

    func testLastSwitchAcrossMidnight() {
        XCTAssertEqual(night.boundary(.backward, of: at(5, 2), calendar: cal), .init(date: at(4, 21), turnsOn: true))
        XCTAssertEqual(night.boundary(.backward, of: at(5, 12), calendar: cal), .init(date: at(5, 7), turnsOn: false))
        XCTAssertEqual(night.boundary(.backward, of: at(5, 21), calendar: cal), .init(date: at(5, 21), turnsOn: true), "due exactly now")
    }

    func testNextSwitch() {
        XCTAssertEqual(night.boundary(.forward, of: at(5, 12), calendar: cal), .init(date: at(5, 21), turnsOn: true))
        XCTAssertEqual(night.boundary(.forward, of: at(5, 22), calendar: cal), .init(date: at(6, 7), turnsOn: false))
    }

    func testOffOrEqualTimesDoNothing() {
        XCTAssertNil(Schedule(enabled: false).boundary(.forward, of: at(5, 12), calendar: cal))
        XCTAssertNil(Schedule(enabled: true, start: 60, end: 60).boundary(.forward, of: at(5, 12), calendar: cal))
    }
}

@MainActor
final class ShadeScheduleTests: XCTestCase {
    private func suite() -> UserDefaults { UserDefaults(suiteName: "lampdown.tests.\(UUID())")! }
    /// A time on a day after today, so it is later than any switch the shade handled when it was created.
    private func day(_ n: Int, _ h: Int) -> Date {
        let d = Calendar.current.date(byAdding: .day, value: n, to: Date())!
        return Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: d)!
    }

    func testScheduleSwitchesAndLeavesManualChangesAlone() {
        let d = suite()
        d.set(true, forKey: "scheduleOn"); d.set(21 * 60, forKey: "scheduleStart"); d.set(7 * 60, forKey: "scheduleEnd")
        let s = Shade(defaults: d)
        s.followSchedule(now: day(2, 22)); XCTAssertTrue(s.isOn)
        XCTAssertEqual(s.status, "On until 07:00")
        s.isOn = false
        s.followSchedule(now: day(2, 23)); XCTAssertFalse(s.isOn, "switched off by hand stays off until the next switch")
        s.isOn = true
        s.followSchedule(now: day(3, 8)); XCTAssertFalse(s.isOn)
        XCTAssertEqual(s.status, "Off until 21:00")
        s.isOn = true
        s.followSchedule(now: day(3, 9)); XCTAssertTrue(s.isOn, "switched on by hand stays on")
    }

    func testScheduleAndColourAreRemembered() {
        let d = suite()
        let s = Shade(defaults: d)
        s.schedule = Schedule(enabled: true, start: 100, end: 200); s.tint = .amber
        let b = Shade(defaults: d)
        XCTAssertEqual(b.schedule, Schedule(enabled: true, start: 100, end: 200))
        XCTAssertEqual(b.tint, .amber)
        XCTAssertEqual(b.windows.values.first?.backgroundColor, Tint.amber.cover(at: Shade.defaultLevel).color)
    }

    func testDamagedScheduleTimesFallBack() {
        let d = suite(); d.set(9999, forKey: "scheduleStart"); d.set(-5, forKey: "scheduleEnd")
        XCTAssertEqual(Shade(defaults: d).schedule, Schedule())
    }

    func testShadeMayEnterFullScreenSpacesAndNeverTakesClicks() throws {
        let w = try XCTUnwrap(Shade(defaults: suite()).windows.values.first)
        XCTAssertTrue(w.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(w.collectionBehavior.contains(Shade.everywhere))
        XCTAssertTrue(w.ignoresMouseEvents)
        XCTAssertFalse(w.hidesOnDeactivate)
        XCTAssertEqual(w.level, .screenSaver)
    }

    func testRebuildKeepsTheSameWindows() {
        let s = Shade(defaults: suite())
        let before = s.windows.mapValues(ObjectIdentifier.init)
        s.rebuild()
        XCTAssertFalse(before.isEmpty)
        XCTAssertEqual(s.windows.mapValues(ObjectIdentifier.init), before, "a rebuild must not take the shade down")
    }
}

final class MigrationTests: XCTestCase {
    private func suite() -> UserDefaults { UserDefaults(suiteName: "lampdown.tests.\(UUID())")! }

    func testCopiesOldSettingsOnce() {
        let d = suite()
        let old: [String: Any] = ["levels": ["a": 0.4], "isOn": true, "firstRunDone": true, "NSWindow Frame": "x"]
        XCTAssertTrue(Migration.run(from: old, to: d))
        XCTAssertEqual(d.dictionary(forKey: "levels") as? [String: Double], ["a": 0.4])
        XCTAssertTrue(d.bool(forKey: "isOn"))
        XCTAssertNil(d.object(forKey: "NSWindow Frame"))
        d.set(false, forKey: "isOn")
        XCTAssertFalse(Migration.run(from: old, to: d))
        XCTAssertFalse(d.bool(forKey: "isOn"))
    }

    func testNothingToCopyOrAlreadyInUse() {
        XCTAssertFalse(Migration.run(from: nil, to: suite()))
        let d = suite(); d.set(false, forKey: "isOn")
        XCTAssertFalse(Migration.run(from: ["isOn": true], to: d))
        XCTAssertFalse(d.bool(forKey: "isOn"))
    }
}

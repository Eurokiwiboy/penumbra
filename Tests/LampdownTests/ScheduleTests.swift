import XCTest
import AppKit
@testable import Lampdown

final class ScheduleTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2027, month: 1, day: day, hour: h, minute: m))! }
    private let night = Schedule(enabled: true, start: 21 * 60, end: 7 * 60)

    func testLastSwitchAcrossMidnight() {
        XCTAssertEqual(night.boundary(.backward, of: at(5, 2), calendar: cal), .init(date: at(4, 21), to: .on))
        XCTAssertEqual(night.boundary(.backward, of: at(5, 12), calendar: cal), .init(date: at(5, 7), to: .off))
        XCTAssertEqual(night.boundary(.backward, of: at(5, 21), calendar: cal), .init(date: at(5, 21), to: .on), "due exactly now")
    }

    func testNextSwitch() {
        XCTAssertEqual(night.boundary(.forward, of: at(5, 12), calendar: cal), .init(date: at(5, 21), to: .on))
        XCTAssertEqual(night.boundary(.forward, of: at(5, 22), calendar: cal), .init(date: at(6, 7), to: .off))
    }

    func testRedTimeHasToFallInsideTheEvening() {
        func s(_ late: Int) -> Schedule { Schedule(enabled: true, start: 21 * 60, end: 7 * 60, lateOn: true, late: late * 60) }
        XCTAssertTrue(s(23).usesRed); XCTAssertTrue(s(1).usesRed, "after midnight")
        for bad in [12, 7, 21, 20] { XCTAssertFalse(s(bad).usesRed, "\(bad):00") }
        XCTAssertEqual(s(1).boundary(.backward, of: at(5, 2), calendar: cal), .init(date: at(5, 1), to: .red))
        XCTAssertEqual(s(12).boundary(.backward, of: at(5, 13), calendar: cal), .init(date: at(5, 7), to: .off), "a time outside is ignored")
        XCTAssertEqual(s(1).boundary(.backward, of: at(5, 2), only: .on, calendar: cal), .init(date: at(4, 21), to: .on))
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
        XCTAssertNil(b.pausedFor)
    }

    private func redNight() -> UserDefaults {
        let d = suite()
        d.set(true, forKey: "scheduleOn"); d.set(21 * 60, forKey: "scheduleStart"); d.set(7 * 60, forKey: "scheduleEnd")
        d.set(true, forKey: "scheduleLateOn"); d.set(23 * 60, forKey: "scheduleLate"); d.set("warm", forKey: "tint")
        d.set(day(1, 12).timeIntervalSinceReferenceDate, forKey: "scheduleHandled")  // all quiet until tomorrow noon
        return d
    }

    func testLateNightTurnsRedAndTheMorningBringsTheColourBack() {
        let d = redNight(), s = Shade(defaults: d)
        s.followSchedule(now: day(1, 22)); XCTAssertTrue(s.isOn); XCTAssertEqual(s.tint, .warm)
        s.followSchedule(now: day(1, 23)); XCTAssertTrue(s.isOn); XCTAssertEqual(s.tint, .red)
        let again = Shade(defaults: d)  // the app restarts in the night
        XCTAssertEqual(again.tint, .warm, "a restart is a way out of Red, also in the Red hours")
        again.followSchedule(now: day(2, 8)); XCTAssertFalse(again.isOn); XCTAssertEqual(again.tint, .warm)
    }

    func testLateNightRespectsAShadeSwitchedOffByHand() {
        let s = Shade(defaults: redNight())
        s.followSchedule(now: day(1, 22)); s.isOn = false
        s.followSchedule(now: day(1, 23)); XCTAssertFalse(s.isOn, "off by hand stays off"); XCTAssertEqual(s.tint, .warm, "nor does Red wait for the next dim")
    }

    func testWakingAfterTheRedTimeSwitchesOnInRed() {
        let s = Shade(defaults: redNight())
        s.followSchedule(now: day(1, 23)); XCTAssertTrue(s.isOn, "the Mac slept through 21:00"); XCTAssertEqual(s.tint, .red)
    }

    func testSleepingThroughTheMorningStillBringsTheColourBack() {
        let s = Shade(defaults: redNight())
        s.followSchedule(now: day(1, 23)); s.followSchedule(now: day(2, 22))
        XCTAssertTrue(s.isOn); XCTAssertEqual(s.tint, .warm)
    }

    func testAColourPickedByHandInTheRedHoursIsKept() {
        let s = Shade(defaults: redNight())
        s.followSchedule(now: day(1, 23)); s.pick(.amber)
        s.followSchedule(now: day(2, 8)); XCTAssertFalse(s.isOn); XCTAssertEqual(s.tint, .amber)
    }

    func testPlayingWithTheSliderInTheRedHoursKeepsTheEveningColour() {
        let s = Shade(defaults: redNight())
        s.followSchedule(now: day(1, 23)); s.pick(Tint(step: 50)); s.pick(.red)
        s.followSchedule(now: day(2, 8)); XCTAssertEqual(s.tint, .warm)
    }

    func testAnInBetweenColourComesBackInTheMorning() {
        let d = redNight(); d.set(33, forKey: "colour")
        Shade(defaults: d).followSchedule(now: day(1, 23))
        let again = Shade(defaults: d); XCTAssertEqual(again.tint.step, 33)
        again.followSchedule(now: day(2, 8)); XCTAssertEqual(again.tint.step, 33)
    }

    func testTheMorningFadesOutSlowlyAlsoFromRed() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let s = Shade(defaults: redNight()), w = try XCTUnwrap(s.windows.values.first)
        s.followSchedule(now: day(1, 23).addingTimeInterval(600)); RunLoop.main.run(until: Date().addingTimeInterval(0.8))  // a late wake fades in quickly
        s.followSchedule(now: day(2, 7))
        let fade = try XCTUnwrap(w.dark.animation(forKey: "opacity") as? CABasicAnimation)
        XCTAssertEqual(fade.duration, Shade.slowFade)
        XCTAssertEqual((fade.fromValue as? NSNumber)?.doubleValue ?? 0, Shade.defaultLevel, accuracy: 0.02, "no jump at the start")
        XCTAssertTrue(w.isVisible)
        s.panic(); XCTAssertFalse(w.isVisible, "the way out works during a slow fade")
    }

    func testTheClockAnswersAnOpenQuestion() {
        let s = Shade(defaults: redNight())
        s.followSchedule(now: day(1, 22)); s.pick(.red)
        s.followSchedule(now: day(1, 23)); XCTAssertNil(s.trialEnds); XCTAssertEqual(s.tint, .red, "the schedule asked for Red")
        s.followSchedule(now: day(2, 8)); XCTAssertEqual(s.tint, .warm)
    }

    func testSwitchingTheRedTimeOffBringsTheColourBack() {
        let s = Shade(defaults: redNight())
        s.followSchedule(now: day(1, 23)); s.schedule.lateOn = false
        XCTAssertEqual(s.tint, .warm)
    }

    func testEditingTheTimesAfterSwitchingOffLeavesTheScreenAlone() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date()), now = c.hour! * 60 + c.minute!
        func m(_ x: Int) -> Int { (now + x + 1440) % 1440 }
        let s = Shade(defaults: suite())
        s.schedule = Schedule(enabled: true, start: m(-60), end: m(120)); XCTAssertTrue(s.isOn, "a new schedule that covers this moment starts")
        s.panic(); s.schedule.end = m(121); XCTAssertFalse(s.isOn, "the way out holds while the times are edited")
        s.schedule.late = m(-30); s.schedule.lateOn = true; XCTAssertFalse(s.isOn); XCTAssertEqual(s.tint, .neutral)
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
        XCTAssertEqual(w.sharingType, .none, "screenshots stay clear")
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

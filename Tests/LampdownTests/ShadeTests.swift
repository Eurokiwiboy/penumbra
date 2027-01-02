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

    /// The state a shade window has been told to reach.
    private func look(_ w: ShadeWindow) -> String {
        "\(w.isVisible ? "on" : "off") dark \(String(format: "%.2f", w.dark.opacity)) filter \(w.colour.isHidden ? "none" : "\(w.colour.backgroundColor!.components!.prefix(3).map { ($0 * 100).rounded() / 100 })")\(w.grey.opacity > 0 ? " grey" : "")"
    }
    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(Shade.fadeTime + 0.3)) }

    func testEveryColourStepTakesOutMoreGreenAndBlue() {
        let steps = (0...60).map { Tint(step: $0).left }
        for (a, b) in zip(steps, steps.dropFirst()) { XCTAssertGreaterThan(a.green, b.green); XCTAssertGreaterThan(a.blue, b.blue) }
        for s in Tint.stops { XCTAssertEqual(s.tint.left.green, s.green); XCTAssertEqual(s.tint.left.blue, s.blue); XCTAssertEqual(s.tint.name, s.name) }
        XCTAssertEqual(Tint.red.left.green + Tint.red.left.blue, 0); XCTAssertEqual(Tint.red.grey, 1); XCTAssertEqual(Tint.amber.grey, 0)
    }

    func testTheColourSliderLandsOnNamesAndBetweenThem() {
        XCTAssertEqual(Tint(slider: 0.98), .red); XCTAssertEqual(Tint(slider: 0.02), .neutral); XCTAssertEqual(Tint(slider: 0.35), .warm)
        XCTAssertEqual(Tint(slider: 0.5).name, "Warm to Amber"); XCTAssertEqual(Tint(slider: 0.9).name, "Amber to Red")
        for bad in [Double.nan, .infinity, -3] { XCTAssertEqual(Tint(slider: bad), .neutral) }
        XCTAssertEqual(Tint(slider: 7), .red); XCTAssertEqual(Tint(step: 999), .red)
        for n in 0...60 { XCTAssertLessThanOrEqual(abs(Tint(slider: Tint(step: n).slider).step - n), 2, "the knob stays where it was put") }
    }

    func testTheColourIsSavedAndOldOnesAreRead() {
        let d = freshDefaults(), s = Shade(defaults: d)
        s.pick(Tint(step: 30)); XCTAssertEqual(Shade(defaults: d).tint.step, 30)
        for stop in Tint.stops where stop.tint != .red {
            let old = freshDefaults(); old.set(stop.name.lowercased(), forKey: "tint")
            XCTAssertEqual(Shade(defaults: old).tint, stop.tint, "saved by 0.5")
        }
        let broken = freshDefaults(); broken.set("mauve", forKey: "colour"); broken.set([1], forKey: "tint")
        XCTAssertEqual(Shade(defaults: broken).tint, .neutral)
    }

    func testPickingAColourShowsAtOnceAndTheWayOutClearsIt() throws {
        let s = Shade(defaults: freshDefaults())
        let id = try XCTUnwrap(s.displays.first).id, w = try XCTUnwrap(s.windows[id])
        XCTAssertFalse(w.isVisible, "an unused shade has no window on the screen")
        s.pick(.neutral); XCTAssertFalse(s.isOn, "Neutral switches nothing on")
        s.pick(.amber); settle(); XCTAssertEqual(look(w), "on dark 0.30 filter [1.0, 0.58, 0.22]")
        s.pick(.red); XCTAssertEqual(look(w), "on dark 0.30 filter [1.0, 0.0, 0.0] grey")
        s.setLevel(0, for: id); XCTAssertEqual(look(w), "on dark 0.00 filter [1.0, 0.0, 0.0] grey", "a colour shows at 0 % too")
        XCTAssertEqual(s.status, "On")
        s.pick(.neutral); XCTAssertEqual(look(w), "on dark 0.00 filter none"); XCTAssertEqual(s.status, "On at 0 %, so nothing shows")
        s.pick(.red); s.setLevel(0.9, for: id); s.panic()
        XCTAssertEqual(look(w), "off dark 0.00 filter none", "the way out works at once, also from Red"); XCTAssertFalse(s.isOn)
    }

    func testSwitchingOffRemovesTheWindowAndAQuickSecondThoughtKeepsIt() throws {
        let s = Shade(defaults: freshDefaults()), w = try XCTUnwrap(s.windows.values.first)
        s.isOn = true; XCTAssertTrue(w.isVisible)
        s.isOn = false; s.isOn = true; settle(); XCTAssertEqual(look(w), "on dark 0.30 filter none")
        s.isOn = false; settle(); XCTAssertFalse(w.isVisible)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        settle(); XCTAssertFalse(w.isVisible, "a Space change must not bring it back")
    }

    func testTheShadeStepsAsideForQuietApps() throws {
        let d = freshDefaults(), s = Shade(defaults: d), w = try XCTUnwrap(s.windows.values.first)
        s.pick(.red); s.followFront("com.apple.AppStore"); settle()
        XCTAssertFalse(w.isVisible); XCTAssertTrue(s.isOn); XCTAssertEqual(s.status, "Paused while App Store is in front")
        s.followFront("com.apple.finder"); XCTAssertTrue(w.isVisible); XCTAssertEqual(s.status, "On")
        s.quietApps["com.apple.finder"] = "Finder"; XCTAssertEqual(s.pausedFor, "Finder", "adding the app in front works at once")
        s.quietApps = [:]; XCTAssertNil(s.pausedFor)
        XCTAssertEqual(Shade(defaults: d).quietApps, [:], "an emptied list stays empty")
    }

    // MARK: Ways out (Elliott got stuck in Red on 2 January 2027)

    func testTheWayOutForgetsTheColour() throws {
        let s = Shade(defaults: freshDefaults()), w = try XCTUnwrap(s.windows.values.first)
        s.pick(.red); s.panic()
        XCTAssertEqual(s.tint, .neutral)
        s.dimmer(); settle()
        XCTAssertTrue(s.isOn); XCTAssertEqual(look(w), "on dark 0.05 filter none", "dimming again must not bring Red back")
    }

    func testARestartNeverOpensPastAmber() {
        for step in [41, 50, 60] {
            let d = freshDefaults(); d.set(step, forKey: "colour"); d.set(true, forKey: "isOn")
            XCTAssertEqual(Shade(defaults: d).tint, .neutral, "step \(step)")
        }
        let d = freshDefaults(); d.set(40, forKey: "colour"); XCTAssertEqual(Shade(defaults: d).tint, .amber, "Amber is readable, so it stays")
    }

    func testADeepColourGoesBackUnlessKept() throws {
        let s = Shade(defaults: freshDefaults())
        s.pick(.amber); XCTAssertNil(s.trialEnds, "Amber asks nothing"); s.pick(.neutral); s.isOn = false
        s.pick(.red); XCTAssertEqual(try XCTUnwrap(s.trialEnds).timeIntervalSinceNow, 15, accuracy: 1)
        s.pick(Tint(step: 50)); s.goBack()
        XCTAssertEqual(s.tint, .neutral); XCTAssertFalse(s.isOn, "as it was before"); XCTAssertNil(s.trialEnds)
        s.pick(.red); s.endTrial(); s.goBack(); XCTAssertEqual(s.tint, .red, "kept"); XCTAssertTrue(s.isOn)
        s.pick(Tint(step: 55)); XCTAssertNil(s.trialEnds, "asked once, not at every move")
        s.pick(.warm); s.pick(.red); s.toggle(); s.goBack(); XCTAssertFalse(s.isOn, "it never switches the shade on"); XCTAssertEqual(s.tint, .warm)
        s.pick(.red); s.pick(.warm); XCTAssertNil(s.trialEnds, "moving back by hand answers it")
    }

    func testTheTrialEndsByItself() {
        let s = Shade(defaults: freshDefaults())
        s.pick(.red); RunLoop.main.run(until: Date().addingTimeInterval(Shade.trialTime + 0.5))
        XCTAssertEqual(s.tint, .neutral); XCTAssertFalse(s.isOn)
    }

    func testAfterACrashTheShadeStartsOff() {
        let d = freshDefaults(); d.set(true, forKey: "isOn"); d.set(20, forKey: "colour"); d.set(0.9, forKey: "level")
        XCTAssertTrue(Shade(defaults: d).isOn)
        let s = Shade(defaults: d, afterCrash: true); XCTAssertFalse(s.isOn); XCTAssertEqual(s.tint, .neutral)
    }

    func testThePanelIsAboveTheShade() throws {
        let s = Shade(defaults: freshDefaults())
        XCTAssertGreaterThan(AppModel.makePanel(Controls(shade: s)).level.rawValue, try XCTUnwrap(s.windows.values.first).level.rawValue)
    }

    func testADamagedLevelCannotBlackOutTheScreen() {
        let d = freshDefaults(); d.set(["x": 1.0], forKey: "levels")
        XCTAssertLessThanOrEqual(Shade(defaults: d).level(for: "x"), 0.9)
    }

    func testHidingAppsDoesNotHideTheShade() throws {
        XCTAssertFalse(try XCTUnwrap(Shade(defaults: freshDefaults()).windows.values.first).canHide)
    }
}

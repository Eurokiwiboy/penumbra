import XCTest
@testable import Penumbra

final class ClampTests: XCTestCase {
    func testClampSnapsToFivePercentWithinRange() {
        XCTAssertEqual(Shade.clamp(-1), 0)
        XCTAssertEqual(Shade.clamp(0.93), 0.9)
        XCTAssertEqual(Shade.clamp(0.42), 0.4)
        XCTAssertEqual(Shade.clamp(0.43), 0.45)
        for step in 0...18 { XCTAssertEqual(Shade.clamp(Double(step) * 0.05), Double(step) / 20, accuracy: 1e-9) }
    }
}

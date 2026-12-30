import XCTest
@testable import PoECore

final class DataCoverageTests: XCTestCase {
    func testPoE2ClawBaseIsKnown() {
        XCTAssertEqual(TestData.gameData.matchBase("Crude Claw"), "Crude Claw")
        XCTAssertEqual(TestData.gameData.category(forBase: "Crude Claw"), "weapon.claw")
    }
}

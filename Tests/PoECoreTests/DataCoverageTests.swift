import XCTest
@testable import PoECore

final class DataCoverageTests: XCTestCase {
    func testPoE2ClawBaseIsKnown() {
        XCTAssertEqual(TestData.gameData.matchBase("Crude Claw"), "Crude Claw")
        XCTAssertEqual(TestData.gameData.category(forBase: "Crude Claw"), "weapon.claw")
    }

    func testNewPoE2StatIsKnown() {
        let match = TestData.gameData.matchStat("25% increased Trap Damage")
        XCTAssertEqual(match?.stats.first { $0.type == "explicit" }?.id, "explicit.stat_2941585404")
        XCTAssertEqual(match?.values, [25])
    }
}

import XCTest
@testable import PoECore

final class StatMetaTests: XCTestCase {
    let data = TestData.gameData
    let poe1Data = TestData.poe1Data

    func testVersionedMetadataLoaded() {
        XCTAssertEqual(data.statMetaVersion, 1)
        XCTAssertEqual(poe1Data.statMetaVersion, 1)
    }

    func testBetterDirectionByHashAcrossGroups() {
        XCTAssertEqual(data.meta(for: "explicit.stat_3299347043")?.better, .higher)
        XCTAssertEqual(data.meta(for: "implicit.stat_3299347043")?.better, .higher)
        XCTAssertEqual(data.meta(for: "explicit.stat_2250533757")?.better, .higher)
    }

    func testPoE1Metadata() {
        XCTAssertEqual(poe1Data.meta(for: "explicit.stat_2250533757")?.better, .higher)
    }

    func testUnknownStatHasNoMetadata() {
        XCTAssertNil(data.meta(for: "explicit.stat_0000000000"))
    }
}

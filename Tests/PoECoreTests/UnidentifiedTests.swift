import XCTest
@testable import PoECore

final class UnidentifiedFilterTests: XCTestCase {
    let data = TestData.gameData

    private func makeSearch(tier: Int) -> RareSearch {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = "accessory.amulet"
        item.unidentified = true
        item.properties["Unidentified Tier"] = String(tier)
        return RareQueryBuilder(data: data).build(item)
    }

    private func miscFilters(_ search: RareSearch) -> [String: Any] {
        guard let query = search.queryJSON()["query"] as? [String: Any],
              let filters = query["filters"] as? [String: Any],
              let misc = filters["misc_filters"] as? [String: Any],
              let values = misc["filters"] as? [String: Any]
        else {
            XCTFail("misc filters missing")
            return [:]
        }
        return values
    }

    func testUnidentifiedTierFilterDefaultsOn() {
        let search = makeSearch(tier: 5)
        XCTAssertEqual(search.unidentifiedTier, 5)
        XCTAssertTrue(search.useUnidentifiedTier)
        let misc = miscFilters(search)
        if let identified = misc["identified"] as? [String: Any] {
            XCTAssertEqual(identified["option"] as? String, "false")
        } else {
            XCTFail("identified filter missing")
        }
        if let tierFilter = misc["unidentified_tier"] as? [String: Any] {
            XCTAssertEqual((tierFilter["min"] as? NSNumber)?.intValue, 5)
        } else {
            XCTFail("unidentified_tier filter missing")
        }
    }

    func testUnidentifiedTierFilterCanBeDisabled() {
        var search = makeSearch(tier: 5)
        search.useUnidentifiedTier = false
        let misc = miscFilters(search)
        XCTAssertNil(misc["identified"])
        XCTAssertNil(misc["unidentified_tier"])
    }
}

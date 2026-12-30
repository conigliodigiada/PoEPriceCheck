import XCTest
@testable import PoECore

final class ItemFlagFilterTests: XCTestCase {
    let data = TestData.gameData

    private func search(rarity: Rarity, corrupted: Bool = false, mirrored: Bool = false, sanctified: Bool = false) -> RareSearch {
        var item = ParsedItem()
        item.rarity = rarity
        item.category = "armour.chest"
        item.corrupted = corrupted
        item.mirrored = mirrored
        item.sanctified = sanctified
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

    private func option(_ key: String, in misc: [String: Any]) -> String? {
        guard let filter = misc[key] as? [String: Any] else { return nil }
        return filter["option"] as? String
    }

    func testRareItemExcludesMirroredAndSanctified() {
        let misc = miscFilters(search(rarity: .rare))
        XCTAssertEqual(option("mirrored", in: misc), "false")
        XCTAssertEqual(option("sanctified", in: misc), "false")
    }

    func testMirroredItemGetsNoMirroredFilter() {
        let misc = miscFilters(search(rarity: .rare, mirrored: true))
        XCTAssertNil(option("mirrored", in: misc))
        XCTAssertEqual(option("sanctified", in: misc), "false")
    }

    func testSanctifiedItemGetsNoSanctifiedFilter() {
        let misc = miscFilters(search(rarity: .rare, sanctified: true))
        XCTAssertEqual(option("mirrored", in: misc), "false")
        XCTAssertNil(option("sanctified", in: misc))
    }

    func testCorruptedItemDoesNotExcludeSanctified() {
        let misc = miscFilters(search(rarity: .rare, corrupted: true))
        XCTAssertEqual(option("mirrored", in: misc), "false")
        XCTAssertNil(option("sanctified", in: misc))
    }

    func testUniqueItemGetsNoExclusions() {
        let misc = miscFilters(search(rarity: .unique))
        XCTAssertNil(option("mirrored", in: misc))
        XCTAssertNil(option("sanctified", in: misc))
    }

    func testExcludeFracturedAddsTradeFilter() {
        var s = search(rarity: .rare)
        s.excludeFractured = true
        XCTAssertEqual(option("fractured_item", in: miscFilters(s)), "false")
    }

    func testExcludeFracturedCanBeDisabled() {
        var s = search(rarity: .rare)
        s.excludeFractured = true
        s.excludeFractured = false
        XCTAssertNil(option("fractured_item", in: miscFilters(s)))
    }

    func testFracturedFilterIsOffByDefault() {
        XCTAssertNil(option("fractured_item", in: miscFilters(search(rarity: .rare))))
    }
}

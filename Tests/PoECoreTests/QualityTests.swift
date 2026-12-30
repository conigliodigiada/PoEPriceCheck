import XCTest
@testable import PoECore

final class QualityFilterTests: XCTestCase {
    let data = TestData.gameData

    private func search(rarity: Rarity, category: String, quality: Int) -> RareSearch {
        var item = ParsedItem()
        item.rarity = rarity
        item.category = category
        item.quality = quality
        return RareQueryBuilder(data: data).build(item)
    }

    private func qualityMin(_ search: RareSearch) -> Int? {
        guard let query = search.queryJSON()["query"] as? [String: Any],
              let filters = query["filters"] as? [String: Any],
              let typeFilters = filters["type_filters"] as? [String: Any],
              let typeFilterValues = typeFilters["filters"] as? [String: Any],
              let quality = typeFilterValues["quality"] as? [String: Any]
        else { return nil }
        if let number = quality["min"] as? NSNumber { return number.intValue }
        return quality["min"] as? Int
    }

    func testExceptionalQualityMagicWeaponEnablesFilter() {
        let s = search(rarity: .magic, category: "weapon.twomace", quality: 25)
        XCTAssertTrue(s.useQuality)
        XCTAssertEqual(qualityMin(s), 25)
    }

    func testRareItemDoesNotEnableQualityFilter() {
        let s = search(rarity: .rare, category: "weapon.twomace", quality: 25)
        XCTAssertFalse(s.useQuality)
        XCTAssertNil(qualityMin(s))
    }

    func testNormalQualityDoesNotEnableFilter() {
        let s = search(rarity: .magic, category: "weapon.twomace", quality: 20)
        XCTAssertFalse(s.useQuality)
        XCTAssertNil(qualityMin(s))
    }

    func testFlaskQualityAboveTwentyEnablesFilter() {
        let s = search(rarity: .magic, category: "flask.life", quality: 25)
        XCTAssertTrue(s.useQuality)
        XCTAssertEqual(qualityMin(s), 25)
    }

    func testFlaskQualityTwentyStaysDisabled() {
        let s = search(rarity: .magic, category: "flask.life", quality: 20)
        XCTAssertFalse(s.useQuality)
        XCTAssertNil(qualityMin(s))
    }

    func testCharmQualityAboveTenEnablesFilter() {
        let s = search(rarity: .magic, category: "charm", quality: 15)
        XCTAssertTrue(s.useQuality)
        XCTAssertEqual(qualityMin(s), 15)
    }

    func testQualityFilterCanBeDisabled() {
        var s = search(rarity: .magic, category: "weapon.twomace", quality: 25)
        XCTAssertTrue(s.useQuality)
        s.useQuality = false
        XCTAssertNil(qualityMin(s))
    }
}

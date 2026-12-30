import XCTest
@testable import PoECore

final class TradeInvertTests: XCTestCase {
    private func value(for filter: StatFilter) -> [String: Any]? {
        let search = RareSearch(filters: [filter], margin: 0.1, category: nil, baseType: nil,
                                useBaseType: false, itemLevel: nil, useItemLevel: false,
                                nonCorruptedOnly: false, status: "available")
        guard let query = search.queryJSON()["query"] as? [String: Any],
              let groups = query["stats"] as? [[String: Any]],
              let group = groups.first,
              let filters = group["filters"] as? [[String: Any]],
              let statFilter = filters.first
        else { return nil }
        return statFilter["value"] as? [String: Any]
    }

    private func filter(tradeInvert: Bool, better: StatMeta.Better = .higher) -> StatFilter {
        StatFilter(label: "Test", target: .stat("explicit.stat_1"), rolled: 20, weight: 5,
                   enabled: true, sources: [], better: better, tradeInvert: tradeInvert)
    }

    func testTradeInvertTransformsMinToNegativeMax() {
        guard let value = value(for: filter(tradeInvert: true)) else { return XCTFail("value missing") }
        XCTAssertNil(value["min"])
        XCTAssertEqual((value["max"] as? NSNumber)?.doubleValue, -18)
    }

    func testTradeInvertLowerBetterUsesNegativeMin() {
        guard let value = value(for: filter(tradeInvert: true, better: .lower)) else { return XCTFail("value missing") }
        XCTAssertEqual((value["min"] as? NSNumber)?.doubleValue, -22)
        XCTAssertNil(value["max"])
    }

    func testNoTradeInvertKeepsDefaultBounds() {
        guard let value = value(for: filter(tradeInvert: false)) else { return XCTFail("value missing") }
        XCTAssertEqual((value["min"] as? NSNumber)?.doubleValue, 18)
        XCTAssertNil(value["max"])
    }

    func testNotComparableUsesBothBounds() {
        guard let value = value(for: filter(tradeInvert: false, better: .notComparable)) else { return XCTFail("value missing") }
        XCTAssertEqual((value["min"] as? NSNumber)?.doubleValue, 18)
        XCTAssertEqual((value["max"] as? NSNumber)?.doubleValue, 22)
    }
}

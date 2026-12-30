import XCTest
@testable import PoECore

final class MapFilterTests: XCTestCase {
    let poe1Data = TestData.poe1Data

    func testMapTierAndAreaLevelPropertiesAreKnown() {
        XCTAssertEqual(ItemParser.property("Map Tier: 5")?.0, "Map Tier")
        XCTAssertEqual(ItemParser.property("Map Tier: 5")?.1, "5")
        XCTAssertEqual(ItemParser.property("Area Level: 68")?.0, "Area Level")
        XCTAssertEqual(ItemParser.property("Area Level: 68")?.1, "68")
    }

    func testMapFiltersInQuery() throws {
        var item = ParsedItem()
        item.rarity = .magic
        item.category = "map"
        item.baseType = "The Warehouse Map"
        item.properties["Map Tier"] = "5"
        item.properties["Area Level"] = "68"
        let search = RareQueryBuilder(data: poe1Data).build(item)
        XCTAssertEqual(search.mapTier, 5)
        XCTAssertEqual(search.areaLevel, 68)

        guard let query = search.queryJSON()["query"] as? [String: Any],
              let filters = query["filters"] as? [String: Any],
              let mapFilters = filters["map_filters"] as? [String: Any],
              let mapFilterValues = mapFilters["filters"] as? [String: Any],
              let mapTier = mapFilterValues["map_tier"] as? [String: Any],
              let miscFilters = filters["misc_filters"] as? [String: Any],
              let miscFilterValues = miscFilters["filters"] as? [String: Any],
              let areaLevel = miscFilterValues["area_level"] as? [String: Any]
        else { return XCTFail("map/area filters missing from query") }

        XCTAssertEqual((mapTier["min"] as? NSNumber)?.intValue, 5)
        XCTAssertEqual((mapTier["max"] as? NSNumber)?.intValue, 5)
        XCTAssertEqual((areaLevel["min"] as? NSNumber)?.intValue, 68)
    }

    func testNonMapItemsDoNotGetMapFilters() {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = "armour.chest"
        item.properties["Map Tier"] = "5"
        item.properties["Area Level"] = "68"
        let search = RareQueryBuilder(data: poe1Data).build(item)
        XCTAssertNil(search.mapTier)
        XCTAssertNil(search.areaLevel)
    }
}

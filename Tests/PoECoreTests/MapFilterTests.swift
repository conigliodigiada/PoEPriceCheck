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

    func testPoE1NormalMapBaseIsKnown() {
        XCTAssertEqual(poe1Data.matchBase("Academy Map"), "Academy Map")
        XCTAssertEqual(poe1Data.category(forBase: "Academy Map"), "map")
    }

    func testPoE1MapTooltipParsing() {
        let lines = [
            OCRLine(text: "Academy Map", color: .white),
            OCRLine(text: "Map Tier: 1", color: .grey),
            OCRLine(text: "Area Level: 60", color: .grey),
        ]
        let item = TestData.poe1Parser.parse(lines)
        XCTAssertEqual(item.baseType, "Academy Map")
        XCTAssertEqual(item.category, "map")
        XCTAssertEqual(item.properties["Map Tier"], "1")
        XCTAssertEqual(item.properties["Area Level"], "60")
    }

    func testPoE2WaystoneTierFromBaseName() {
        var item = ParsedItem()
        item.rarity = .magic
        item.category = "map.waystone"
        item.baseType = "Waystone (Tier 5)"
        let search = RareQueryBuilder(data: TestData.gameData).build(item)
        XCTAssertEqual(search.mapTier, 5)
    }

    func testPoE1MagicMapParsing() {
        let lines = [OCRLine(text: "Hale Academy Map of the Penguin", color: .magic)]
        let item = TestData.poe1Parser.parse(lines)
        XCTAssertEqual(item.rarity, .magic)
        XCTAssertEqual(item.baseType, "Academy Map")
        XCTAssertEqual(item.category, "map")
    }

    func testPoE1RareMapParsing() {
        let lines = [
            OCRLine(text: "RARE MAP NAME", color: .rare),
            OCRLine(text: "Academy Map", color: .rare),
            OCRLine(text: "Map Tier: 1", color: .grey),
            OCRLine(text: "Area Level: 60", color: .grey),
        ]
        let item = TestData.poe1Parser.parse(lines)
        XCTAssertEqual(item.rarity, .rare)
        XCTAssertEqual(item.baseType, "Academy Map")
        XCTAssertEqual(item.category, "map")
        XCTAssertEqual(item.properties["Map Tier"], "1")
    }

    func testPoE1MapQueryFromTooltip() {
        let lines = [
            OCRLine(text: "Academy Map", color: .white),
            OCRLine(text: "Map Tier: 1", color: .grey),
            OCRLine(text: "Area Level: 60", color: .grey),
        ]
        let item = TestData.poe1Parser.parse(lines)
        let search = RareQueryBuilder(data: poe1Data).build(item)
        XCTAssertEqual(search.category, "map")
        XCTAssertEqual(search.mapTier, 1)
        XCTAssertEqual(search.areaLevel, 60)
    }

    func testMapFiltersCanBeDisabled() {
        var item = ParsedItem()
        item.rarity = .magic
        item.category = "map"
        item.properties["Map Tier"] = "5"
        item.properties["Area Level"] = "68"
        var search = RareQueryBuilder(data: poe1Data).build(item)
        XCTAssertTrue(search.useMapTier)
        XCTAssertTrue(search.useAreaLevel)
        search.useMapTier = false
        search.useAreaLevel = false
        guard let query = search.queryJSON()["query"] as? [String: Any],
              let filters = query["filters"] as? [String: Any] else {
            return XCTFail("query missing")
        }
        XCTAssertNil(filters["map_filters"])
        if let misc = filters["misc_filters"] as? [String: Any],
           let values = misc["filters"] as? [String: Any] {
            XCTAssertNil(values["area_level"])
        }
    }
}

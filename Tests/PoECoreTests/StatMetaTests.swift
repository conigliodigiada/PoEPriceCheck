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

    func testLowerBetterStatUsesMaxBound() throws {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = "armour.chest"
        item.mods = [ModLine(text: "20% increased Damage taken", kind: .explicit, values: [20])]
        var search = RareQueryBuilder(data: poe1Data).build(item)
        guard let index = search.filters.firstIndex(where: { $0.label == "#% increased Damage taken" }) else {
            return XCTFail("filter not built")
        }
        XCTAssertEqual(search.filters[index].better, .lower)
        search.filters[index].enabled = true
        let json = String(data: try JSONSerialization.data(withJSONObject: search.queryJSON()), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"max\":22"), json)
    }

    func testLowerBetterFireDamageTakenUsesMaxBound() throws {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = "armour.chest"
        item.mods = [ModLine(text: "10% increased Fire Damage taken", kind: .explicit, values: [10])]
        var search = RareQueryBuilder(data: poe1Data).build(item)
        guard let index = search.filters.firstIndex(where: { $0.label == "#% increased Fire Damage taken" }) else {
            return XCTFail("filter not built")
        }
        XCTAssertEqual(search.filters[index].better, .lower)
        search.filters[index].enabled = true
        let json = String(data: try JSONSerialization.data(withJSONObject: search.queryJSON()), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"max\":11"), json)
    }

    func testPoE2LowerBetterStatUsesMaxBound() throws {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = "armour.chest"
        item.mods = [ModLine(text: "20% increased Damage taken", kind: .explicit, values: [20])]
        var search = RareQueryBuilder(data: data).build(item)
        guard let index = search.filters.firstIndex(where: { $0.label == "#% increased Damage taken" }) else {
            return XCTFail("filter not built")
        }
        XCTAssertEqual(search.filters[index].better, .lower)
        search.filters[index].enabled = true
        let json = String(data: try JSONSerialization.data(withJSONObject: search.queryJSON()), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"max\":22"), json)
    }

    func testPoE2CritAgainstYouUsesMaxBound() throws {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = "weapon.twomace"
        item.mods = [ModLine(text: "Hits have 10% increased Critical Hit Chance against you", kind: .explicit, values: [10])]
        var search = RareQueryBuilder(data: data).build(item)
        guard let index = search.filters.firstIndex(where: { $0.label == "Hits have #% increased Critical Hit Chance against you" }) else {
            return XCTFail("filter not built")
        }
        XCTAssertEqual(search.filters[index].better, .lower)
        search.filters[index].enabled = true
        let json = String(data: try JSONSerialization.data(withJSONObject: search.queryJSON()), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"max\":11"), json)
    }

    func testPoE1CritAgainstYouUsesMaxBound() throws {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = "weapon.twomace"
        item.mods = [ModLine(text: "Hits have 10% increased Critical Strike Chance against you", kind: .explicit, values: [10])]
        var search = RareQueryBuilder(data: poe1Data).build(item)
        guard let index = search.filters.firstIndex(where: { $0.label == "Hits have #% increased Critical Strike Chance against you" }) else {
            return XCTFail("filter not built")
        }
        XCTAssertEqual(search.filters[index].better, .lower)
        search.filters[index].enabled = true
        let json = String(data: try JSONSerialization.data(withJSONObject: search.queryJSON()), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"max\":11"), json)
    }

    func testPoE1PoisonedCritPenaltyUsesMaxBound() throws {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = "armour.chest"
        item.mods = [ModLine(text: "You take 10% increased Extra Damage from Critical Strikes by Poisoned Enemies", kind: .explicit, values: [10])]
        var search = RareQueryBuilder(data: poe1Data).build(item)
        guard let index = search.filters.firstIndex(where: { $0.label == "You take #% increased Extra Damage from Critical Strikes by Poisoned Enemies" }) else {
            return XCTFail("filter not built")
        }
        XCTAssertEqual(search.filters[index].better, .lower)
        search.filters[index].enabled = true
        let json = String(data: try JSONSerialization.data(withJSONObject: search.queryJSON()), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"max\":11"), json)
    }
}

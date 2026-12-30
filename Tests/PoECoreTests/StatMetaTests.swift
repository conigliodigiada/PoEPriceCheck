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

    private func assertLowerBetterMaxBound(_ gameData: GameData, modText: String, label: String,
                                           expectedJSON: String, category: String = "armour.chest",
                                           file: StaticString = #filePath, line: UInt = #line) {
        var item = ParsedItem()
        item.rarity = .rare
        item.category = category
        item.mods = [ModLine(text: modText, kind: .explicit, values: TextUtil.numbers(in: modText))]
        var search = RareQueryBuilder(data: gameData).build(item)
        guard let index = search.filters.firstIndex(where: { $0.label == label }) else {
            XCTFail("filter not built for \(label)", file: file, line: line)
            return
        }
        XCTAssertEqual(search.filters[index].better, .lower, file: file, line: line)
        search.filters[index].enabled = true
        guard let jsonData = try? JSONSerialization.data(withJSONObject: search.queryJSON()),
              let json = String(data: jsonData, encoding: .utf8) else {
            XCTFail("query serialization failed", file: file, line: line)
            return
        }
        XCTAssertTrue(json.contains(expectedJSON), json)
    }

    func testLowerBetterStatUsesMaxBound() {
        assertLowerBetterMaxBound(poe1Data, modText: "20% increased Damage taken",
                                  label: "#% increased Damage taken", expectedJSON: "\"max\":22")
    }

    func testLowerBetterFireDamageTakenUsesMaxBound() {
        assertLowerBetterMaxBound(poe1Data, modText: "10% increased Fire Damage taken",
                                  label: "#% increased Fire Damage taken", expectedJSON: "\"max\":11")
    }

    func testPoE2LowerBetterStatUsesMaxBound() {
        assertLowerBetterMaxBound(data, modText: "20% increased Damage taken",
                                  label: "#% increased Damage taken", expectedJSON: "\"max\":22")
    }

    func testPoE2CritAgainstYouUsesMaxBound() {
        assertLowerBetterMaxBound(data, modText: "Hits have 10% increased Critical Hit Chance against you",
                                  label: "Hits have #% increased Critical Hit Chance against you",
                                  expectedJSON: "\"max\":11", category: "weapon.twomace")
    }

    func testPoE1CritAgainstYouUsesMaxBound() {
        assertLowerBetterMaxBound(poe1Data, modText: "Hits have 10% increased Critical Strike Chance against you",
                                  label: "Hits have #% increased Critical Strike Chance against you",
                                  expectedJSON: "\"max\":11", category: "weapon.twomace")
    }

    func testPoE1PoisonedCritPenaltyUsesMaxBound() {
        assertLowerBetterMaxBound(poe1Data,
                                  modText: "You take 10% increased Extra Damage from Critical Strikes by Poisoned Enemies",
                                  label: "You take #% increased Extra Damage from Critical Strikes by Poisoned Enemies",
                                  expectedJSON: "\"max\":11")
    }

    func testPoE1GhostDamageTakenUsesMaxBound() {
        assertLowerBetterMaxBound(poe1Data, modText: "10% increased Damage taken from Ghosts",
                                  label: "#% increased Damage taken from Ghosts", expectedJSON: "\"max\":11")
    }

    func testPoE1SkeletonDamageTakenUsesMaxBound() {
        assertLowerBetterMaxBound(poe1Data, modText: "10% increased Damage taken from Skeletons",
                                  label: "#% increased Damage taken from Skeletons", expectedJSON: "\"max\":11")
    }

    func testPoE1FrenzyChargeDamageTakenUsesMaxBound() {
        assertLowerBetterMaxBound(poe1Data, modText: "10% increased Damage taken per Frenzy Charge",
                                  label: "#% increased Damage taken per Frenzy Charge", expectedJSON: "\"max\":11")
    }

    func testPoE1MonsterCritPenaltyUsesMaxBound() {
        assertLowerBetterMaxBound(poe1Data, modText: "Monsters take 10% reduced Extra Damage from Critical Strikes",
                                  label: "Monsters take #% reduced Extra Damage from Critical Strikes",
                                  expectedJSON: "\"max\":11")
    }

    func testPoE2MonsterCritPenaltyUsesMaxBound() {
        assertLowerBetterMaxBound(data, modText: "Monsters take 10% reduced Extra Damage from Critical Hits",
                                  label: "Monsters take #% reduced Extra Damage from Critical Hits",
                                  expectedJSON: "\"max\":11")
    }
}

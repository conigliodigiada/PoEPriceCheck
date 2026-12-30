import XCTest
@testable import PoECore

final class NamedSearchTests: XCTestCase {
    private func makeSearch() -> RareSearch {
        var filter = StatFilter(label: "+# to maximum Life", target: .stat("pseudo.pseudo_total_life"),
                                rolled: 80, weight: 9, enabled: true, sources: ["+80 to maximum Life"])
        filter.kind = .explicit
        filter.info = ModInfo(kind: .explicit, name: "Maximum Life")
        filter.minOverride = 72
        filter.maxOverride = 88
        filter.better = .lower
        filter.tradeInvert = true
        var search = RareSearch(filters: [filter], margin: 0.15, category: "armour.chest", baseType: "Golden Lung",
                                useBaseType: false, itemLevel: 80, useItemLevel: true,
                                nonCorruptedOnly: true, status: "available")
        search.game = .poe1
        search.quality = 25
        search.useQuality = true
        search.excludeMirrored = true
        search.excludeFractured = true
        return search
    }

    func testNamedSearchCodableRoundTrip() throws {
        let saved = NamedSearch(name: "Tank", search: makeSearch())
        let data = try JSONEncoder().encode(saved)
        XCTAssertEqual(try JSONDecoder().decode(NamedSearch.self, from: data), saved)
    }

    func testSavedSearchWithoutFracturedFilterDecodes() throws {
        let saved = NamedSearch(name: "Legacy", search: makeSearch())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        var searchObject = try XCTUnwrap(object["search"] as? [String: Any])
        searchObject.removeValue(forKey: "excludeFractured")
        object["search"] = searchObject
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(NamedSearch.self, from: data)
        XCTAssertNil(decoded.search.excludeFractured)
    }

    func testSavedSearchWithoutFracturedFilterDecodes() throws {
        let saved = NamedSearch(name: "Legacy", search: makeSearch())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        var searchObject = try XCTUnwrap(object["search"] as? [String: Any])
        searchObject.removeValue(forKey: "excludeFractured")
        object["search"] = searchObject
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(NamedSearch.self, from: data)
        XCTAssertNil(decoded.search.excludeFractured)
    }

    func testStoreMissingFileIsEmpty() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("searches.json")
        XCTAssertTrue(try NamedSearchStore.load(from: url).isEmpty)
    }

    func testStoreRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("searches.json")
        let searches = [NamedSearch(name: "Tank", search: makeSearch())]
        try NamedSearchStore.save(searches, to: url)
        XCTAssertEqual(try NamedSearchStore.load(from: url), searches)
    }
}

import XCTest
@testable import PoECore

final class HeaderPropertyTests: XCTestCase {
    private func item(_ properties: [String: String]) -> ParsedItem {
        var item = ParsedItem()
        item.properties = properties
        return item
    }

    func testPropertyLinesAreLabelValueSorted() {
        let item = item(["Evasion Rating": "1234", "Armour": "567"])
        XCTAssertEqual(item.propertyLines(), ["Armour: 567", "Evasion Rating: 1234"])
    }

    func testExcludedLabelsAreNormalized() {
        let item = item(["Quality": "20%", "Map Tier": "6", "Armour": "567"])
        XCTAssertEqual(item.propertyLines(excluding: ["quality", "map tier"]), ["Armour: 567"])
    }

    func testExclusionMatchesLabelNotValue() {
        let item = item(["Armour": "567", "Ward": "567"])
        XCTAssertEqual(item.propertyLines(excluding: ["armour"]), ["Ward: 567"])
    }

    func testNoPropertiesGiveNoLines() {
        XCTAssertTrue(ParsedItem().propertyLines().isEmpty)
    }

    func testAllPropertiesExcludedGiveNoLines() {
        let item = item(["Armour": "567"])
        XCTAssertTrue(item.propertyLines(excluding: ["armour"]).isEmpty)
    }
}

import XCTest
@testable import PoECore

private func filterWithID(_ search: RareSearch, _ id: String) -> StatFilter? {
    search.filters.first { filter in
        switch filter.target {
        case let .stat(candidate): return candidate == id
        case let .equipment(candidate): return candidate == id
        }
    }
}

final class ParserRegressionTests: XCTestCase {
    let data = TestData.gameData

    func testMagebloodImplicitAndValuelessStats() throws {
        var lines = TestData.lines("""
        MAGEBLOOD
        UTILITY BELT
        BELT
        --------
        REQUIRES: LEVEL 55
        HAS 2 CHARM SLOTS
        20% OF FLASK RECOVERY APPLIED INSTANTLY
        --------
        LEGACY OF QUICKSILVER
        LEGACY OF BISMUTH
        LEGACY OF QUICKSILVER
        LEGACY OF SULPHUR
        ALL MAGE'S LEGACIES HAVE 25% INCREASED EFFECT PER DUPLICATE MAGE'S LEGACY YOU HAVE
        """)
        lines[0].color = .unique
        lines[1].color = .unique
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.rarity, .unique)
        XCTAssertEqual(item.baseType, "Utility Belt")
        XCTAssertEqual(item.requires?.level, 55)
        XCTAssertEqual(item.mods.count, 7)
        XCTAssertEqual(item.mods[0].kind, .implicit)
        XCTAssertEqual(item.mods[1].kind, .implicit)
        XCTAssertEqual(item.mods[0].statID, "implicit.stat_1416292992")
        XCTAssertEqual(item.mods[1].statID, "implicit.stat_462041840")
        XCTAssertTrue(item.unknownModifiers.isEmpty)

        let search = RareQueryBuilder(data: data).build(item)
        let charm = try XCTUnwrap(filterWithID(search, "implicit.stat_1416292992"))
        XCTAssertEqual(charm.rolled, 2)
        XCTAssertNil(filterWithID(search, "explicit.stat_1416292992"))
        let legacies = search.filters.filter(\.valueless)
        XCTAssertEqual(legacies.count, 4)
        XCTAssertTrue(legacies.contains { $0.label == "Legacy of Quicksilver" })
        XCTAssertTrue(legacies.contains { $0.label == "Legacy of Bismuth" })
        XCTAssertTrue(legacies.contains { $0.label == "Legacy of Sulphur" })
        let keys = search.filters.map(\.editorKey)
        XCTAssertEqual(Set(keys).count, keys.count)
    }

    func testMagebloodValuelessQueryUsesOptionIDs() throws {
        var lines = TestData.lines("""
        MAGEBLOOD
        UTILITY BELT
        BELT
        --------
        HAS 2 CHARM SLOTS
        LEGACY OF QUICKSILVER
        LEGACY OF QUICKSILVER
        """)
        lines[0].color = .unique
        lines[1].color = .unique
        let item = TestData.parser.parse(lines)
        var search = RareQueryBuilder(data: data).build(item)
        for index in search.filters.indices {
            if search.filters[index].valueless { search.filters[index].enabled = true }
        }
        let json = String(data: try JSONSerialization.data(withJSONObject: search.queryJSON()), encoding: .utf8)!
        XCTAssertTrue(json.contains("explicit.stat_264262054|8"), json)
        XCTAssertEqual(json.components(separatedBy: "explicit.stat_264262054|8").count - 1, 1, json)
    }

    func testAdvancedLegacyOptionAndUnscalableSuffix() {
        var lines = TestData.lines("""
        MAGEBLOOD
        UTILITY BELT
        BELT
        --------
        LEGACY OF TOPAZ(AMETHYST-TOPAZ) — UNSCALABLE VALUE
        """)
        lines[0].color = .unique
        lines[1].color = .unique
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.mods.count, 1)
        XCTAssertEqual(item.mods[0].statID, "explicit.stat_264262054|14")
        let search = RareQueryBuilder(data: data).build(item)
        XCTAssertTrue(search.filters.contains { $0.valueless && $0.label == "Legacy of Topaz" })
    }

    func testMultiLineModIsJoinedBeforeSingleLineMatch() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        Item Level: 79
        --------
        12% increased Rarity of Items found
        Your other Modifiers to Rarity of Items found do not apply
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.mods.count, 1)
        XCTAssertTrue(item.mods[0].text.contains("\n"))
        XCTAssertEqual(item.mods[0].values, [12])
        XCTAssertTrue(["explicit.stat_1602191394", "explicit.stat_2261942307"].contains(item.mods[0].statID ?? ""))
        XCTAssertTrue(item.unknownModifiers.isEmpty)
    }

    func testTrailingTagsDriveKindAndGeneration() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        Item Level: 79
        --------
        +97 to maximum Life (implicit) (prefix)
        +30% to Fire Resistance (fractured)
        20% increased Spell Damage (enchant)
        2 Charm Slot (Global) (rune)
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.mods.map(\.kind), [.implicit, .fractured, .enchant, .rune])
        XCTAssertEqual(item.mods[0].generation, .prefix)
        XCTAssertEqual(item.mods[3].statID?.hasPrefix("rune."), true)
    }

    func testPoE2EnchantAndRuneColourDisambiguation() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        Item Level: 79
        --------
        20% increased Spell Damage
        2 Charm Slot (Global)
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        lines[5].color = .enchant
        lines[6].color = .enchant
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.mods.map(\.kind), [.enchant, .rune])
        XCTAssertEqual(item.mods[0].statID, "enchant.stat_2974417149")
        XCTAssertEqual(item.mods[1].statID, "rune.stat_554899692")
    }

    func testAdvancedModInfoMetadata() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        { Prefix Modifier }
        +97 to maximum Life
        { Implicit Modifier }
        20% of Flask Recovery applied Instantly
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.mods.map(\.kind), [.explicit, .implicit])
        XCTAssertEqual(item.mods[0].generation, .prefix)
    }

    func testAdvancedEnhancementMetadata() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        { Enhancement }
        20% increased Spell Damage
        { Corruption Enhancement }
        +97 to maximum Life
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.mods.map(\.kind), [.enchant, .enchant])
        XCTAssertNil(item.mods[0].generation)
        XCTAssertEqual(item.mods[1].generation, .corrupted)
    }

    func testUnknownModifierIsPreserved() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        Item Level: 79
        --------
        +97 to maximum Life
        A completely new modifier from the future
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.unknownModifiers.count, 1)
        XCTAssertEqual(item.unknownModifiers[0].text, "A completely new modifier from the future")
    }

    func testRequirementsAndItemFlagsAreRetained() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        Requires: Level 52, 41 Dex, 12 Str, 7 Int
        Item Level: 79
        --------
        +97 to maximum Life
        --------
        Mirrored
        Synthesised Item
        Fractured Item
        Veiled
        Sanctified
        Unmodifiable
        Shaper Item
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.requires?.level, 52)
        XCTAssertEqual(item.requires?.dex, 41)
        XCTAssertEqual(item.requires?.str, 12)
        XCTAssertEqual(item.requires?.int, 7)
        XCTAssertTrue(item.mirrored)
        XCTAssertTrue(item.synthesised)
        XCTAssertTrue(item.fractured)
        XCTAssertTrue(item.veiled)
        XCTAssertTrue(item.sanctified)
        XCTAssertTrue(item.unmodifiable)
        XCTAssertEqual(item.influences, ["Shaper"])
    }

    func testCorruptedColourMarksGeneration() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        Item Level: 79
        --------
        +97 to maximum Life
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        lines[5].color = .corrupted
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.mods.first?.generation, .corrupted)
    }

    func testImplicitAnchorWorksWithoutSeparator() {
        var lines = TestData.lines("""
        Storm Loop
        Gold Ring
        --------
        Requires: Level 40
        HAS 2 CHARM SLOTS
        20% OF FLASK RECOVERY APPLIED INSTANTLY
        +60 to maximum Life
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.mods.map(\.kind), [.implicit, .implicit, .explicit])
        XCTAssertEqual(item.mods[0].statID, "implicit.stat_1416292992")
    }

    func testRelicExplicitModsAreSanctum() {
        var lines = TestData.lines("""
        Amphora Relic
        --------
        10% increased Armour
        """)
        lines[0].color = .white
        let item = TestData.parser.parse(lines)
        XCTAssertEqual(item.category, "sanctum.relic")
        XCTAssertEqual(item.mods.count, 1)
        XCTAssertEqual(item.mods[0].kind, .sanctum)
        XCTAssertEqual(item.mods[0].statID, "sanctum.stat_1737465970")
    }

    func testVeiledStatIsNotConfusedWithItemFlag() {
        var lines = TestData.lines("""
        Gale Charm
        Onyx Amulet
        --------
        Item Level: 80
        --------
        Veiled
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.poe1Parser.parse(lines)
        XCTAssertEqual(item.mods.count, 1)
        XCTAssertEqual(item.mods[0].kind, .veiled)
        XCTAssertEqual(item.mods[0].statID, "veiled.mod_65000")
        XCTAssertTrue(item.veiled)
        let search = RareQueryBuilder(data: TestData.poe1Data).build(item)
        XCTAssertTrue(search.filters.allSatisfy { !$0.enabled })
    }

    func testMultiLineDelveModIsNotConfusedWithCorruptedFlag() {
        var lines = TestData.lines("""
        Gale Charm
        Onyx Amulet
        --------
        Item Level: 80
        --------
        Corrupted
        Has a Corrupted implicit modifier
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.poe1Parser.parse(lines)
        XCTAssertEqual(item.mods.count, 1)
        XCTAssertEqual(item.mods[0].kind, .delve)
        XCTAssertEqual(item.mods[0].statID, "delve.delve_corrupted_implicit")
        XCTAssertFalse(item.corrupted)
    }

    func testAdditionalModKindSelection() {
        let cases: [(ModKind, String)] = [
            (.sanctum, "sanctum"), (.skill, "skill"), (.veiled, "veiled"), (.delve, "delve"),
            (.imbued, "imbued"), (.scourge, "scourge"), (.necropolis, "necropolis"), (.addedRune, "added-rune"),
        ]
        for (kind, type) in cases {
            let candidates = [
                TradeStat(id: "\(type).test", text: "Test", type: type),
                TradeStat(id: "explicit.test", text: "Test", type: "explicit"),
            ]
            XCTAssertEqual(data.pick(candidates, kind: kind, preferLocal: false)?.type, type)
        }
        let rune = [
            TradeStat(id: "rune.test", text: "Test", type: "augment"),
            TradeStat(id: "explicit.test", text: "Test", type: "explicit"),
        ]
        XCTAssertEqual(data.pick(rune, kind: .rune, preferLocal: false)?.type, "augment")
    }
}

final class QueryRegressionTests: XCTestCase {
    let data = TestData.gameData

    func testBuiltInSkillDoesNotCreateTradeFilter() {
        var item = ParsedItem()
        item.rarity = .rare
        item.baseType = "Onyx Amulet"
        item.category = "accessory.amulet"
        item.mods = [ModLine(text: "Grants Skill: Level 17 Raise Shield", kind: .skill, values: [17], statID: "skill.shield_block")]
        let search = RareQueryBuilder(data: data).build(item)
        XCTAssertNil(filterWithID(search, "skill.shield_block"))
    }

    func testReducedModsRemainVisibleAndUseNegativeBounds() throws {
        var item = ParsedItem()
        item.rarity = .rare
        item.baseType = "Bound Sandals"
        item.category = "armour.boots"
        item.itemLevel = 79
        item.mods = [
            ModLine(text: "10% reduced Movement Speed", kind: .explicit, values: [-10]),
            ModLine(text: "10% reduced Attribute Requirements", kind: .explicit, values: [-10]),
        ]
        var search = RareQueryBuilder(data: data, margin: 0.1).build(item)
        let movement = try XCTUnwrap(filterWithID(search, "explicit.stat_2250533757"))
        XCTAssertTrue(movement.negative)
        XCTAssertEqual(movement.rolled, 10)
        XCTAssertTrue(movement.enabled)
        XCTAssertTrue(movement.display(margin: 0.1).contains("reduced"))
        let attribute = try XCTUnwrap(filterWithID(search, "explicit.stat_3639275092"))
        XCTAssertTrue(attribute.negative)
        if let index = search.filters.firstIndex(where: { $0.editorKey == movement.editorKey }) {
            search.filters[index].setExactMin(10)
        }
        let json = String(data: try JSONSerialization.data(withJSONObject: search.queryJSON()), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"max\":-10"), json)
    }
}

final class AdvancedMetadataRegressionTests: XCTestCase {
    let data = TestData.gameData

    func testItemFlagsAreNotUnknownModifiers() {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        Fractured
        Veiled
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        XCTAssertTrue(item.fractured)
        XCTAssertTrue(item.veiled)
        XCTAssertTrue(item.unknownModifiers.isEmpty)
    }

    func testAdvancedMetadataAndRollIncrement() throws {
        var lines = TestData.lines("""
        Gale Stride
        Bound Sandals
        --------
        { Prefix Modifier "Malignant" (Tier: 4) (Rank: 2) — Damage, Chaos — 25% Increased }
        +97 to maximum Life
        """)
        lines[0].color = .rare
        lines[1].color = .rare
        let item = TestData.parser.parse(lines)
        let mod = try XCTUnwrap(item.mods.first)
        XCTAssertEqual(mod.info?.name, "Malignant")
        XCTAssertEqual(mod.info?.tier, 4)
        XCTAssertEqual(mod.info?.rank, 2)
        XCTAssertEqual(mod.info?.generation, .prefix)
        XCTAssertEqual(mod.info?.tagList ?? [], ["Damage", "Chaos"])
        XCTAssertEqual(mod.info?.rollIncr, 25)
        let search = RareQueryBuilder(data: data).build(item)
        let life = try XCTUnwrap(filterWithID(search, "pseudo.pseudo_total_life"))
        XCTAssertEqual(life.rolled, 121)
        XCTAssertEqual(life.info?.name, "Malignant")
    }

    func testUnscalableRollDoesNotReceiveIncrement() throws {
        var item = ParsedItem()
        item.rarity = .rare
        item.baseType = "Bound Sandals"
        item.category = "armour.boots"
        item.mods = [
            ModLine(text: "20% increased Spell Damage", kind: .enchant, values: [20],
                    info: ModInfo(rollIncr: 25), unscalable: true)
        ]
        let search = RareQueryBuilder(data: data).build(item)
        let spellDamage = try XCTUnwrap(filterWithID(search, "enchant.stat_2974417149"))
        XCTAssertEqual(spellDamage.rolled, 20)
    }
}

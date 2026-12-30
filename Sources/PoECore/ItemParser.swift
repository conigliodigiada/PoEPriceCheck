import CoreGraphics
import Foundation

/// Turns OCR'd tooltip lines (top to bottom) into a ParsedItem.
public struct ItemParser {
    let data: GameData

    public init(data: GameData) { self.data = data }

    /// Lines whose text is exactly this act as block separators (used by text-only tests).
    public static let separator = "--------"

    /// Item class line shown under the name in PoE 2 tooltips.
    static let poe2ItemClasses: Set<String> = [
        "ring", "amulet", "belt", "jewel", "body armour", "helmet", "gloves", "boots", "shield", "buckler", "focus",
        "quiver", "sceptre", "wand", "staff", "quarterstaff", "warstaff", "bow", "crossbow", "spear", "flail", "dagger",
        "claw", "talisman", "one hand mace", "two hand mace", "one hand sword", "two hand sword", "one hand axe",
        "two hand axe", "one handed mace", "two handed mace", "one handed sword", "two handed sword", "one handed axe",
        "two handed axe", "life flask", "mana flask", "charm", "waystone", "tablet", "relic", "fishing rod",
        "skill gem", "support gem", "meta gem", "stackable currency", "omen", "rune", "soul core", "idol", "map fragment",
    ]

    /// PoE 1 has no item class line; only weapons show their class ("Two Handed Sword") above the damage.
    static let poe1ItemClasses: Set<String> = [
        "bow", "claw", "dagger", "rune dagger", "staff", "warstaff", "wand", "sceptre", "fishing rod",
        "one handed sword", "thrusting one handed sword", "two handed sword", "one handed axe", "two handed axe",
        "one handed mace", "two handed mace", "abyss",
    ]

    var itemClasses: Set<String> { data.game == .poe1 ? Self.poe1ItemClasses : Self.poe2ItemClasses }

    /// PoE 1 lines that carry no price information.
    private static let poe1Ignored: Set<String> = [
        "mirrored", "split", "synthesised item", "fractured item", "shaper item", "elder item", "crusader item",
        "hunter item", "redeemer item", "warlord item", "searing exarch item", "eater of worlds item", "foulborn",
    ]

    /// "VICTORY SMASHER" -> "Victory Smasher" (PoE 2 renders tooltips in small caps).
    static func titleCase(_ s: String) -> String {
        // Small caps OCR as mostly-uppercase, sometimes with stray lowercase ("OBLIVION SpLInTER").
        let letters = s.filter(\.isLetter)
        guard !letters.isEmpty, Double(letters.filter(\.isUppercase).count) / Double(letters.count) >= 0.6 else { return s }
        let small: Set<String> = ["of", "the", "and", "a", "an", "in", "to", "for"]
        return s.lowercased().split(separator: " ").enumerated().map { i, w in
            let word = String(w)
            return i > 0 && small.contains(word) ? word : word.prefix(1).uppercased() + word.dropFirst()
        }.joined(separator: " ")
    }

    private static let knownProperties: Set<String> = [
        "armour", "evasion rating", "energy shield", "physical damage", "elemental damage",
        "fire damage", "cold damage", "lightning damage", "chaos damage", "critical hit chance",
        "attacks per second", "reload time", "spirit", "block chance", "chance to block",
        "quality", "level", "stack size", "item level", "map tier", "waystone tier", "lasts", "consumes",
        "currently has", "limit", "radius", "cost", "cast time", "requires", "runic ward", "ward",
        "item quantity", "item rarity", "monster pack size", "revives available", "area level",
    ]

    public func parse(_ input: [OCRLine]) -> ParsedItem {
        var item = ParsedItem()
        let annotated = Self.annotateModInfo(input)
        let blocks = Self.blocks(from: annotated)
        item.rawLines = input.map(\.text)
        guard let header = blocks.first, !header.isEmpty else { return item }

        // Header: the first block (name/base). Guard against a merged header+body block.
        var headerLines = Array(header.prefix(3))
        var body = Array(blocks.dropFirst())
        // A "Label: value" line is never part of the name: PoE 1 puts "Stack Size: 1/5" close under the name.
        let split = header.indices.dropFirst().first {
            header[$0].text.contains(":") || Self.isMetadataLine(header[$0].text)
        } ?? min(header.count, header.count > 3 ? 2 : 3)
        if split < header.count {
            headerLines = Array(header.prefix(split))
            body.insert(Array(header.dropFirst(split)), at: 0)
        }
        parseHeader(headerLines, into: &item)

        // Body
        var modBlocks: [[ModLine]] = []
        for block in body {
            var mods: [ModLine] = []
            var unknown: [ModLine] = []
            var i = 0
            while i < block.count {
                let line = block[i]
                let text = TextUtil.clean(line.text)
                if text.isEmpty || text == Self.separator || Self.isModInfoLine(text) {
                    i += 1
                    continue
                }
                if itemClasses.contains(TextUtil.normalize(text)) { i += 1; continue }
                if item.rarity == .currency || item.rarity == .gem {
                    if parseSpecial(text, into: &item) { i += 1; continue }
                    if let (label, value) = Self.property(text) { item.properties[label] = value }
                    i += 1
                    continue
                }
                if let (mod, next) = multiLineMod(in: block, start: i) {
                    mods.append(mod)
                    i = next
                    continue
                }
                if let mod = modLine(text, color: line.color, info: line.modInfo) {
                    mods.append(mod)
                    i += 1
                    continue
                }
                if parseSpecial(text, into: &item) { i += 1; continue }
                if let (label, value) = Self.property(text) {
                    item.properties[label] = value
                    i += 1
                    continue
                }
                if shouldPreserveUnknown(text, color: line.color, rarity: item.rarity) {
                    unknown.append(unknownMod(text, color: line.color, info: line.modInfo))
                }
                i += 1
            }
            if !mods.isEmpty { modBlocks.append(mods) }
            item.unknownModifiers.append(contentsOf: unknown)
        }

        // PoE 1 crafted mods and enchants share a colour: a block of nothing but those is the enchant block.
        if data.game == .poe1 {
            for idx in modBlocks.indices where modBlocks[idx].allSatisfy({ $0.kind == .crafted }) {
                modBlocks[idx] = modBlocks[idx].map { var m = $0; m.kind = .enchant; return m }
            }
        }

        classifyImplicitBlocks(&modBlocks)
        item.mods = modBlocks.flatMap { $0 }

        if let base = item.baseType { item.category = data.category(forBase: base) }
        let cat = item.category ?? ""
        let preferLocal = cat.hasPrefix("armour") || cat.hasPrefix("weapon")
        item.mods = item.mods.map { mod in
            guard let match = data.matchStat(mod.text) else { return mod }
            var kind = mod.kind
            let types = Set(match.stats.map(\.type))
            if kind == .explicit, types.count == 1, let onlyType = types.first,
               let inferred = ModKind(tradeType: onlyType) {
                kind = inferred
            }
            if cat == "sanctum.relic", kind == .explicit { kind = .sanctum }
            let stat = data.pick(match.stats, kind: kind, preferLocal: preferLocal) ?? match.stats.first
            return ModLine(text: mod.text, kind: kind, values: match.values,
                           generation: mod.generation, statID: stat?.id,
                           info: mod.info, unscalable: mod.unscalable)
        }
        if item.mods.contains(where: { $0.kind == .veiled }) { item.veiled = true }
        return item
    }

    // MARK: - Header

    private func parseHeader(_ lines: [OCRLine], into item: inout ParsedItem) {
        let texts = lines.map { TextUtil.clean($0.text) }.filter { !$0.isEmpty && $0 != Self.separator }
        guard let first = texts.first else { return }
        // A mod line as the "name" means the real header was cut off or missed.
        if data.matchStat(first) != nil, TextUtil.numbers(in: first).count > 0 {
            item.rarity = .unknown
            item.name = Self.titleCase(first)
            return
        }
        let colorRarity = Self.rarity(fromColors: lines.map(\.color))

        var rarity = colorRarity
        if rarity == .unknown {
            if texts.count >= 2, data.matchUnique(first) != nil, data.matchBase(texts[1]) != nil { rarity = .unique }
            else if texts.count >= 2, data.matchBase(texts[1]) != nil { rarity = .rare }
            else if let b = data.matchBase(first), data.currencyNames.contains(b) { rarity = .currency }
            else if let b = data.matchBase(first), data.gemNames.contains(b) { rarity = .gem }
            else if data.matchBase(first) != nil { rarity = .normal }
            else if data.baseContained(in: first) != nil { rarity = .magic }
        }
        // Known currency/gem names win over a white/grey reading (currency headers are a pale tan).
        if rarity == .normal || rarity == .unknown, texts.count == 1, let b = data.matchBase(first) {
            if data.currencyNames.contains(b) { rarity = .currency }
            else if data.gemNames.contains(b) { rarity = .gem }
        }
        // PoE 2 skill tooltips: name, then "Spell" and the tags, in mixed colours.
        if rarity != .rare, rarity != .unique, let b = data.matchBase(first), data.gemNames.contains(b),
           texts.count == 1 || data.matchBase(texts[1]).flatMap({ data.category(forBase: $0) }) == nil {
            rarity = .gem
        }
        // Two-line header whose second line is an equipment base: rare or unique whatever the colour said
        // (dimmed/semi-transparent tooltips can sample as currency or grey).
        if rarity != .rare, rarity != .unique, texts.count >= 2, let b = data.matchBase(texts[1]),
           let cat = data.category(forBase: b), !cat.hasPrefix("gem") {
            rarity = data.matchUnique(first) != nil ? .unique : .rare
        }
        // A "rare/unique" header with a single line is almost always something else.
        if (rarity == .rare || rarity == .unique), texts.count == 1 {
            rarity = data.baseContained(in: first) != nil ? .magic : rarity
        }
        item.rarity = rarity

        switch rarity {
        case .unique:
            item.name = data.matchUnique(first) ?? Self.titleCase(first)
            if texts.count >= 2 { item.baseType = data.matchBase(texts[1]) ?? Self.titleCase(texts[1]) }
            // Name misread but base read fine: pick among the few uniques on that base.
            if data.matchUnique(first) == nil, let base = item.baseType {
                let norm = TextUtil.normalize(first)
                let best = data.uniqueBases.filter { $0.value.contains(base) }.keys
                    .map { ($0, TextUtil.similarity(norm, TextUtil.normalize($0))) }.max { $0.1 < $1.1 }
                if let (name, score) = best, score >= 0.6 { item.name = name }
            }
            if item.baseType == nil, let n = item.name, let bases = data.uniqueBases[n], bases.count == 1 {
                item.baseType = bases[0]
            }
        case .rare:
            item.name = Self.titleCase(first)
            if texts.count >= 2 { item.baseType = data.matchBase(texts[1]) ?? data.baseContained(in: texts[1]) ?? Self.titleCase(texts[1]) }
        case .magic:
            item.name = Self.titleCase(first)
            item.baseType = data.baseContained(in: first) ?? data.matchBase(first)
        case .normal:
            let stripped = first.replacingOccurrences(of: "Superior ", with: "", options: .caseInsensitive)
            if let base = data.matchBase(stripped) ?? data.baseContained(in: stripped) {
                item.baseType = base
                item.name = base
            } else {
                // White text that isn't a known base: not an item tooltip.
                item.rarity = .unknown
                item.name = Self.titleCase(first)
            }
        case .currency:
            item.name = data.matchBase(first) ?? Self.titleCase(first)
        case .gem:
            item.baseType = data.matchBase(first)
            item.name = item.baseType ?? Self.titleCase(first)
        case .unknown:
            item.name = Self.titleCase(first)
            if texts.count >= 2 { item.baseType = texts[1] }
        }
    }

    static func rarity(fromColors colors: [TextColor]) -> Rarity {
        var counts: [TextColor: Int] = [:]
        for c in colors { counts[c, default: 0] += 1 }
        guard let top = counts.filter({ $0.key != .other }).max(by: { $0.value < $1.value })?.key else { return .unknown }
        switch top {
        case .rare: return .rare
        case .unique: return .unique
        case .magic: return .magic
        case .currency: return .currency
        case .gem: return .gem
        case .white: return .normal
        default: return .unknown
        }
    }

    // MARK: - Body

    private func parseSpecial(_ raw: String, into item: inout ParsedItem) -> Bool {
        // OCR reads PoE 1's property bullets as "•" or "»": drop leading punctuation.
        let text = String(raw.drop { !($0.isLetter || $0.isNumber || $0 == "+" || $0 == "-") })
        let lower = text.lowercased()
        let normalized = TextUtil.normalize(text)
        switch normalized {
        case "corrupted": item.corrupted = true; return true
        case "mirrored": item.mirrored = true; return true
        case "synthesised", "synthesised item": item.synthesised = true; return true
        case "fractured": item.fractured = true; return true
        case "fractured item": item.fractured = true; return true
        case "veiled": item.veiled = true; return true
        case "sanctified": item.sanctified = true; return true
        case "unmodifiable": item.unmodifiable = true; return true
        case "shaper item": addInfluence("Shaper", to: &item); return true
        case "elder item": addInfluence("Elder", to: &item); return true
        case "crusader item": addInfluence("Crusader", to: &item); return true
        case "hunter item": addInfluence("Hunter", to: &item); return true
        case "redeemer item": addInfluence("Redeemer", to: &item); return true
        case "warlord item": addInfluence("Warlord", to: &item); return true
        case "searing exarch item": addInfluence("Searing Exarch", to: &item); return true
        case "eater of worlds item": addInfluence("Eater of Worlds", to: &item); return true
        case "foulborn": addInfluence("Foulborn", to: &item); return true
        default: break
        }
        if lower.hasPrefix("unidentified") {        // "UNIDENTIFIED (TIER 5)"
            item.unidentified = true
            if let t = TextUtil.numbers(in: text).first { item.properties["Unidentified Tier"] = String(Int(t)) }
            return true
        }
        // "Item Level: 80", or with the advanced view "Body Armour: Item Level 80" (class and level on one line).
        if let r = lower.range(of: "item level"),
           lower[..<r.lowerBound].allSatisfy({ $0.isLetter || $0 == " " || $0 == ":" }) {
            item.itemLevel = TextUtil.numbers(in: String(lower[r.upperBound...])).first.map { Int($0) }
            return true
        }
        if let r = lower.range(of: "stack size") {
            // Junk can precede it when Vision merges the row with stash text ("3620 3OSTACK SIZE: 5/20").
            let n = TextUtil.numbers(in: String(lower[r.upperBound...]).replacingOccurrences(of: "/", with: " / "))
            item.stackSize = n.first.map { Int(abs($0)) }
            if n.count > 1 { item.maxStackSize = Int(abs(n[1])) }
            return true
        }
        if lower.hasPrefix("quality") {
            item.quality = TextUtil.numbers(in: text).first.map { Int(abs($0)) }
            return true
        }
        if item.rarity == .gem, lower.hasPrefix("level") {
            // The first "Level:" is the gem's; later ones are stray labels merged into other rows.
            if item.gemLevel == nil { item.gemLevel = TextUtil.numbers(in: text).first.map { Int(abs($0)) } }
            return true
        }
        if lower.hasPrefix("requires") {
            parseRequirements(text, into: &item)
            return true
        }
        if lower.hasPrefix("item has no level requirement") {
            var requirements = item.requires ?? ItemRequirements()
            requirements.level = 0
            item.requires = requirements
            return true
        }
        if lower.hasPrefix("item has no attribute requirements") {
            var requirements = item.requires ?? ItemRequirements()
            requirements.str = 0
            requirements.dex = 0
            requirements.int = 0
            item.requires = requirements
            return true
        }
        if lower.hasPrefix("right click") || lower.hasPrefix("place into")
            || lower.hasPrefix("shift click") || lower.hasPrefix("can be used") {
            return true
        }
        if data.game == .poe1 {
            if Self.poe1Ignored.contains(normalized) { return true }
            // Stash price notes ("Note: ~price 5 chaos"), map instructions.
            if lower.hasPrefix("note:") || lower.hasPrefix("travel to this") || lower.hasPrefix("can only be used") { return true }
        }
        return false
    }

    private func addInfluence(_ influence: String, to item: inout ParsedItem) {
        if !item.influences.contains(influence) { item.influences.append(influence) }
    }

    private func parseRequirements(_ text: String, into item: inout ParsedItem) {
        var requirements = item.requires ?? ItemRequirements()
        if let level = Self.capturedInt(#"\blevel\s*:?\s*(\d+)\b"#, in: text) { requirements.level = level }
        if let value = Self.capturedInt(#"\b(\d+)\s*(?:str|strength)\b"#, in: text)
            ?? Self.capturedInt(#"\b(?:str|strength)\s*:?\s*(\d+)\b"#, in: text) {
            requirements.str = value
        }
        if let value = Self.capturedInt(#"\b(\d+)\s*(?:dex|dexterity)\b"#, in: text)
            ?? Self.capturedInt(#"\b(?:dex|dexterity)\s*:?\s*(\d+)\b"#, in: text) {
            requirements.dex = value
        }
        if let value = Self.capturedInt(#"\b(\d+)\s*(?:int|intelligence)\b"#, in: text)
            ?? Self.capturedInt(#"\b(?:int|intelligence)\s*:?\s*(\d+)\b"#, in: text) {
            requirements.int = value
        }
        item.requires = requirements
    }

    private static func capturedInt(_ pattern: String, in text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return Int(String(text[range]))
    }

    private static func isMetadataLine(_ raw: String) -> Bool {
        let lower = raw.lowercased()
        return lower.hasPrefix("requires") || lower.hasPrefix("item level") || lower.hasPrefix("stack size")
            || lower.hasPrefix("quality") || lower.hasPrefix("level:")
    }

    private static let rollRange = try! NSRegularExpression(pattern: #"\(\s*[+\-]?\d+(?:\.\d+)?\s*-\s*[+\-]?\d+(?:\.\d+)?\s*\)"#)

    /// The advanced item view (Alt, or "advanced mod descriptions" on) puts each mod's roll range after its value:
    /// "+80(70-84) to maximum Life" -> "+80 to maximum Life".
    static func stripRollRanges(_ s: String) -> String {
        guard s.contains("(") else { return s }
        let ns = s as NSString
        return rollRange.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: ns.length), withTemplate: "")
    }

    /// "Armour: 412" -> ("Armour", "412"). Only for known property labels. Tolerates OCR junk before the
    /// label ("emS : Physical Damage: 176-313") and small typos ("Elemental Damace"), returning the real label.
    static func property(_ text: String) -> (String, String)? {
        for colon in text.indices.reversed() where text[colon] == ":" {
            let label = String(text[..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            let key = TextUtil.normalize(label)
            if knownProperties.contains(key) { return (label, value) }
            let words = key.split(separator: " ")
            for start in words.indices {
                let tail = words[start...].joined(separator: " ")
                if knownProperties.contains(tail) { return (titled(tail), value) }
                if tail.count >= 6, let hit = knownProperties.first(where: { TextUtil.similarity($0, tail) >= 0.86 }) {
                    return (titled(hit), value)
                }
            }
        }
        return nil
    }

    private static func titled(_ s: String) -> String {
        s.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    // MARK: - Modifier text and metadata

    private struct ModText {
        var text: String
        var kind: ModKind?
        var generation: ModGeneration?
    }

    private static let modTagRegex = try! NSRegularExpression(
        pattern: #"\s*\((implicits?|enchant|rune|augmented|added[ -]rune|fractured|crafted|desecrated|scourge|necropolis|sanctum|skill|veiled|delve|imbued|corrupted|prefix|suffix|eldritch|mutated|unique|vaal[ -]unique[ -]modifier)(?:\s+[^)]*)?\)\s*$"#,
        options: [.caseInsensitive]
    )
    private static let metadataTagRegex = try! NSRegularExpression(
        pattern: #"\s*\((?:max level|unscalable value)[^)]*\)\s*$"#,
        options: [.caseInsensitive]
    )

    private static func parseModTags(_ raw: String) -> ModText {
        var text = TextUtil.clean(raw)
        var kind: ModKind?
        var generation: ModGeneration?
        while true {
            let range = NSRange(location: 0, length: (text as NSString).length)
            guard let match = modTagRegex.firstMatch(in: text, range: range),
                  let tagRange = Range(match.range, in: text) else { break }
            let tag = String(text[tagRange])
            if let left = tag.firstIndex(of: "("), let right = tag.lastIndex(of: ")") {
                let inner = String(tag[tag.index(after: left)...tag.index(before: right)])
                    .trimmingCharacters(in: .whitespaces).lowercased()
                switch inner {
                case "implicit", "implicit modifier": kind = .implicit
                case "enchant", "enchant modifier": kind = .enchant
                case "rune", "rune modifier", "augmented": kind = .rune
                case "added rune", "added-rune", "added rune modifier": kind = .addedRune
                case "fractured", "fractured modifier": kind = .fractured
                case "crafted", "crafted modifier": kind = .crafted
                case "desecrated", "desecrated modifier": kind = .desecrated
                case "scourge", "scourge modifier": kind = .scourge
                case "necropolis", "necropolis modifier": kind = .necropolis
                case "sanctum", "sanctum modifier": kind = .sanctum
                case "skill", "skill modifier": kind = .skill
                case "veiled", "veiled modifier": kind = .veiled
                case "delve", "delve modifier": kind = .delve
                case "imbued", "imbued modifier": kind = .imbued
                case "corrupted", "corrupted modifier": generation = .corrupted
                case "corrupted implicit", "corrupted implicit modifier": generation = .corrupted; kind = .implicit
                case "prefix", "prefix modifier": generation = .prefix
                case "suffix", "suffix modifier": generation = .suffix
                case "veiled prefix": kind = .veiled; generation = .prefix
                case "veiled suffix": kind = .veiled; generation = .suffix
                case "eldritch", "eldritch modifier": generation = .eldritch
                case "mutated", "mutated modifier", "vaal unique modifier", "vaal-unique-modifier": generation = .mutated
                case "unique", "unique modifier": kind = .explicit
                default: break
                }
            }
            text = text.replacingCharacters(in: tagRange, with: "")
            text = text.trimmingCharacters(in: .whitespaces)
        }
        while true {
            let range = NSRange(location: 0, length: (text as NSString).length)
            guard let match = metadataTagRegex.firstMatch(in: text, range: range),
                  let tagRange = Range(match.range, in: text) else { break }
            text = text.replacingCharacters(in: tagRange, with: "")
            text = text.trimmingCharacters(in: .whitespaces)
        }
        return ModText(text: stripRollRanges(text), kind: kind, generation: generation)
    }

    private static func modInfo(for parsed: ModText, info: ModInfo?) -> ModInfo? {
        if let info { return info }
        guard parsed.kind != nil || parsed.generation != nil else { return nil }
        return ModInfo(kind: parsed.kind, generation: parsed.generation)
    }

    private static func isUnscalable(_ raw: String) -> Bool {
        TextUtil.clean(raw).lowercased().contains("unscalable value")
    }

    private static func annotateModInfo(_ input: [OCRLine]) -> [OCRLine] {
        var pending: ModInfo?
        return input.map { line in
            let text = TextUtil.clean(line.text)
            if text == separator {
                pending = nil
                return line
            }
            if isModInfoLine(text) {
                pending = parseModInfo(line.text)
                return line
            }
            guard let pending else { return line }
            var annotated = line
            annotated.modInfo = pending
            return annotated
        }
    }

    static func isModInfoLine(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespaces)
        return text.hasPrefix("{") && text.hasSuffix("}")
    }

    private static func parseModInfo(_ raw: String) -> ModInfo? {
        guard isModInfoLine(raw) else { return nil }
        let content = String(raw.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        let normalized = content
            .replacingOccurrences(of: "–", with: "—")
            .replacingOccurrences(of: "−", with: "—")
            .replacingOccurrences(of: " - ", with: " — ")
        let parts = normalized.components(separatedBy: " — ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let modText = parts.first ?? ""
        let lower = modText.lowercased()
        var kind: ModKind?
        if lower.contains("unique modifier") { kind = .explicit }
        else if lower.contains("added rune") || lower.contains("added-rune") { kind = .addedRune }
        else if lower.contains("implicit") { kind = .implicit }
        else if lower.contains("corruption enhancement") || lower.contains("corrupted enhancement") { kind = .enchant }
        else if lower.contains("enhancement") || lower.contains("enchant") { kind = .enchant }
        else if lower.contains("fractured") { kind = .fractured }
        else if lower.contains("crafted") { kind = .crafted }
        else if lower.contains("desecrated") { kind = .desecrated }
        else if lower.contains("scourge") { kind = .scourge }
        else if lower.contains("necropolis") { kind = .necropolis }
        else if lower.contains("sanctum") { kind = .sanctum }
        else if lower.contains("skill") { kind = .skill }
        else if lower.contains("veiled") { kind = .veiled }
        else if lower.contains("delve") { kind = .delve }
        else if lower.contains("imbued") { kind = .imbued }
        else if lower.contains("rune") || lower.contains("augment") { kind = .rune }

        var generation: ModGeneration?
        if lower.contains("prefix modifier") { generation = .prefix }
        else if lower.contains("suffix modifier") { generation = .suffix }
        else if lower.contains("corrupted") || lower.contains("corruption") { generation = .corrupted }
        else if lower.contains("vaal") && lower.contains("unique") { generation = .mutated }
        else if lower.contains("eldritch") || lower.contains("eater") || lower.contains("exarch") { generation = .eldritch }
        if let generation, generation == .corrupted, kind == nil, !lower.contains("implicit") { kind = .enchant }

        var name: String?
        if let opening = modText.firstIndex(of: "\""),
           let closing = modText.lastIndex(of: "\""), opening < closing {
            let candidate = String(modText[modText.index(after: opening)..<closing])
            if !candidate.isEmpty { name = candidate }
        }
        let tier = Self.capturedInt(#"\(Tier:\s*(\d+)\)"#, in: modText)
        let rank = Self.capturedInt(#"\(Rank:\s*(\d+)\)"#, in: modText)
        var tags: [String] = []
        var rollIncr: Double?
        if parts.count >= 3 {
            tags = Self.modInfoTags(parts[1])
            rollIncr = Self.modInfoRollIncrement(parts[2])
        } else if parts.count == 2 {
            if let increment = Self.modInfoRollIncrement(parts[1]) {
                rollIncr = increment
            } else {
                tags = Self.modInfoTags(parts[1])
            }
        }
        return ModInfo(kind: kind, generation: generation, name: name, tier: tier,
                       rank: rank, tags: tags, rollIncr: rollIncr)
    }

    private static func modInfoTags(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func modInfoRollIncrement(_ text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: #"^(.+)%\s+Increased$"#, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return Double(String(text[range]).trimmingCharacters(in: .whitespaces))
    }

    private func modLine(_ raw: String, color: TextColor, info: ModInfo?) -> ModLine? {
        let parsed = Self.parseModTags(raw)
        guard !parsed.text.isEmpty, let match = data.matchStat(parsed.text) else { return nil }
        let kind = self.kind(for: color, match: match, info: info, tag: parsed.kind)
        return ModLine(text: parsed.text, kind: kind, values: match.values,
                       generation: self.generation(for: color, tag: parsed.generation, info: info),
                       info: Self.modInfo(for: parsed, info: info), unscalable: Self.isUnscalable(raw))
    }

    private func multiLineMod(in block: [OCRLine], start: Int) -> (ModLine, Int)? {
        guard start + 1 < block.count else { return nil }
        let first = Self.parseModTags(TextUtil.clean(block[start].text))
        var parts = [first.text]
        var kindHint = first.kind ?? block[start].modInfo?.kind
        var generationHint = self.generation(for: block[start].color, tag: first.generation, info: block[start].modInfo)
        var infoHint = Self.modInfo(for: first, info: block[start].modInfo)
        var best: (ModLine, Int)?
        let upper = min(block.count, start + 9)
        for end in (start + 1)..<upper {
            let nextText = TextUtil.clean(block[end].text)
            if nextText.isEmpty || nextText == Self.separator || Self.isModInfoLine(nextText) { break }
            let parsed = Self.parseModTags(nextText)
            parts.append(parsed.text)
            if let kind = parsed.kind ?? block[end].modInfo?.kind { kindHint = kind }
            if let generation = self.generation(for: block[end].color, tag: parsed.generation, info: block[end].modInfo) {
                generationHint = generation
            }
            if block[end].modInfo != nil {
                infoHint = block[end].modInfo
            } else if infoHint == nil {
                infoHint = Self.modInfo(for: parsed, info: nil)
            }
            let joined = parts.joined(separator: "\n")
            guard let match = data.matchStat(joined), match.stats.contains(where: { $0.text.contains("\n") }) else { continue }
            let kind = self.kind(for: block[start].color, match: match, info: infoHint, tag: kindHint)
            let unscalable = (start...end).contains(where: { Self.isUnscalable(block[$0].text) })
            best = (ModLine(text: joined, kind: kind, values: match.values, generation: generationHint,
                            info: infoHint, unscalable: unscalable), end + 1)
        }
        return best
    }

    private func generation(for color: TextColor, tag: ModGeneration?, info: ModInfo?) -> ModGeneration? {
        let colorGeneration: ModGeneration? = color == .corrupted ? .corrupted : nil
        return tag ?? info?.generation ?? colorGeneration
    }

    private func kind(for color: TextColor, match: (stats: [TradeStat], values: [Double], score: Double)?,
                      info: ModInfo?, tag: ModKind?) -> ModKind {
        if let tag { return tag }
        if let info, let kind = info.kind { return kind }
        var types: Set<String> = []
        if let match { types = Set(match.stats.map(\.type)) }
        switch color {
        case .white, .grey:
            return types.contains("implicit") ? .implicit : .explicit
        case .enchant:
            if data.game == .poe1 { return .crafted }
            if types.contains("enchant") { return .enchant }
            if types.contains("augment") || types.contains("rune") || types.contains("added-rune") { return .rune }
            return .enchant
        case .fractured: return .fractured
        case .desecrated: return .desecrated
        case .corrupted: return types.contains("enchant") ? .enchant : .explicit
        default: return .explicit
        }
    }

    private func classifyImplicitBlocks(_ blocks: inout [[ModLine]]) {
        for blockIndex in blocks.indices {
            for modIndex in blocks[blockIndex].indices {
                guard let match = data.matchStat(blocks[blockIndex][modIndex].text) else { continue }
                let types = Set(match.stats.map(\.type))
                if blocks[blockIndex][modIndex].kind == .explicit, types.count == 1,
                   let onlyType = types.first, let inferred = ModKind(tradeType: onlyType) {
                    blocks[blockIndex][modIndex].kind = inferred
                } else if blocks[blockIndex][modIndex].kind == .explicit && types.contains("implicit") && !types.contains("explicit") {
                    blocks[blockIndex][modIndex].kind = .implicit
                }
            }
        }

        for blockIndex in blocks.indices {
            for anchor in blocks[blockIndex].indices where statTypes(for: blocks[blockIndex][anchor].text)?.contains("implicit") == true
                && statTypes(for: blocks[blockIndex][anchor].text)?.contains("explicit") == false {
                var currentBlock = blockIndex
                var current = anchor
                while true {
                    if current > 0 {
                        current -= 1
                    } else if currentBlock > 0 {
                        currentBlock -= 1
                        current = blocks[currentBlock].count - 1
                    } else {
                        break
                    }
                    guard currentBlock < blocks.count, !blocks[currentBlock].isEmpty else { break }
                    let mod = blocks[currentBlock][current]
                    guard let types = statTypes(for: mod.text), types.contains("implicit") else { break }
                    if mod.info?.kind != nil || mod.info?.generation != nil { break }
                    if mod.kind == .implicit { continue }
                    guard mod.kind == .explicit || (data.game == .poe1 && mod.kind == .crafted) else { break }
                    blocks[currentBlock][current].kind = .implicit
                }
            }
        }

        let plainBlocks = blocks.indices.filter { idx in
            !blocks[idx].isEmpty && !blocks[idx].contains(where: { $0.info?.kind != nil || $0.info?.generation != nil }) && blocks[idx].allSatisfy {
                $0.kind == .explicit || (data.game == .poe1 && $0.kind == .crafted)
            } && blocks[idx].contains { $0.kind == .explicit }
        }
        if plainBlocks.count >= 2 {
            let first = plainBlocks[0]
            blocks[first] = blocks[first].map { mod in
                var copy = mod
                if copy.kind == .explicit && copy.info?.kind == nil && copy.info?.generation == nil { copy.kind = .implicit }
                return copy
            }
        }
    }

    private func statTypes(for text: String) -> Set<String>? {
        guard let match = data.matchStat(text) else { return nil }
        return Set(match.stats.map(\.type))
    }

    private func shouldPreserveUnknown(_ raw: String, color: TextColor, rarity: Rarity) -> Bool {
        if rarity != .unique { return true }
        if color != .unique { return true }
        return Self.looksLikeModifier(raw)
    }

    private static func looksLikeModifier(_ raw: String) -> Bool {
        let lower = " " + raw.lowercased() + " "
        if !TextUtil.numbers(in: raw).isEmpty { return true }
        let markers = [
            " increased", " reduced", " to ", " has ", " have ", " grants ", " grant ", " chance", " cannot",
            " can ", " allows", " prevents", " removes", " gains", " per ", " while ", " during ", " socket",
            " legacy", " allocates", " charm", " modifier", " skill", " damage", " life", " mana", " resistance",
            " armour", " evasion", " energy shield", " movement speed", " attribute", " level", " veiled", " fractured",
        ]
        return markers.contains { lower.contains($0) }
    }

    private func unknownMod(_ raw: String, color: TextColor, info: ModInfo?) -> ModLine {
        let parsed = Self.parseModTags(raw)
        let kind = parsed.kind ?? info?.kind ?? self.kind(for: color, match: nil, info: info, tag: nil)
        return ModLine(text: parsed.text, kind: kind, values: TextUtil.numbers(in: parsed.text),
                       generation: self.generation(for: color, tag: parsed.generation, info: info),
                       info: Self.modInfo(for: parsed, info: info), unscalable: Self.isUnscalable(raw))
    }

    // MARK: - Blocks

    /// Splits lines into blocks using explicit separators or vertical gaps between OCR boxes.
    static func blocks(from lines: [OCRLine]) -> [[OCRLine]] {
        let hasRects = lines.contains { $0.rect != .zero }
        var blocks: [[OCRLine]] = [[]]
        if !hasRects {
            for l in lines {
                if TextUtil.clean(l.text) == separator { if !(blocks.last?.isEmpty ?? true) { blocks.append([]) } }
                else { blocks[blocks.count - 1].append(l) }
            }
            return blocks.filter { !$0.isEmpty }
        }
        let heights = lines.map(\.rect.height).sorted()
        let h = heights.isEmpty ? 20 : heights[heights.count / 2]
        for (i, l) in lines.enumerated() {
            if i > 0 {
                let prev = lines[i - 1]
                let gap = l.rect.minY - prev.rect.maxY
                if gap > 0.75 * h || (i == 1 && prev.rect.height > h * 1.15 && gap > 0.35 * h) {
                    blocks.append([])
                }
            }
            blocks[blocks.count - 1].append(l)
        }
        return blocks.filter { !$0.isEmpty }
    }
}

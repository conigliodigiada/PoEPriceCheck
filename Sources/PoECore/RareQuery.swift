import Foundation

/// One searchable condition shown in the panel with an on/off toggle.
public struct StatFilter: Identifiable, Sendable, Equatable, Codable {
    public enum Target: Codable, Sendable, Equatable {
        case stat(String)        // trade stat id, goes in query.stats
        case equipment(String)   // equipment_filters key: es, ar, ev, dps, pdps, edps, spirit, block
    }
    public var id: String { label }
    private var baseEditorKey: String {
        let targetKey: String
        switch target {
        case let .stat(id): targetKey = id
        case let .equipment(key): targetKey = "equipment:\(key)"
        }
        let kindKey = kind?.rawValue ?? "any"
        let generationKey = generation?.rawValue ?? "any"
        return "\(targetKey)|\(label)|\(sources.joined(separator: "|"))|\(kindKey)|\(generationKey)|\(negative ? "negative" : "positive")"
    }
    public var editorKey: String {
        occurrence == 0 ? baseEditorKey : "\(baseEditorKey)|\(occurrence)"
    }
    public var label: String          // "+# total maximum Life"
    public var target: Target
    public var rolled: Double         // value on the item (summed for pseudo)
    public var weight: Int            // higher = more important to value
    public var enabled: Bool
    public var sources: [String]      // tooltip lines that fed this filter
    public var kind: ModKind? = nil
    public var generation: ModGeneration? = nil
    public var negative = false
    /// Stats without a number, such as anoints ("Allocates Flip the Script"): searched by id alone.
    public var valueless = false
    /// Exact minimum typed by the user in the panel; overrides the margin-based minimum for this stat only.
    public var minOverride: Double? = nil
    /// Per-stat margin override; when set, the global search margin doesn't apply to this stat.
    public var marginOverride: Double? = nil
    /// Exact maximum typed by the user in the panel; adds an upper bound to the trade stat value.
    public var maxOverride: Double? = nil
    public var occurrence: Int = 0
    public var info: ModInfo? = nil
    /// Curated direction: when .lower, the query uses an upper bound instead of a minimum.
    public var better: StatMeta.Better? = nil
    /// Trade inversion: query bounds are transformed as (min, max) -> (-max, -min), as in EE2.
    public var tradeInvert = false

    static func assignOccurrences(to filters: inout [StatFilter]) {
        var counts: [String: Int] = [:]
        for index in filters.indices {
            let base = filters[index].baseEditorKey
            let occurrence = counts[base, default: 0]
            filters[index].occurrence = occurrence
            counts[base] = occurrence + 1
        }
    }

    public func minValue(margin: Double) -> Double {
        if let exact = minOverride { return exact }
        let m = marginOverride ?? margin
        // Small whole numbers (+2 skill levels, 3 charm slots) aren't shaved: 4 -> 3.6 would mean 3.
        if rolled == rolled.rounded(), abs(rolled) < 10 { return rolled }
        let v = rolled * (1 - m)
        return abs(rolled) >= 10 ? floor(v) : (v * 100).rounded(.down) / 100
    }

    /// Upper bound for stats where a lower roll is better (curated better = .lower).
    public func maxValue(margin: Double) -> Double {
        if let exact = maxOverride { return exact }
        let m = marginOverride ?? margin
        if rolled == rolled.rounded(), abs(rolled) < 10 { return rolled }
        let v = rolled * (1 + m)
        return abs(rolled) >= 10 ? ceil(v) : (v * 100).rounded(.up) / 100
    }

    /// True when the user set a manual minimum, maximum or per-stat margin for this filter.
    public var isCustomized: Bool { minOverride != nil || marginOverride != nil || maxOverride != nil }

    public func effectiveMargin(_ global: Double) -> Double { marginOverride ?? global }

    public mutating func setExactMin(_ value: Double?) {
        minOverride = value
        if value != nil { marginOverride = nil }
    }

    public mutating func adjustMargin(_ delta: Double, global: Double) {
        minOverride = nil
        let base = marginOverride ?? global
        marginOverride = min(0.6, max(0, ((base + delta) * 100).rounded() / 100))
    }

    public mutating func resetCustom() {
        minOverride = nil
        marginOverride = nil
        maxOverride = nil
    }

    public func display(margin: Double) -> String {
        if valueless { return label }
        if negative {
            let magnitude = Self.fmt(abs(minValue(margin: margin)))
            if label.contains("# to #") { return label.replacingOccurrences(of: "# to #", with: "avg -\(magnitude)") }
            if label.lowercased().contains("increased") {
                var text = label.replacingOccurrences(of: "#", with: magnitude)
                text = text.replacingOccurrences(of: "increased", with: "reduced", options: .caseInsensitive)
                return text
            }
            return label.replacingOccurrences(of: "#", with: "-\(magnitude)")
        }
        let v = Self.fmt(minValue(margin: margin)) + "+"
        // "Adds # to # Fire Damage" is searched by its average.
        if label.contains("# to #") {
            return label.replacingOccurrences(of: "# to #", with: "avg \(v)")
        }
        return label.replacingOccurrences(of: "#", with: v)
    }

    public static func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v)
    }
}

public struct RareSearch: Sendable, Equatable, Codable {
    public var filters: [StatFilter]
    public var margin: Double
    public var category: String?
    public var baseType: String?
    /// Unique item name: when set, the trade query searches by this name (plus base type and stat filters).
    public var uniqueName: String? = nil
    public var useBaseType: Bool
    public var itemLevel: Int?
    public var useItemLevel: Bool
    public var nonCorruptedOnly: Bool
    public var status: String
    /// Unidentified items: search unidentified listings of at least this tier (PoE 2; PoE 1 has no tiers).
    public var unidentifiedTier: Int?
    /// PoE 1: minimum linked sockets (5L/6L), picked in the panel since OCR can't see sockets.
    public var links: Int?
    public var game: Game = .poe2
    /// Human-readable notes about what auto-relaxation changed.
    public var relaxNotes: [String] = []
    /// Item quality minimum, sent as type_filters.quality.min when useQuality is true.
    public var quality: Int? = nil
    /// Whether the quality filter is enabled (exceptional quality on categories where it drives value).
    public var useQuality = false
    /// Exact map/waystone tier, sent as map_filters.map_tier min=max.
    public var mapTier: Int? = nil
    /// Area level minimum, sent as misc_filters.area_level.min for map-like items.
    public var areaLevel: Int? = nil
    /// Exclude mirrored listings for normal/magic/rare searches, mirroring EE2 defaults.
    public var excludeMirrored = false
    /// Exclude sanctified listings for non-corrupted normal/magic/rare searches.
    public var excludeSanctified = false
    /// Optional for compatibility with saved searches written before this filter existed.
    public var excludeFractured: Bool? = nil
    /// Whether map tier and area level filters are enabled (default on when present).
    public var useMapTier = false
    public var useAreaLevel = false
    /// Whether the unidentified tier filter is enabled (default on for unidentified items).
    public var useUnidentifiedTier = false

    public var itemLevelFloor: Int? { itemLevel.map { max(1, $0 - 10) } }

    public func queryJSON() -> [String: Any] {
        var statFilters: [[String: Any]] = []
        var propertyGroups: [String: [String: Any]] = [:]
        var seenValueless = Set<String>()
        for f in filters where f.enabled {
            if f.valueless {
                if case let .stat(id) = f.target {
                    if seenValueless.contains(id) { continue }
                    seenValueless.insert(id)
                    statFilters.append(["id": id])
                    continue
                }
            }
            var value: [String: Any] = [:]
            if f.negative {
                value["max"] = -abs(f.minValue(margin: margin))
                if let max = f.maxOverride { value["min"] = -abs(max) }
            } else {
                var minBound: Double? = f.minValue(margin: margin)
                var maxBound: Double? = f.maxOverride
                if f.better == .notComparable && !f.isCustomized {
                    maxBound = f.maxValue(margin: margin)
                } else if f.better == .lower && !f.isCustomized {
                    minBound = nil
                    maxBound = f.maxValue(margin: margin)
                }
                if f.tradeInvert {
                    let invertedMin = maxBound.map { -$0 }
                    let invertedMax = minBound.map { -$0 }
                    minBound = invertedMin
                    maxBound = invertedMax
                }
                if let minBound { value["min"] = minBound }
                if let maxBound { value["max"] = maxBound }
            }
            switch f.target {
            case let .stat(id) where f.valueless: statFilters.append(["id": id])
            case let .stat(id): statFilters.append(["id": id, "value": value])
            case let .equipment(key): propertyGroups[game.propertyFilterGroup(key), default: [:]][key] = value
            }
        }
        var typeFilters: [String: Any] = ["rarity": ["option": uniqueName == nil ? "nonunique" : "unique"]]
        if let c = category, !useBaseType { typeFilters["category"] = ["option": c] }
        if useItemLevel, let floor = itemLevelFloor { typeFilters["ilvl"] = ["min": floor] }
        if useQuality, let quality { typeFilters["quality"] = ["min": quality] }
        var filters: [String: Any] = ["type_filters": ["filters": typeFilters]]
        for (group, values) in propertyGroups { filters[group] = ["filters": values] }
        if let links { filters["socket_filters"] = ["filters": ["links": ["min": links]]] }
        if useMapTier, let mapTier { filters["map_filters"] = ["filters": ["map_tier": ["min": mapTier, "max": mapTier]]] }
        var misc: [String: Any] = [:]
        if useAreaLevel, let areaLevel { misc["area_level"] = ["min": areaLevel] }
        if nonCorruptedOnly { misc["corrupted"] = ["option": "false"] }
        if excludeMirrored { misc["mirrored"] = ["option": "false"] }
        if excludeSanctified { misc["sanctified"] = ["option": "false"] }
        if excludeFractured == true { misc["fractured_item"] = ["option": "false"] }
        if useUnidentifiedTier, let tier = unidentifiedTier {
            misc["identified"] = ["option": "false"]
            if game == .poe2 { misc["unidentified_tier"] = ["min": tier] }
        }
        if !misc.isEmpty { filters["misc_filters"] = ["filters": misc] }

        var query: [String: Any] = [
            "status": ["option": status],
            "stats": [["type": "and", "filters": statFilters]],
            "filters": filters,
        ]
        if (useBaseType || category == nil), let b = baseType { query["type"] = b }
        if let uniqueName { query["name"] = uniqueName }
        return ["query": query, "sort": ["price": "asc"]]
    }

    /// Next looser search, or nil when nothing is left to relax.
    public func relaxed() -> RareSearch? {
        var s = self
        if s.useItemLevel, s.itemLevel != nil {
            s.useItemLevel = false
            s.relaxNotes.append("dropped item level floor")
            return s
        }
        if s.useBaseType, s.category != nil, s.uniqueName == nil {
            s.useBaseType = false
            s.relaxNotes.append("any \(s.category!) base")
            return s
        }
        // A wider margin only helps filters with a value (not anoints).
        let hasValues = s.filters.contains { $0.enabled && !$0.valueless }
        if hasValues, s.margin < 0.2 {
            s.margin = 0.2
            s.relaxNotes.append("margin widened to 20%")
            return s
        }
        let enabled = s.filters.indices.filter { s.filters[$0].enabled }
        if enabled.count > 1, s.uniqueName == nil {
            // Least important = lowest weight; among ties the last one listed.
            let idx = enabled.min { a, b in
                s.filters[a].weight != s.filters[b].weight ? s.filters[a].weight < s.filters[b].weight : a > b
            }!
            s.filters[idx].enabled = false
            s.relaxNotes.append("dropped \(s.filters[idx].label)")
            return s
        }
        if hasValues, s.margin < 0.35 {
            s.margin = 0.35
            s.relaxNotes.append("margin widened to 35%")
            return s
        }
        return nil
    }
}

/// Builds the fuzzy rare search: value-driving stats only, pseudo totals, min-only values.
public struct RareQueryBuilder {
    let data: GameData
    public var margin: Double
    public var maxEnabled: Int
    public var status: String

    public init(data: GameData, margin: Double = 0.1, maxEnabled: Int = 6, status: String = "available") {
        self.data = data
        self.margin = margin
        self.maxEnabled = maxEnabled
        self.status = status
    }

    private enum Pseudo: String {
        case life = "pseudo.pseudo_total_life"
        case mana = "pseudo.pseudo_total_mana"
        case es = "pseudo.pseudo_total_energy_shield"
        case eleRes = "pseudo.pseudo_total_elemental_resistance"
        case chaosRes = "pseudo.pseudo_total_chaos_resistance"
        case str = "pseudo.pseudo_total_strength"
        case dex = "pseudo.pseudo_total_dexterity"
        case int = "pseudo.pseudo_total_intelligence"
    }

    public func build(_ item: ParsedItem) -> RareSearch {
        let cat = item.category ?? ""
        let isArmour = cat.hasPrefix("armour")
        let isWeapon = cat.hasPrefix("weapon")
        let preferLocal = isArmour || isWeapon

        var pseudo: [Pseudo: (Double, [String], ModInfo?)] = [:]
        func add(_ p: Pseudo, _ v: Double, _ src: String, _ info: ModInfo? = nil) {
            let cur = pseudo[p] ?? (0, [], nil)
            pseudo[p] = (cur.0 + v, cur.1 + [src], cur.2 ?? info)
        }
        var filters: [StatFilter] = []

        func makeFilter(_ mod: ModLine, _ stat: TradeStat, rolled: Double, negative: Bool,
                        weight: Int, valueless: Bool = false) -> StatFilter {
            StatFilter(label: stat.text.replacingOccurrences(of: " (Local)", with: ""),
                       target: .stat(stat.id), rolled: rolled, weight: weight, enabled: false, sources: [mod.text],
                       kind: mod.kind, generation: mod.generation, negative: negative, valueless: valueless,
                       info: mod.info, better: data.meta(for: stat.id)?.better)
        }

        for mod in item.mods {
            guard let match = data.matchStat(mod.text) else { continue }
            let stat: TradeStat
            if let id = mod.statID, let matched = match.stats.first(where: { $0.id == id }) {
                stat = matched
            } else if let picked = data.pick(match.stats, kind: mod.kind, preferLocal: preferLocal) {
                stat = picked
            } else {
                continue
            }
            let key = TextUtil.templateKey(stat.text.replacingOccurrences(of: " (Local)", with: ""))
            let normalizedStat = TextUtil.normalize(stat.text)
            if normalizedStat.hasPrefix("grants skill") && ["parry", "raise shield", "spear throw"].contains(where: { normalizedStat.hasSuffix($0) }) {
                continue
            }
            let incrementedValues = mod.info?.applyingRollIncrement(to: match.values) ?? match.values
            let values = mod.isUnscalable ? match.values : incrementedValues
            let avg = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
            let isValueless = values.isEmpty && !stat.text.contains("#")

            if isValueless {
                let finalStat: TradeStat
                if cat == "accessory.amulet", key.hasPrefix("allocates "),
                   let anoint = data.pick(match.stats, kind: .enchant, preferLocal: false) {
                    finalStat = anoint
                } else {
                    finalStat = stat
                }
                let weight = key.hasPrefix("allocates ") ? 8 : max(5, Self.weight(key, isWeapon: isWeapon, local: finalStat.isLocal))
                var filter = makeFilter(mod, finalStat, rolled: 0, negative: false, weight: weight, valueless: true)
                if finalStat.type == "enchant" { filter.kind = .enchant }
                filters.append(filter)
                continue
            }

            let covered = Self.coveredByProperties(key, isArmour: isArmour, isWeapon: isWeapon)
            if covered {
                guard avg != 0 else { continue }
                filters.append(makeFilter(mod, stat, rolled: abs(avg), negative: avg < 0, weight: 1))
                continue
            }

            // Pseudo totals
            if key == "# to maximum life" { add(.life, avg, mod.text, mod.info); continue }
            if key == "# to maximum mana" { add(.mana, avg, mod.text, mod.info); continue }
            if key == "# to maximum energy shield", !stat.isLocal { add(.es, avg, mod.text, mod.info); continue }
            if key.contains("resistance"), !key.contains("maximum"), !key.contains("penetrat"), key.hasPrefix("#% to") {
                if key.contains("all elemental") { add(.eleRes, avg * 3, mod.text, mod.info); continue }
                var counted = false
                for el in ["fire", "cold", "lightning"] where key.contains(el) { add(.eleRes, values.first ?? avg, mod.text, mod.info); counted = true }
                if key.contains("chaos") { add(.chaosRes, values.first ?? avg, mod.text, mod.info); counted = true }
                if counted { continue }
            }
            if key.hasPrefix("# to ") && (key.contains("strength") || key.contains("dexterity") || key.contains("intelligence") || key.contains("all attributes")) {
                let v = values.first ?? avg
                let all = key.contains("all attributes")
                if all || key.contains("strength") { add(.str, v, mod.text, mod.info) }
                if all || key.contains("dexterity") { add(.dex, v, mod.text, mod.info) }
                if all || key.contains("intelligence") { add(.int, v, mod.text, mod.info) }
                continue
            }

            guard avg != 0 else { continue }
            let weight = Self.weight(key, isWeapon: isWeapon, local: stat.isLocal)
            filters.append(makeFilter(mod, stat, rolled: abs(avg), negative: avg < 0, weight: weight))
        }

        // PoE 1's pseudo totals count life from Strength and mana from Intelligence (1 per 2 points).
        if data.game == .poe1 {
            if let life = pseudo[.life], let str = pseudo[.str] { pseudo[.life] = (life.0 + (str.0 / 2).rounded(.down), life.1 + str.1, life.2 ?? str.2) }
            if let mana = pseudo[.mana], let int = pseudo[.int] { pseudo[.mana] = (mana.0 + (int.0 / 2).rounded(.down), mana.1 + int.1, mana.2 ?? int.2) }
        }

        let pseudoMeta: [(Pseudo, Int)] = [(.life, 9), (.eleRes, 8), (.chaosRes, 6), (.es, 6), (.str, 4), (.dex, 4), (.int, 4), (.mana, 3)]
        for (p, w) in pseudoMeta {
            guard let (v, src, info) = pseudo[p], v != 0, let stat = data.pseudoStats[p.rawValue] else { continue }
            filters.append(StatFilter(label: stat.text, target: .stat(p.rawValue), rolled: abs(v), weight: w,
                                      enabled: false, sources: src, kind: nil, generation: nil, negative: v < 0, info: info))
        }

        filters += propertyFilters(item, isArmour: isArmour, isWeapon: isWeapon)
        StatFilter.assignOccurrences(to: &filters)

        // Enable the most valuable ones.
        let order = filters.indices.sorted { filters[$0].weight > filters[$1].weight }
        for (rank, idx) in order.enumerated() where filters[idx].weight >= 5 && rank < maxEnabled {
            filters[idx].enabled = true
        }
        // Nothing valuable: still search on the best thing the item has so results resemble it.
        if !filters.contains(where: \.enabled), let best = order.first, filters[best].weight >= 2 {
            filters[best].enabled = true
        }
        if item.veiled {
            for index in filters.indices { filters[index].enabled = false }
        }
        filters.sort { $0.weight != $1.weight ? $0.weight > $1.weight : $0.label < $1.label }

        // Quality filter, mirroring EE2: only exceptional quality on categories where it drives
        // value; flasks enable above 20, charms above 10, and rare items stay disabled.
        var quality: Int?
        var useQuality = false
        if let q = item.quality, q > 0 {
            quality = q
            let isCharm = cat == "charm" || cat.hasPrefix("charm.") || cat == "flask.charm"
            let isFlask = !isCharm && cat.hasPrefix("flask")
            let useful = isFlask || isCharm || cat.hasPrefix("weapon") || cat.hasPrefix("armour") || cat.hasPrefix("tincture")
            if isFlask {
                useQuality = q > 20
            } else if useful && q > 20 && item.rarity != .rare {
                useQuality = true
            } else if isCharm && q >= 10 {
                useQuality = true
            }
        }

        // Map-like items carry an exact tier and an area level; EE2 searches the same tier
        // (map_tier min=max) and uses area level as a minimum.
        var mapTier: Int?
        var areaLevel: Int?
        if cat.hasPrefix("map") {
            mapTier = Self.propertyInt(item.properties["Map Tier"]) ?? Self.propertyInt(item.properties["Waystone Tier"])
            if mapTier == nil, cat == "map.waystone", let base = item.baseType, base.hasPrefix("Waystone (Tier") {
                mapTier = Self.propertyInt(base)
            }
            areaLevel = Self.propertyInt(item.properties["Area Level"])
        }

        // EE2 excludes mirrored listings for normal/magic/rare searches, and sanctified listings
        // only when the item is not corrupted; mirrored/sanctified items themselves get no filter.
        let nonUnique = item.rarity == .normal || item.rarity == .magic || item.rarity == .rare
        let excludeMirrored = nonUnique && !item.mirrored
        let excludeSanctified = nonUnique && !item.sanctified && !item.corrupted

        let unidentifiedTier = item.unidentified ? Int(item.properties["Unidentified Tier"] ?? "") ?? 1 : nil

        return RareSearch(filters: filters, margin: margin, category: item.category, baseType: item.baseType,
                          useBaseType: item.category == nil, itemLevel: item.itemLevel, useItemLevel: item.itemLevel != nil,
                          nonCorruptedOnly: !item.corrupted, status: status,
                          unidentifiedTier: unidentifiedTier,
                          game: data.game, quality: quality, useQuality: useQuality,
                          mapTier: mapTier, areaLevel: areaLevel,
                          excludeMirrored: excludeMirrored, excludeSanctified: excludeSanctified,
                          useMapTier: mapTier != nil, useAreaLevel: areaLevel != nil,
                          useUnidentifiedTier: unidentifiedTier != nil)
    }

    private static func propertyInt(_ value: String?) -> Int? {
        guard let value, let number = TextUtil.numbers(in: value).first else { return nil }
        return Int(abs(number))
    }

    /// Local defence and weapon damage mods are already reflected in the item's
    /// Armour/Evasion/ES and DPS properties, which are searched instead.
    static func coveredByProperties(_ key: String, isArmour: Bool, isWeapon: Bool) -> Bool {
        if isArmour {
            let local: Set<String> = [
                "# to maximum energy shield", "# to armour", "# to evasion rating",
                "#% increased energy shield", "#% increased armour", "#% increased evasion rating",
                "#% increased armour and evasion", "#% increased armour and energy shield",
                "#% increased evasion and energy shield", "#% increased armour evasion and energy shield",
            ]
            return local.contains(key)
        }
        if isWeapon {
            let local: Set<String> = [
                "adds # to # physical damage", "adds # to # fire damage", "adds # to # cold damage",
                "adds # to # lightning damage", "adds # to # chaos damage",
                "#% increased physical damage", "#% increased attack speed",
            ]
            return local.contains(key)
        }
        return false
    }

    /// How much a stat tends to drive price. >= 5 is searched by default.
    /// PoE 1 and PoE 2 word most stats differently ("Critical Strike" vs "Critical Hit"), so one table serves both.
    static func weight(_ key: String, isWeapon: Bool, local: Bool) -> Int {
        let rules: [(String, Int)] = [
            ("to level of all", 10), ("movement speed", 10), ("to spirit", 8),
            ("critical damage bonus", 6), ("critical hit chance", local ? 4 : 6),
            // PoE 1
            ("to all maximum resistances", 9), ("to level of socketed", 7), ("suppress spell damage", 8),
            ("critical strike multiplier", 6), ("critical strike chance", local ? 4 : 6),
            ("damage over time multiplier", 6), ("reservation efficiency", 6),
            ("increased spell damage", 6), ("gain #% of damage as extra", 6), ("damage as extra", 6),
            ("increased fire damage", 5), ("increased cold damage", 5), ("increased lightning damage", 5),
            ("increased chaos damage", 5), ("increased elemental damage", 5), ("increased physical damage", 5),
            ("increased projectile damage", 5), ("increased attack damage", 5), ("minion", 5),
            ("allies in your presence deal", 5),
            ("attack speed", 6), ("cast speed", 6), ("rarity of items", 5),
            ("increased maximum life", 5), ("increased maximum energy shield", 5), ("increased maximum mana", 3),
            ("to accuracy rating", 2), ("regeneration", 3), ("leech", 3), ("recoup", 3),
            ("on kill", 1), ("light radius", 1), ("stun", 1), ("thorns", 1), ("attribute requirements", 0),
            ("charm", 3), ("flask", 3), ("block", 3),
        ]
        for (pattern, w) in rules where key.contains(pattern) { return w }
        return 3
    }

    private func propertyFilters(_ item: ParsedItem, isArmour: Bool, isWeapon: Bool) -> [StatFilter] {
        var out: [StatFilter] = []
        func prop(_ names: [String]) -> String? {
            for n in names { if let v = item.properties.first(where: { TextUtil.normalize($0.key) == n })?.value { return v } }
            return nil
        }
        if isArmour {
            for (names, key, label) in [(["energy shield"], "es", "Energy Shield: #"),
                                        (["armour"], "ar", "Armour: #"),
                                        (["evasion rating"], "ev", "Evasion: #")] {
                if let v = prop(names).flatMap({ TextUtil.numbers(in: $0).first }), v > 0 {
                    out.append(StatFilter(label: label, target: .equipment(key), rolled: v, weight: 7, enabled: false, sources: []))
                }
            }
        }
        if let v = prop(["spirit"]).flatMap({ TextUtil.numbers(in: $0).first }), v > 0 {
            out.append(StatFilter(label: "Spirit: #", target: .equipment("spirit"), rolled: v, weight: 8, enabled: false, sources: []))
        }
        if isWeapon, let aps = prop(["attacks per second"]).flatMap({ TextUtil.numbers(in: $0).first }), aps > 0 {
            func avgDamage(_ s: String?) -> Double {
                guard let s else { return 0 }
                let n = TextUtil.numbers(in: s.replacingOccurrences(of: "-", with: " - ")).map(abs)
                var total = 0.0
                var i = 0
                while i + 1 < n.count { total += (n[i] + n[i + 1]) / 2; i += 2 }
                return total
            }
            let phys = avgDamage(prop(["physical damage"])) * aps
            var ele = avgDamage(prop(["elemental damage"]))
            if ele == 0 { ele = ["fire damage", "cold damage", "lightning damage"].map { avgDamage(prop([$0])) }.reduce(0, +) }
            ele *= aps
            let total = phys + ele + avgDamage(prop(["chaos damage"])) * aps
            if total > 0 {
                let physHeavy = phys / total >= 0.6, eleHeavy = ele / total >= 0.6
                out.append(StatFilter(label: "DPS: #", target: .equipment("dps"), rolled: total.rounded(),
                                      weight: physHeavy || eleHeavy ? 4 : 10, enabled: false, sources: []))
                if phys > 0 {
                    out.append(StatFilter(label: "Physical DPS: #", target: .equipment("pdps"), rolled: phys.rounded(),
                                          weight: physHeavy ? 10 : 4, enabled: false, sources: []))
                }
                if ele > 0 {
                    out.append(StatFilter(label: "Elemental DPS: #", target: .equipment("edps"), rolled: ele.rounded(),
                                          weight: eleHeavy ? 10 : 4, enabled: false, sources: []))
                }
            }
        }
        return out
    }
}

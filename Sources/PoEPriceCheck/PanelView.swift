import PoECore
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: PanelModel

    private var z: CGFloat { model.zoom }
    private func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size * z, weight: weight) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8 * z) {
            header
            Divider().overlay(Color.white.opacity(0.15))
            content
            footer
        }
        .padding(12 * z)
        .frame(width: 430 * z, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10 * z).fill(Color(red: 0.07, green: 0.065, blue: 0.06).opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 10 * z).stroke(Color(red: 0.55, green: 0.45, blue: 0.3).opacity(0.7), lineWidth: 1))
        .foregroundStyle(Color(white: 0.88))
        .environment(\.colorScheme, .dark)
    }

    // MARK: Header

    private var rarityColor: Color {
        switch model.item?.rarity {
        case .rare: return Color(red: 1, green: 1, blue: 0.47)
        case .unique: return Color(red: 0.86, green: 0.47, blue: 0.2)
        case .magic: return Color(red: 0.55, green: 0.55, blue: 1)
        case .currency: return Color(red: 0.8, green: 0.75, blue: 0.6)
        case .gem: return Color(red: 0.2, green: 0.75, blue: 0.7)
        default: return Color(white: 0.9)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2 * z) {
                if let item = model.item {
                    Text(item.name ?? item.baseType ?? "Unknown item").font(font(16, .semibold)).foregroundStyle(rarityColor)
                    if let b = item.baseType, b != item.name {
                        Text(b).font(font(13)).foregroundStyle(rarityColor.opacity(0.85))
                    }
                    let bits = [item.itemLevel.map { "iLvl \($0)" }, item.stackSize.map { "Stack \($0)" },
                                item.gemLevel.map { "Lvl \($0)" }, item.quality.map { "Q \($0)%" },
                                item.properties["Map Tier"].map { "Map T \($0)" },
                                item.properties["Waystone Tier"].map { "Waystone T \($0)" },
                                item.properties["Area Level"].map { "AL \($0)" },
                                item.requires.map { "Req: \($0.description)" },
                                item.corrupted ? "Corrupted" : nil, item.mirrored ? "Mirrored" : nil,
                                item.fractured ? "Fractured" : nil, item.veiled ? "Veiled" : nil,
                                item.sanctified ? "Sanctified" : nil, item.synthesised ? "Synthesised" : nil,
                                item.unidentified ? "Unidentified" : nil,
                                item.influences.isEmpty ? nil : item.influences.joined(separator: "+")].compactMap { $0 }
                    if !bits.isEmpty { Text(bits.joined(separator: " · ")).font(font(11)).foregroundStyle(.secondary) }
                    let extra = Self.extraProperties(of: item)
                    if !extra.isEmpty {
                        Text(extra.joined(separator: " · ")).font(font(11)).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Price check").font(font(16, .semibold))
                }
            }
            Spacer()
            Button { model.onClose?() } label: { Image(systemName: "xmark").font(font(12)) }
                .buttonStyle(.plain).foregroundStyle(.secondary)
        }
    }

    /// Tooltip properties not already spelled out in the header bits (armour, DPS, block, ward…).
    static func extraProperties(of item: ParsedItem) -> [String] {
        item.propertyLines(excluding: ["quality", "level", "item level", "stack size", "map tier", "waystone tier",
                                       "area level", "unidentified tier"])
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if let item = model.item {
            HStack(spacing: 8 * z) {
                Button("Wiki") { openWiki(item) }.font(font(11))
                Button("Poedb") { openPoedb(item) }.font(font(11))
                if !model.itemText.isEmpty {
                    Button(model.copied("text") ? model.copyNotice : "Copy text") { model.copy(model.itemText, source: "text") }
                        .font(font(11))
                        .foregroundStyle(model.copied("text") ? Color.green : Color.secondary)
                }
                Spacer()
            }
        }
        if let err = model.error {
            Text(err).font(font(12)).foregroundStyle(Color(red: 1, green: 0.5, blue: 0.45)).fixedSize(horizontal: false, vertical: true)
            if model.needsPermission {
                Button("Open Screen Recording settings") { model.onOpenPermissionSettings?() }.font(font(12))
            }
        }
        if model.phase == .reading || (model.phase == .pricing && model.search == nil && model.ninja == nil && model.error == nil) {
            HStack(spacing: 8 * z) {
                ProgressView().controlSize(.small)
                Text(model.status).font(font(12)).foregroundStyle(.secondary)
            }
        }
        if let n = model.ninja { ninjaSection(n) }
        if model.search != nil { rareSection }
        if let item = model.item, !item.unknownModifiers.isEmpty { unknownModifiersSection(item) }
        if model.ninja == nil, model.search == nil, model.showsLinks, model.result != nil || model.searching { linksPicker }
        if model.canTradeSearch && model.search == nil {
            HStack {
                Button(model.searching ? "Searching…" : "Search trade listings") { model.onTradeSearch?() }
                    .disabled(model.searching).font(font(12))
            }
        }
        if model.search == nil, let r = model.result { listings(r) }
        if !model.ocrLines.isEmpty {
            DisclosureGroup(isExpanded: $model.showOCR) {
                Text(model.ocrLines.joined(separator: "\n")).font(.system(size: 10 * z, design: .monospaced))
                    .foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            } label: { Text("OCR text").font(font(10)).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private func unknownModifiersSection(_ item: ParsedItem) -> some View {
        DisclosureGroup(isExpanded: $model.showUnknownModifiers) {
            ForEach(item.unknownModifiers.indices, id: \.self) { index in
                let mod = item.unknownModifiers[index]
                let generation = mod.generation.map { " · \($0.rawValue)" } ?? ""
                Text("\(mod.kind.rawValue)\(generation): \(mod.text)")
                    .font(.system(size: 10 * z, design: .monospaced))
                    .foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            Text("Not included in the trade query; preserved for review.")
                .font(font(10)).foregroundStyle(.secondary)
        } label: {
            Text("Unrecognised modifiers (\(item.unknownModifiers.count))").font(font(10)).foregroundStyle(.secondary)
        }
    }

    private func ninjaSection(_ n: NinjaInfo) -> some View {
        VStack(alignment: .leading, spacing: 4 * z) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.format(divine: n.price.divine)).font(font(22, .bold))
                    .foregroundStyle(n.price.isThin ? Color(red: 1, green: 0.75, blue: 0.4) : .primary)
                Text("each").font(font(11)).foregroundStyle(.secondary)
                Spacer()
                if n.price.divine < 1, n.smallPerDivine > 0 {
                    Text(String(format: "%.4f div", n.price.divine)).font(font(11)).foregroundStyle(.secondary)
                } else if n.smallPerDivine > 0 {
                    Text(String(format: "%.0f %@", n.price.divine * n.smallPerDivine, model.game.smallCurrencyShort))
                        .font(font(11)).foregroundStyle(.secondary)
                }
            }
            if let s = n.stack, s > 1 {
                Text("Stack of \(s): \(model.format(divine: n.price.divine * Double(s)))").font(font(13, .medium))
            }
            let listed = n.price.category.hasPrefix("Unique") || model.game == .poe1 && n.price.links != nil
            let vol = n.price.volume.map { listed ? "\(Int($0)) listed" : "\(model.format(divine: $0))/day volume" } ?? ""
            let linked = n.price.links.map { "\($0)L · " } ?? ""
            Text("poe.ninja · \(linked)\(n.price.category) · \(vol) · \(PanelModel.age(n.fetched)) old")
                .font(font(10)).foregroundStyle(.secondary)
            if n.price.isThin {
                let basis = n.price.approxTrades.map { $0 <= 1 ? "about one trade" : "about \($0) trades" } ?? "few listings"
                Text("Thin market: poe.ninja's price rests on \(basis). Check the exchange or trade site before trusting it.")
                    .font(font(10)).foregroundStyle(Color(red: 1, green: 0.75, blue: 0.4)).fixedSize(horizontal: false, vertical: true)
            }
            if model.showsLinks { linksPicker }
        }
    }

    /// PoE 1: OCR can't see sockets, so the user says how many are linked.
    private var linksPicker: some View {
        HStack(spacing: 6 * z) {
            Text("Links").font(font(11))
            Picker("", selection: Binding(get: { model.links ?? 0 }, set: {
                model.links = $0 == 0 ? nil : $0
                model.onLinksChanged?()
            })) {
                Text("Any").tag(0)
                Text("5L").tag(5)
                Text("6L").tag(6)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 150 * z)
            .font(font(11))
            Spacer()
        }
    }

    private static func metadata(for filter: StatFilter) -> String {
        var parts = [filter.kind?.rawValue, filter.generation?.rawValue, filter.info?.name].compactMap { $0 }
        if let tier = filter.info?.tier { parts.append("T\(tier)") }
        if let rank = filter.info?.rank { parts.append("R\(rank)") }
        if let tags = filter.info?.tagList, !tags.isEmpty { parts.append(tags.joined(separator: ", ")) }
        if let increment = filter.info?.rollIncr { parts.append("roll +\(StatFilter.fmt(increment))%") }
        return parts.joined(separator: " · ")
    }

    // MARK: Rare

    @ViewBuilder private var rareSection: some View {
        if let search = model.search {
            VStack(alignment: .leading, spacing: 3 * z) {
                ForEach(search.filters, id: \.editorKey) { f in
                    let metadata = Self.metadata(for: f)
                    VStack(alignment: .leading, spacing: 2 * z) {
                        HStack(spacing: 4 * z) {
                            Toggle(isOn: Binding(
                                get: { model.search?.filters.first(where: { $0.editorKey == f.editorKey })?.enabled ?? false },
                                set: { model.setFilterEnabled(f.editorKey, $0) }
                            )) {
                                Text(f.display(margin: search.margin)).font(font(12))
                                    .foregroundStyle(f.enabled ? .primary : .secondary)
                            }
                            .toggleStyle(.checkbox)
                            if f.isCustomized { Text("•").font(font(12)).foregroundStyle(.orange) }
                            if !metadata.isEmpty { Text(metadata).font(font(9)).foregroundStyle(.secondary) }
                            Spacer()
                            if !f.valueless {
                                Text(StatFilter.fmtValue(f.rolled)).font(font(10)).foregroundStyle(.secondary)
                            }
                        }
                        if !f.valueless {
                            HStack(spacing: 4 * z) {
                                Spacer()
                                Text("min").font(font(9)).foregroundStyle(.secondary)
                                PanelTextField(
                                    text: Binding(
                                        get: { model.statText(f.editorKey, kind: "min", fallback: StatFilter.fmt(f.minValue(margin: search.margin))) },
                                        set: { model.setStatText(f.editorKey, kind: "min", newValue: $0) }
                                    ),
                                    placeholder: "min",
                                    fontSize: 11 * z,
                                    onActivate: { model.onTextEditingStarted?() }
                                )
                                .frame(width: 46 * z, height: 24 * z)
                                Text("max").font(font(9)).foregroundStyle(.secondary)
                                PanelTextField(
                                    text: Binding(
                                        get: { model.statText(f.editorKey, kind: "max", fallback: StatFilter.fmt(f.maxOverride ?? f.rolled)) },
                                        set: { model.setStatText(f.editorKey, kind: "max", newValue: $0) }
                                    ),
                                    placeholder: "max",
                                    fontSize: 11 * z,
                                    onActivate: { model.onTextEditingStarted?() }
                                )
                                .frame(width: 46 * z, height: 24 * z)
                                if f.isCustomized {
                                    Button("↺") { model.resetStatCustom(f.editorKey) }.font(font(10))
                                }
                            }
                        }
                    }
                }
                if search.filters.isEmpty {
                    Text("No searchable stats recognised — searching by base only.").font(font(11)).foregroundStyle(.secondary)
                }
                Divider().overlay(Color.white.opacity(0.1))
                if let cat = search.category {
                    Toggle(isOn: Binding(get: { !(model.search?.useBaseType ?? false) }, set: { newValue in
                        model.updateSearch { s in s.useBaseType = !newValue }
                    })) {
                        Text("Any \(Self.categoryName(cat, game: model.game)) (off = \(search.baseType ?? "this base") only)").font(font(11))
                    }.toggleStyle(.checkbox)
                }
                if let floor = search.itemLevelFloor {
                    Toggle(isOn: Binding(get: { model.search?.useItemLevel ?? false }, set: { newValue in
                        model.updateSearch { s in s.useItemLevel = newValue }
                    })) {
                        Text("Item level ≥ \(floor)").font(font(11))
                    }.toggleStyle(.checkbox)
                }
                if let quality = search.quality {
                    Toggle(isOn: Binding(get: { model.search?.useQuality ?? false }, set: { newValue in
                        model.updateSearch { s in s.useQuality = newValue }
                    })) {
                        Text("Quality ≥ \(quality)").font(font(11))
                    }.toggleStyle(.checkbox)
                }
                if let mapTier = search.mapTier {
                    Toggle(isOn: Binding(get: { model.search?.useMapTier ?? false }, set: { newValue in
                        model.updateSearch { s in s.useMapTier = newValue }
                    })) {
                        Text("Map tier = \(mapTier)").font(font(11))
                    }.toggleStyle(.checkbox)
                }
                if let areaLevel = search.areaLevel {
                    Toggle(isOn: Binding(get: { model.search?.useAreaLevel ?? false }, set: { newValue in
                        model.updateSearch { s in s.useAreaLevel = newValue }
                    })) {
                        Text("Area level ≥ \(areaLevel)").font(font(11))
                    }.toggleStyle(.checkbox)
                }
                if let tier = search.unidentifiedTier {
                    Toggle(isOn: Binding(get: { model.search?.useUnidentifiedTier ?? false }, set: { newValue in
                        model.updateSearch { s in s.useUnidentifiedTier = newValue }
                    })) {
                        Text("Unidentified tier ≥ \(tier)").font(font(11))
                    }.toggleStyle(.checkbox)
                }
                Toggle(isOn: Binding(get: { model.search?.nonCorruptedOnly ?? false }, set: { newValue in
                    model.updateSearch { s in s.nonCorruptedOnly = newValue }
                })) {
                    Text("Non-corrupted only").font(font(11))
                }.toggleStyle(.checkbox)
                Toggle(isOn: Binding(get: { model.search?.excludeMirrored ?? false }, set: { newValue in
                    model.updateSearch { s in s.excludeMirrored = newValue }
                })) {
                    Text("Exclude mirrored").font(font(11))
                }.toggleStyle(.checkbox)
                Toggle(isOn: Binding(get: { model.search?.excludeSanctified ?? false }, set: { newValue in
                    model.updateSearch { s in s.excludeSanctified = newValue }
                })) {
                    Text("Exclude sanctified").font(font(11))
                }.toggleStyle(.checkbox)
                Toggle(isOn: Binding(get: { model.search.map { $0.excludeFractured == true } ?? false }, set: { newValue in
                    model.updateSearch { s in s.excludeFractured = newValue }
                })) {
                    Text("Exclude fractured").font(font(11))
                }.toggleStyle(.checkbox)
                if model.showsLinks { linksPicker }
                HStack(spacing: 6 * z) {
                    Text("Min values").font(font(11))
                    Button("−") { adjustMargin(-0.05) }.font(font(11))
                    Text("\(Int((search.margin * 100).rounded()))% below roll")
                        .font(font(11, .medium)).frame(minWidth: 110 * z)
                    Button("+") { adjustMargin(0.05) }.font(font(11))
                    Spacer()
                    Button(model.searching ? "Searching…" : (model.dirty || model.result == nil ? "Search" : "Search again")) {
                        if let s = model.search { model.onSearch?(s) }
                    }
                    .font(font(12, .semibold))
                    .disabled(model.searching)
                    .keyboardShortcut(.defaultAction)
                }
            }
            if !search.relaxNotes.isEmpty || !(model.result?.search?.relaxNotes.isEmpty ?? true) {
                let notes = model.result?.search?.relaxNotes ?? search.relaxNotes
                Text("Auto-relaxed (too few results): " + notes.joined(separator: "; "))
                    .font(font(10)).foregroundStyle(Color(red: 1, green: 0.75, blue: 0.4)).fixedSize(horizontal: false, vertical: true)
            }
            if let r = model.result { listings(r) }
        }
    }

    private func openWiki(_ item: ParsedItem) {
        // Uniques have their own wiki page; other items link to the base type page.
        // Names are canonicalized through the fuzzy dictionary so OCR typos don't break the link.
        let name: String?
        if item.rarity == .unique, let uniqueName = item.name {
            name = model.uniqueCanonicalizer?(uniqueName) ?? uniqueName
        } else {
            let base = item.baseType ?? item.name ?? ""
            name = model.baseCanonicalizer?(base) ?? base
        }
        guard let name, !name.isEmpty else { return }
        let slug = name.replacingOccurrences(of: " ", with: "_")
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name
        let url = model.game == .poe1
            ? "https://wiki.pathofexile.com/wiki/\(slug)"
            : "https://www.poe2wiki.net/wiki/\(slug)"
        if let u = URL(string: url) { model.onOpenURL?(u) }
    }

    private func openPoedb(_ item: ParsedItem) {
        let root = model.game == .poe1 ? "https://poedb.tw/us/" : "https://poe2db.tw/us/"
        let name: String?
        if item.rarity == .unique, let uniqueName = item.name {
            name = model.uniqueCanonicalizer?(uniqueName) ?? uniqueName
        } else {
            let base = item.baseType ?? item.name ?? ""
            name = model.baseCanonicalizer?(base) ?? base
        }
        if item.rarity == .unique, let name, !name.isEmpty {
            openPoedbURL(root + poedbSlug(name))
            return
        }
        if let page = poedbCategory(item.category, game: model.game) {
            openPoedbURL(root + page)
            return
        }
        if let name, !name.isEmpty {
            openPoedbURL(root + poedbSlug(name))
            return
        }
        openPoedbURL(root)
    }

    private func openPoedbURL(_ url: String) {
        if let u = URL(string: url) { model.onOpenURL?(u) }
    }

    private func poedbSlug(_ name: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "#?/")
        allowed.insert(charactersIn: "'")
        return name.replacingOccurrences(of: " ", with: "_")
            .addingPercentEncoding(withAllowedCharacters: allowed) ?? name
    }

    private func poedbCategory(_ category: String?, game: Game) -> String? {
        guard let category else { return nil }
        if game == .poe1 {
            let pages = [
                "accessory.amulet": "Amulets", "accessory.belt": "Belts", "accessory.ring": "Rings",
                "accessory.trinket": "Trinkets", "armour.boots": "Boots", "armour.chest": "Body_Armours",
                "armour.gloves": "Gloves", "armour.helmet": "Helmets", "armour.quiver": "Quivers",
                "armour.shield": "Shields", "flask": "Flasks", "gem.activegem": "Skill_Gems",
                "gem.supportgem": "Support_Gems", "jewel.abyss": "Abyss_Jewels", "jewel.base": "Jewels",
                "jewel.cluster": "Cluster_Jewel", "map": "Maps", "sanctum.relic": "Relics",
                "tincture": "Tinctures", "weapon.basedagger": "Daggers", "weapon.basemace": "One_Hand_Maces",
                "weapon.basestaff": "Staves", "weapon.basesword": "One_Hand_Swords", "weapon.bow": "Bows",
                "weapon.claw": "Claws", "weapon.oneaxe": "One_Hand_Axes", "weapon.rapier": "Thrusting_One_Hand_Swords",
                "weapon.rod": "Fishing_Rods", "weapon.runedagger": "Rune_Daggers", "weapon.sceptre": "Sceptres",
                "weapon.twoaxe": "Two_Hand_Axes", "weapon.twomace": "Two_Hand_Maces",
                "weapon.twosword": "Two_Hand_Swords", "weapon.wand": "Wands", "weapon.warstaff": "Warstaves",
            ]
            return pages[category]
        }
        let pages = [
            "accessory.amulet": "Amulets", "accessory.belt": "Belts", "accessory.ring": "Rings",
            "armour.boots": "Boots", "armour.buckler": "Bucklers", "armour.chest": "Body_Armours",
            "armour.focus": "Foci", "armour.gloves": "Gloves", "armour.helmet": "Helmets",
            "armour.quiver": "Quivers", "armour.shield": "Shields", "flask.charm": "Charms",
            "flask.life": "Life_Flasks", "flask.mana": "Mana_Flasks", "gem.activegem": "Skill_Gems",
            "gem.metagem": "Meta_Skill_Gem", "gem.supportgem": "Support_Gems", "jewel": "Jewels",
            "map.tablet": "Tablet", "map.waystone": "Waystones", "sanctum.relic": "Relics",
            "weapon.bow": "Bows", "weapon.crossbow": "Crossbows", "weapon.dagger": "Daggers",
            "weapon.flail": "Flails", "weapon.oneaxe": "One_Hand_Axes", "weapon.onemace": "One_Hand_Maces",
            "weapon.onesword": "One_Hand_Swords", "weapon.sceptre": "Sceptres", "weapon.spear": "Spears",
            "weapon.staff": "Staves", "weapon.talisman": "Talismans", "weapon.twoaxe": "Two_Hand_Axes",
            "weapon.twomace": "Two_Hand_Maces", "weapon.twosword": "Two_Hand_Swords", "weapon.wand": "Wands",
            "weapon.warstaff": "Quarterstaves",
        ]
        return pages[category]
    }

    private func adjustMargin(_ delta: Double) {
        model.updateSearch { s in
            s.margin = min(0.6, max(0, ((s.margin + delta) * 100).rounded() / 100))
        }
    }

    static func categoryName(_ c: String, game: Game = .poe2) -> String {
        let last = c.split(separator: ".").last.map(String.init) ?? c
        let names = ["chest": "body armour", "onemace": "one-hand mace", "twomace": "two-hand mace", "onesword": "one-hand sword",
                     "twosword": "two-hand sword", "oneaxe": "one-hand axe", "twoaxe": "two-hand axe",
                     "warstaff": game == .poe1 ? "warstaff" : "quarterstaff",
                     "basesword": "one-hand sword", "basemace": "one-hand mace", "basedagger": "dagger", "basestaff": "staff",
                     "runedagger": "rune dagger", "rapier": "thrusting sword", "base": "jewel", "abyss": "abyss jewel",
                     "cluster": "cluster jewel", "trinket": "trinket", "rod": "fishing rod"]
        return names[last] ?? last
    }

    // MARK: Listings

    private func listings(_ r: TradeResult) -> some View {
        VStack(alignment: .leading, spacing: 3 * z) {
            HStack {
                Text("\(r.total) listed").font(font(12, .semibold))
                if model.dirty { Text("(filters changed)").font(font(10)).foregroundStyle(.orange) }
                Spacer()
                Button(model.copied("link") ? model.copyNotice : "Copy link") { model.copy(r.webURL.absoluteString, source: "link") }
                    .font(font(11)).buttonStyle(.link)
                Button("Open on trade site") { model.onOpenURL?(r.webURL) }.font(font(11)).buttonStyle(.link)
            }
            if r.listings.isEmpty {
                Text("No priced listings. Untick a stat or widen the margin.").font(font(11)).foregroundStyle(.secondary)
            } else {
                let divs = r.listings.compactMap(\.divine).sorted()
                if let low = divs.first {
                    let mid = divs[divs.count / 2]
                    Text("Cheapest \(model.format(divine: low)) · median of \(divs.count): \(model.format(divine: mid))")
                        .font(font(13, .bold))
                }
                ForEach(r.listings) { l in
                    HStack {
                        Text("\(StatFilter.fmtValue(l.amount)) \(PanelModel.shortCurrency(l.currency))").font(font(12, .medium))
                            .frame(width: 110 * z, alignment: .leading)
                        // Converted price, unless it would just repeat the listing (divine, or chaos/exalted below 1 div).
                        if let d = l.divine, l.currency != "divine", !(l.currency == model.game.smallCurrency && d < 1) {
                            Text("≈ \(model.format(divine: d))").font(font(10)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let ilvl = l.itemLevel, ilvl > 0 { Text("i\(ilvl)").font(font(10)).foregroundStyle(.secondary) }
                        Text(PanelModel.age(l.indexed)).font(font(10)).foregroundStyle(.secondary).frame(width: 34 * z, alignment: .trailing)
                    }
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            let game = (model.game == .poe1 ? "PoE 1" : "PoE 2") + (model.autoGame ? " (auto)" : "")
            Text(model.league.isEmpty ? game : "\(game) · \(model.league)").font(font(10)).foregroundStyle(.secondary)
                .help(model.gameReason)
            Spacer()
            Text("Esc to close").font(font(10)).foregroundStyle(.secondary)
        }
    }
}

extension StatFilter {
    static func fmtValue(_ v: Double) -> String { fmt(v) }
}

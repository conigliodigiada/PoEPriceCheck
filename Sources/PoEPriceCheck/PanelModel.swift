import Foundation
import PoECore
import SwiftUI

struct NinjaInfo {
    var price: NinjaPrice
    /// Chaos (PoE 1) or exalted (PoE 2) per divine.
    var smallPerDivine: Double
    var stack: Int?
    var fetched: Date
}

@MainActor
final class PanelModel: ObservableObject {
    enum Phase { case reading, pricing, done, error }

    @Published var phase: Phase = .reading
    @Published var status = "Reading tooltip…"
    @Published var item: ParsedItem?
    @Published var ninja: NinjaInfo?
    @Published var search: RareSearch? {
        didSet {
            if oldValue != nil, search != lastRunSearch { dirty = true }
            if let idx = selectedStat, let s = search, !s.filters.indices.contains(idx) {
                selectedStat = nil
                editMinText = ""
                editMaxText = ""
            }
        }
    }
    /// Index of the stat selected for manual editing in the rare panel.
    @Published var selectedStat: Int? = nil
    /// Text of the exact-minimum editor for the selected stat.
    @Published var editMinText = ""
    /// Text of the exact-maximum editor for the selected stat (empty = no upper bound).
    @Published var editMaxText = ""
    @Published var result: TradeResult?
    @Published var searching = false
    @Published var dirty = false
    @Published var error: String?
    @Published var ocrLines: [String] = []
    @Published var showOCR = false
    @Published var league = ""
    @Published var zoom: CGFloat = 1
    @Published var smallPerDivine: Double = 0
    @Published var canTradeSearch = false
    @Published var needsPermission = false
    @Published var game: Game = .poe2
    @Published var autoGame = false
    /// Why Auto picked the game for this check (shown on hover in the footer).
    @Published var gameReason = ""
    /// PoE 1 linked sockets picked by the user (OCR can't see sockets): nil, 5 or 6.
    @Published var links: Int?
    /// Exact socket count picked manually by the user (OCR can't read socket icons).
    @Published var sockets: Int? = nil

    /// Sockets matter for body armours and two-handed weapons, the only items with 5-6 links.
    var showsLinks: Bool {
        guard game == .poe1, let item, item.rarity != .currency, item.rarity != .gem, let cat = item.category else { return false }
        return cat == "armour.chest" || cat.hasPrefix("weapon.two") || cat == "weapon.bow" || cat.hasSuffix("staff")
    }

    /// PoE 2 equipment can have sockets; the count is picked manually because OCR can't read the icons.
    var showsSockets: Bool {
        guard game == .poe2, let item, item.rarity != .currency, item.rarity != .gem,
              let cat = item.category else { return false }
        return cat.hasPrefix("armour") || cat.hasPrefix("weapon")
    }

    func adjustSockets(_ delta: Int) {
        let next = (sockets ?? 0) + delta
        sockets = next <= 0 ? nil : min(6, next)
        if var s = search {
            s.sockets = sockets
            search = s
        }
    }

    /// Applies the typed exact maximum to the selected stat only. Empty input clears the upper bound.
    func commitEditMaxText(_ newValue: String) {
        editMaxText = newValue
        guard let idx = selectedStat, var s = search, s.filters.indices.contains(idx) else { return }
        let t = newValue.trimmingCharacters(in: .whitespaces)
        if t.isEmpty {
            s.filters[idx].maxOverride = nil
        } else if let v = Double(t.replacingOccurrences(of: ",", with: ".")) {
            s.filters[idx].maxOverride = v
        } else {
            return
        }
        search = s
    }

    var lastRunSearch: RareSearch?
    var onSearch: ((RareSearch) -> Void)?
    var onTradeSearch: (() -> Void)?
    var onLinksChanged: (() -> Void)?
    var onOpenURL: ((URL) -> Void)?
    var onClose: (() -> Void)?
    var onOpenPermissionSettings: (() -> Void)?

    func reset() {
        phase = .reading
        status = "Reading tooltip…"
        item = nil; ninja = nil; search = nil; result = nil; lastRunSearch = nil
        searching = false; dirty = false; error = nil; ocrLines = []; showOCR = false
        canTradeSearch = false; needsPermission = false; links = nil; sockets = nil
        selectedStat = nil; editMinText = ""; editMaxText = ""
    }

    // MARK: Per-stat manual editing

    func selectStat(_ idx: Int?) {
        selectedStat = idx
        refreshEditMinText()
        if idx == nil { editMinText = ""; editMaxText = "" }
    }

    func refreshEditMinText() {
        guard let idx = selectedStat, let s = search, s.filters.indices.contains(idx) else { return }
        let f = s.filters[idx]
        editMinText = f.valueless ? "" : StatFilter.fmt(f.minValue(margin: s.margin))
        editMaxText = f.maxOverride.map { StatFilter.fmt($0) } ?? ""
    }

    /// Applies the typed exact minimum to the selected stat only. Invalid or empty input resets to automatic.
    func commitEditMinText(_ newValue: String) {
        editMinText = newValue
        guard let idx = selectedStat, var s = search, s.filters.indices.contains(idx) else { return }
        let t = newValue.trimmingCharacters(in: .whitespaces)
        if t.isEmpty {
            s.filters[idx].resetCustom()
        } else if let v = Double(t.replacingOccurrences(of: ",", with: ".")) {
            s.filters[idx].setExactMin(v)
        } else {
            return
        }
        search = s
    }

    /// Changes the margin of the selected stat only; the global margin is left untouched.
    func adjustSelectedMargin(_ delta: Double) {
        guard let idx = selectedStat, var s = search, s.filters.indices.contains(idx) else { return }
        s.filters[idx].adjustMargin(delta, global: s.margin)
        search = s
        refreshEditMinText()
    }

    func resetSelectedCustom() {
        guard let idx = selectedStat, var s = search, s.filters.indices.contains(idx) else { return }
        s.filters[idx].resetCustom()
        search = s
        refreshEditMinText()
    }

    func fail(_ message: String) {
        phase = .error
        error = message
        searching = false
    }

    // MARK: Formatting

    func format(divine: Double) -> String {
        if divine >= 1 { return String(format: divine >= 10 ? "%.0f div" : "%.1f div", divine) }
        if smallPerDivine > 0 {
            let small = divine * smallPerDivine
            let unit = game.smallCurrencyShort
            return small >= 10 ? String(format: "%.0f %@", small, unit) : String(format: "%.1f %@", small, unit)
        }
        return String(format: "%.3f div", divine)
    }

    static func shortCurrency(_ c: String) -> String {
        ["exalted": "ex", "divine": "div", "chaos": "c", "regal": "regal", "alch": "alch", "annul": "annul",
         "vaal": "vaal", "aug": "aug", "transmute": "trans", "mirror": "mirror"][c] ?? c
    }

    static func age(_ d: Date?) -> String {
        guard let d else { return "" }
        let s = -d.timeIntervalSinceNow
        if s < 3600 { return "\(Int(s / 60))m" }
        if s < 86400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86400))d"
    }
}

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
    @Published var search: RareSearch? { didSet { if oldValue != nil, search != lastRunSearch { dirty = true } } }
    @Published var result: TradeResult?
    @Published var searching = false
    @Published var dirty = false
    @Published var error: String?
    @Published var ocrLines: [String] = []
    /// Plain tooltip text of the last read (no colour tags), for the Copy text button.
    @Published var itemText = ""
    /// Short confirmation shown on the Copy buttons ("Copied ✓"), then cleared.
    @Published var copyNotice = ""
    /// Which button the confirmation belongs to ("text" or "link"), so the other one doesn't change label.
    var copySource = ""
    @Published var showOCR = false
    @Published var showUnknownModifiers = false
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
    /// Raw text of the per-row min/max editors, keyed by stat identity and min/max kind,
    /// so typing isn't reformatted while editing and list reordering doesn't move values.
    @Published var editTexts: [String: String] = [:]
    /// Sockets matter for body armours and two-handed weapons, the only items with 5-6 links.
    var showsLinks: Bool {
        guard game == .poe1, let item, item.rarity != .currency, item.rarity != .gem, let cat = item.category else { return false }
        return cat == "armour.chest" || cat.hasPrefix("weapon.two") || cat == "weapon.bow" || cat.hasSuffix("staff")
    }

    /// Canonicalizes OCR'd unique/base names against the game dictionary for correct wiki links.
    var uniqueCanonicalizer: ((String) -> String?)?
    var baseCanonicalizer: ((String) -> String?)?

    var lastRunSearch: RareSearch?
    var onSearch: ((RareSearch) -> Void)?
    var onTradeSearch: (() -> Void)?
    var onLinksChanged: (() -> Void)?
    var onOpenURL: ((URL) -> Void)?
    /// Clips the given string to the Mac pasteboard (AppKit lives in the controller, not the view).
    var onCopy: ((String) -> Void)?
    var onClose: (() -> Void)?
    var onOpenPermissionSettings: (() -> Void)?
    var onTextEditingStarted: (() -> Void)?

    func reset() {
        phase = .reading
        status = "Reading tooltip…"
        item = nil; ninja = nil; search = nil; result = nil; lastRunSearch = nil
        searching = false; dirty = false; error = nil; ocrLines = []; itemText = ""; copyNotice = ""; copySource = ""
        showOCR = false; showUnknownModifiers = false
        canTradeSearch = false; needsPermission = false; links = nil
        editTexts = [:]
    }

    // MARK: Per-stat manual editing (text fields)

    func updateSearch(_ transform: (inout RareSearch) -> Void) {
        guard var s = search else { return }
        transform(&s)
        search = s
    }

    func setFilterEnabled(_ key: String, _ enabled: Bool) {
        updateSearch { s in
            guard let idx = s.filters.firstIndex(where: { $0.editorKey == key }) else { return }
            s.filters[idx].enabled = enabled
        }
    }

    func statText(_ key: String, kind: String, fallback: String) -> String {
        editTexts["\(kind)-\(key)"] ?? fallback
    }

    func setStatText(_ key: String, kind: String, newValue: String) {
        editTexts["\(kind)-\(key)"] = newValue
        guard var s = search, let idx = s.filters.firstIndex(where: { $0.editorKey == key }) else { return }
        let t = newValue.trimmingCharacters(in: .whitespaces)
        let isMax = kind == "max"
        if t.isEmpty {
            if isMax {
                s.filters[idx].maxOverride = nil
            } else {
                s.filters[idx].minOverride = nil
                s.filters[idx].marginOverride = nil
            }
        } else if let v = Double(t.replacingOccurrences(of: ",", with: ".")) {
            if isMax {
                s.filters[idx].maxOverride = v
            } else {
                s.filters[idx].setExactMin(v)
            }
        } else {
            return
        }
        search = s
    }

    func resetStatCustom(_ key: String) {
        guard var s = search, let idx = s.filters.firstIndex(where: { $0.editorKey == key }) else { return }
        s.filters[idx].resetCustom()
        search = s
        editTexts.removeValue(forKey: "min-\(key)")
        editTexts.removeValue(forKey: "max-\(key)")
    }

    /// Copies `text` and briefly confirms on the button that was pressed (`source` matches `copied(_:)`).
    func copy(_ text: String, source: String) {
        guard !text.isEmpty else { return }
        onCopy?(text)
        copySource = source
        copyNotice = "Copied ✓"
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if copySource == source { copyNotice = "" }
        }
    }

    func copied(_ source: String) -> Bool { !copyNotice.isEmpty && copySource == source }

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

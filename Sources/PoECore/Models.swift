import CoreGraphics
import Foundation

public enum Rarity: String, Codable, Sendable {
    case normal, magic, rare, unique, currency, gem, unknown
}

public enum ModGeneration: String, Codable, Sendable, Equatable, CaseIterable {
    case prefix, suffix, corrupted, eldritch, mutated
}

public enum ModKind: String, Codable, Sendable, Equatable, CaseIterable {
    case explicit, implicit, rune
    case addedRune = "added-rune"
    case enchant, fractured, desecrated, crafted
    case sanctum, skill, veiled, delve, imbued, scourge, necropolis

    public var tradeType: String {
        switch self {
        case .addedRune: return "added-rune"
        default: return rawValue
        }
    }

    public init?(tradeType: String) {
        switch tradeType {
        case "explicit": self = .explicit
        case "implicit": self = .implicit
        case "augment", "rune": self = .rune
        case "added-rune": self = .addedRune
        case "enchant": self = .enchant
        case "fractured": self = .fractured
        case "desecrated": self = .desecrated
        case "crafted": self = .crafted
        case "sanctum": self = .sanctum
        case "skill": self = .skill
        case "veiled": self = .veiled
        case "delve": self = .delve
        case "imbued": self = .imbued
        case "scourge": self = .scourge
        case "necropolis": self = .necropolis
        default: return nil
        }
    }
}

public struct ModInfo: Codable, Sendable, Equatable {
    public var kind: ModKind?
    public var generation: ModGeneration?
    public var name: String?
    public var tier: Int?
    public var rank: Int?
    public var tags: [String]?
    public var rollIncr: Double?
    public var tagList: [String] { tags ?? [] }

    public init(kind: ModKind? = nil, generation: ModGeneration? = nil, name: String? = nil,
                tier: Int? = nil, rank: Int? = nil, tags: [String]? = nil, rollIncr: Double? = nil) {
        self.kind = kind
        self.generation = generation
        self.name = name
        self.tier = tier
        self.rank = rank
        self.tags = tags
        self.rollIncr = rollIncr
    }

    public func applyingRollIncrement(to values: [Double]) -> [Double] {
        guard let rollIncr, !values.isEmpty else { return values }
        let decimalPlaces = values.contains(where: { $0 != $0.rounded() }) ? 2 : 0
        let factor = decimalPlaces == 0 ? 1.0 : 100.0
        return values.map { value in
            let incremented = value + value * rollIncr / 100
            return (incremented * factor).rounded(.towardZero) / factor
        }
    }
}

/// Text colours used in PoE 2 tooltips. OCR'd lines are classified to the nearest one.
public enum TextColor: String, Codable, Sendable, CaseIterable {
    case white, grey, magic, rare, unique, currency, gem, corrupted, enchant, fractured, desecrated, other

    /// Reference RGB values (0-255) as rendered by the game.
    var reference: [(Double, Double, Double)] {
        switch self {
        case .white: return [(255, 255, 255), (200, 200, 200)]
        case .grey: return [(127, 127, 127), (150, 150, 150)]
        case .magic: return [(136, 136, 255)]
        case .rare: return [(255, 255, 119)]
        case .unique: return [(175, 96, 37), (200, 110, 50)]
        case .currency: return [(170, 158, 130)]
        case .gem: return [(27, 162, 155)]
        case .corrupted: return [(210, 0, 0)]
        case .enchant: return [(184, 218, 242)]
        case .fractured: return [(162, 145, 98)]
        case .desecrated: return [(200, 120, 220)]
        case .other: return []
        }
    }

    /// Brightness-independent classification (tooltips can be dimmed mid fade-in or semi-transparent):
    /// saturated colours are compared after normalising to full brightness; greys by brightness.
    /// Reference values were measured from GeForce NOW captures at 4K.
    public static func classify(r: Double, g: Double, b: Double) -> TextColor {
        let mx = max(r, g, b), mn = min(r, g, b)
        guard mx >= 40 else { return .other }
        let sat = (mx - mn) / mx
        if sat >= 0.25 {
            let k = 255 / mx
            let (nr, ng, nb) = (r * k, g * k, b * k)
            let refs: [(TextColor, (Double, Double, Double))] = [
                (.rare, (255, 230, 114)), (.unique, (255, 124, 49)), (.unique, (255, 159, 83)),
                (.magic, (155, 152, 255)), (.corrupted, (255, 20, 22)), (.gem, (43, 255, 244)),
                (.desecrated, (232, 139, 255)), (.currency, (255, 240, 200)),
            ]
            var best = TextColor.other, bestDist = Double.infinity
            for (c, ref) in refs {
                let d = pow(nr - ref.0, 2) + pow(ng - ref.1, 2) + pow(nb - ref.2, 2)
                if d < bestDist { bestDist = d; best = c }
            }
            return bestDist < 95 * 95 ? best : .other
        }
        if sat >= 0.12 {
            // Low-chroma: cool = enchant/rune light blue, warm = currency tan.
            return b >= r ? .enchant : .currency
        }
        return mx >= 165 ? .white : .grey
    }
}

public struct OCRLine: Codable, Sendable, Equatable {
    public var text: String
    /// Pixel rect in the captured image, top-left origin.
    public var rect: CGRect
    public var color: TextColor
    public var confidence: Float
    /// Brightness (0-255) of the background behind the text; tooltips sit on a near-black panel.
    public var background: Double?
    public var modInfo: ModInfo?

    public init(text: String, rect: CGRect = .zero, color: TextColor = .other, confidence: Float = 1, background: Double? = nil, modInfo: ModInfo? = nil) {
        self.text = text
        self.rect = rect
        self.color = color
        self.confidence = confidence
        self.background = background
        self.modInfo = modInfo
    }
}

public struct ItemRequirements: Codable, Sendable, Equatable {
    public var level: Int?
    public var str: Int?
    public var dex: Int?
    public var int: Int?

    public init(level: Int? = nil, str: Int? = nil, dex: Int? = nil, int: Int? = nil) {
        self.level = level
        self.str = str
        self.dex = dex
        self.int = int
    }

    public var description: String {
        var parts: [String] = []
        if let level {
            parts.append(level == 0 ? "No level requirement" : "Level \(level)")
        }
        if let str { parts.append("\(str) Str") }
        if let dex { parts.append("\(dex) Dex") }
        if let int { parts.append("\(int) Int") }
        return parts.joined(separator: ", ")
    }
}

public struct ModLine: Codable, Sendable, Equatable {
    public var text: String
    public var kind: ModKind
    public var values: [Double]
    public var generation: ModGeneration?
    public var statID: String?
    public var info: ModInfo?
    public var unscalable: Bool?
    public var isUnscalable: Bool { unscalable == true }

    public init(text: String, kind: ModKind, values: [Double], generation: ModGeneration? = nil,
                statID: String? = nil, info: ModInfo? = nil, unscalable: Bool? = nil) {
        self.text = text
        self.kind = kind
        self.values = values
        self.generation = generation
        self.statID = statID
        self.info = info
        self.unscalable = unscalable
    }
}

public struct ParsedItem: Codable, Sendable {
    public var rarity: Rarity = .unknown
    public var name: String?
    public var baseType: String?
    public var category: String?
    public var itemLevel: Int?
    public var quality: Int?
    public var stackSize: Int?
    public var maxStackSize: Int?
    public var gemLevel: Int?
    public var corrupted = false
    public var unidentified = false
    public var mirrored = false
    public var synthesised = false
    public var fractured = false
    public var veiled = false
    public var sanctified = false
    public var unmodifiable = false
    public var influences: [String] = []
    public var requires: ItemRequirements?
    public var properties: [String: String] = [:]
    public var mods: [ModLine] = []
    public var unknownModifiers: [ModLine] = []
    public var rawLines: [String] = []

    public init() {}

    public var requirements: ItemRequirements? {
        get { requires }
        set { requires = newValue }
    }

    public var unknownMods: [ModLine] {
        get { unknownModifiers }
        set { unknownModifiers = newValue }
    }

    /// Name to show in the panel header.
    public var displayName: String {
        [name, baseType].compactMap { $0 }.reduced().joined(separator: " — ")
    }
}

extension ParsedItem {
    /// "Label: value" lines for the tooltip properties whose normalized label is not in `excluded`,
    /// sorted by label so a panel header doesn't jump between reads.
    public func propertyLines(excluding excluded: Set<String> = []) -> [String] {
        properties.filter { !excluded.contains(TextUtil.normalize($0.key)) }
            .map { "\($0.key): \($0.value)" }.sorted()
    }
}

extension Array where Element == String {
    /// Drops consecutive duplicates (normal items have name == base).
    func reduced() -> [String] {
        var out: [String] = []
        for s in self where out.last != s { out.append(s) }
        return out
    }
}

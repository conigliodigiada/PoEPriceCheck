import Foundation

/// Curated per-stat metadata, loaded from Data/<game>/stat_meta.json when present.
/// Fields are explicit and versioned: they are never inferred from stat wording alone.
/// Keys are full trade stat ids (e.g. "explicit.stat_3299347043") or numeric hashes
/// (e.g. "stat_3299347043") shared by the same stat across modifier groups.
public struct StatMeta: Codable, Sendable, Equatable {
    public enum Better: String, Codable, Sendable, Equatable {
        case higher, lower, notComparable
    }

    /// Whether a higher or lower roll is better for the item owner.
    public var better: Better?
    /// True when the tooltip value is a penalty and trade expects a negated/inverted form.
    public var negate: Bool?
    /// Trade stat id to query instead of the matched one (trade inversion).
    public var tradeId: String?
    /// Maximum decimal places for roll values; nil leaves values unchanged.
    public var decimalPlaces: Int?
    /// Roll bounds [min, max] for the stat, when known.
    public var rollBounds: [Double]?
}

public struct StatMetaFile: Codable, Sendable {
    public var version: Int
    public var stats: [String: StatMeta]
}

import Foundation

/// A named trade search kept on the Mac so it can be loaded again without reading an item tooltip.
public struct NamedSearch: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var search: RareSearch
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, search: RareSearch, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.search = search
        self.createdAt = createdAt
    }
}

/// JSON file storage for named searches. A missing file is an empty collection.
public enum NamedSearchStore {
    public static func load(from url: URL) throws -> [NamedSearch] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([NamedSearch].self, from: Data(contentsOf: url))
    }

    public static func save(_ searches: [NamedSearch], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(searches).write(to: url, options: .atomic)
    }
}

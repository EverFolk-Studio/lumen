import Foundation

/// Cached snapshot of Xtream Codes channels and categories for instant startup.
@MainActor
public struct CachedXtreamSnapshot: Codable, Sendable {
    public var channels: [XtreamChannel]
    public var categoriesByServer: [UUID: [XtreamCategory]]

    public init(
        channels: [XtreamChannel] = [],
        categoriesByServer: [UUID: [XtreamCategory]] = [:]
    ) {
        self.channels = channels
        self.categoriesByServer = categoriesByServer
    }
}

/// Stale-while-revalidate disk cache for Xtream Codes channels and categories.
@MainActor
public enum DiskXtreamCache {
    private static var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("lumen_xtream_cache.json")
    }

    public static func load() -> CachedXtreamSnapshot? {
        do {
            let data = try Data(contentsOf: cacheURL)
            return try JSONDecoder().decode(CachedXtreamSnapshot.self, from: data)
        } catch {
            return nil
        }
    }

    public static func save(_ snapshot: CachedXtreamSnapshot) {
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            // Non-critical cache write
        }
    }

    public static func invalidate() {
        try? FileManager.default.removeItem(at: cacheURL)
    }
}

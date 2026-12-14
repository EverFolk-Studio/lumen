import Foundation

/// A snapshot of the catalog that can be persisted to disk and restored on app launch.
@MainActor
public struct CachedCatalogSnapshot: Codable, Sendable {
    public var continueWatching: [UnifiedMediaItem]
    public var recentVideos: [UnifiedMediaItem]
    public var recentAudiobooks: [AudiobookItem]
    public var libraries: [MediaLibrary]
    public var libraryItems: [UnifiedMediaItem]
    public var allAudiobooks: [AudiobookItem]

    public init(
        continueWatching: [UnifiedMediaItem] = [],
        recentVideos: [UnifiedMediaItem] = [],
        recentAudiobooks: [AudiobookItem] = [],
        libraries: [MediaLibrary] = [],
        libraryItems: [UnifiedMediaItem] = [],
        allAudiobooks: [AudiobookItem] = []
    ) {
        self.continueWatching = continueWatching
        self.recentVideos = recentVideos
        self.recentAudiobooks = recentAudiobooks
        self.libraries = libraries
        self.libraryItems = libraryItems
        self.allAudiobooks = allAudiobooks
    }
}

/// Actor that provides stale-while-revalidate disk caching for the catalog.
@MainActor
public enum DiskCatalogCache {
    /// Path to the cache file in the app's caches directory.
    private static var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("lumen_catalog_cache.json")
    }

    /// Load the cached catalog snapshot from disk, if it exists.
    /// - Returns: The cached snapshot, or nil if no cache file exists or decoding fails.
    public static func load() -> CachedCatalogSnapshot? {
        do {
            let data = try Data(contentsOf: cacheURL)
            return try JSONDecoder().decode(CachedCatalogSnapshot.self, from: data)
        } catch {
            // No cache file or decode error - return nil (will trigger fresh fetch)
            return nil
        }
    }

    /// Save the catalog snapshot to disk.
    /// - Parameter snapshot: The snapshot to persist.
    public static func save(_ snapshot: CachedCatalogSnapshot) {
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            // Silently fail - cache is a convenience, not critical
        }
    }

    /// Invalidate the cache (remove the cache file).
    public static func invalidate() {
        try? FileManager.default.removeItem(at: cacheURL)
    }

    /// Try to load a cached catalog snapshot immediately.
    /// If a cache exists, it is returned immediately while the network fetch runs in the background.
    /// - Returns: The cached snapshot if available, otherwise nil.
    @MainActor
    public static func tryLoadCache() -> CachedCatalogSnapshot? {
        load()
    }
}
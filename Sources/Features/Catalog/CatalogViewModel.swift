import LumenCore
import Foundation
import Observation

/// Presentation state for unified Home, Library, and Search views.
/// All concurrent fetching, credential lookup, and cross-server unification
/// live in `MediaCatalogRepository`.
@MainActor
@Observable
final class CatalogViewModel {
    @ObservationIgnored private let repository: MediaCatalogRepository
    @ObservationIgnored private var loadGeneration = UUID()
    @ObservationIgnored private var libraryGeneration = UUID()
    @ObservationIgnored private var searchGeneration = UUID()
    @ObservationIgnored private var loadedLibraryServerIDs: Set<UUID> = []

    var continueWatching: [UnifiedMediaItem] = []
    var recentlyAdded: [UnifiedMediaItem] = []
    var audiobooksInProgress: [AudiobookItem] = []
    var libraries: [MediaLibrary] = []
    var libraryItems: [UnifiedMediaItem] = []
    var allAudiobooks: [AudiobookItem] = []

    var searchItems: [UnifiedMediaItem] = []
    var searchAudiobooks: [AudiobookItem] = []

    var issues: [CatalogIssue] = []
    var searchIssues: [CatalogIssue] = []

    var isLoading = false
    var isLoadingLibrary = false
    var isSearching = false
    var hasLoaded = false
    var lastUpdated: Date?

    var isOffline: Bool {
        issues.contains(where: \.isOffline)
    }

    var featuredItem: UnifiedMediaItem? {
        continueWatching.first(where: { $0.backdropURL != nil })
            ?? continueWatching.first
            ?? recentlyAdded.first(where: { $0.backdropURL != nil })
            ?? recentlyAdded.first
    }

    var hasHomeContent: Bool {
        !continueWatching.isEmpty || !recentlyAdded.isEmpty || !audiobooksInProgress.isEmpty
    }

    var recentMovies: [UnifiedMediaItem] {
        recentItems(for: [.movie])
    }

    var recentSeries: [UnifiedMediaItem] {
        recentItems(for: [.series, .episode])
    }

    private func recentItems(for kinds: Set<MediaKind>) -> [UnifiedMediaItem] {
        var seen = Set<String>()
        var result: [UnifiedMediaItem] = []

        for item in recentlyAdded where kinds.contains(item.kind) {
            if seen.insert(item.id).inserted {
                result.append(item)
            }
        }

        if result.count < 20 {
            let extra = libraryItems
                .filter { kinds.contains($0.kind) && !seen.contains($0.id) }
                .sorted { ($0.addedAt ?? .distantPast) > ($1.addedAt ?? .distantPast) }
            for item in extra {
                if seen.insert(item.id).inserted {
                    result.append(item)
                }
                if result.count >= 24 { break }
            }
        }

        return Array(result.prefix(24))
    }

    init(
        keychain: KeychainService = .shared,
        unifier: CatalogUnifier = CatalogUnifier()
    ) {
        self.repository = MediaCatalogRepository(
            sessionStore: ServerSessionStore(keychain: keychain),
            unifier: unifier
        )
        restoreFromDiskCache()
    }

    init(repository: MediaCatalogRepository) {
        self.repository = repository
    }

    // MARK: - Home

    func load(servers: [ServerConnectionSnapshot], force: Bool = false) async {
        guard !servers.isEmpty else {
            reset()
            return
        }
        if isLoading && !force { return }

        isLoading = true
        let generation = UUID()
        loadGeneration = generation
        let result = await repository.loadHome(servers: servers)

        guard loadGeneration == generation else { return }

        issues = result.issues
        continueWatching = result.continueWatching
        recentlyAdded = result.recentlyAdded
        audiobooksInProgress = result.audiobooksInProgress
        mergeLibraries(result.libraries)
        enrichHomeWithLibrarySources()

        isLoading = false
        hasLoaded = true
        lastUpdated = .now
        persistToDiskCache()
    }

    func reload(servers: [ServerConnectionSnapshot]) async {
        loadedLibraryServerIDs.removeAll()
        await load(servers: servers, force: true)
    }

    // MARK: - Library

    func loadLibrary(servers: [ServerConnectionSnapshot], force: Bool = false) async {
        guard !servers.isEmpty else { return }
        let pending = servers.filter { force || !loadedLibraryServerIDs.contains($0.id) }
        guard !pending.isEmpty else { return }

        isLoadingLibrary = true
        let generation = UUID()
        libraryGeneration = generation
        let result = await repository.loadLibrary(servers: pending)

        guard libraryGeneration == generation else { return }

        if !result.videos.isEmpty {
            if pending.count < servers.count && !libraryItems.isEmpty {
                libraryItems = CatalogUnifier().unify(libraryItems + result.videos)
            } else {
                libraryItems = result.videos
            }
        }
        if !result.audiobooks.isEmpty || pending.count == servers.count {
            allAudiobooks = result.audiobooks
        }
        mergeLibraries(result.libraries)
        enrichHomeWithLibrarySources()

        for issue in result.issues where !issues.contains(issue) {
            issues.append(issue)
        }
        for id in result.loadedServerIDs {
            loadedLibraryServerIDs.insert(id)
        }

        isLoadingLibrary = false
        hasLoaded = true
        lastUpdated = .now
        persistToDiskCache()
    }

    private func restoreFromDiskCache() {
        guard let cached = DiskCatalogCache.load() else { return }
        if continueWatching.isEmpty { continueWatching = cached.continueWatching }
        if recentlyAdded.isEmpty { recentlyAdded = cached.recentVideos }
        if audiobooksInProgress.isEmpty { audiobooksInProgress = cached.recentAudiobooks }
        if libraries.isEmpty { libraries = cached.libraries }
        if libraryItems.isEmpty { libraryItems = cached.libraryItems }
        if allAudiobooks.isEmpty { allAudiobooks = cached.allAudiobooks }
        if hasHomeContent || !libraryItems.isEmpty || !allAudiobooks.isEmpty {
            hasLoaded = true
        }
        enrichHomeWithLibrarySources()
    }

    private func enrichHomeWithLibrarySources() {
        guard !libraryItems.isEmpty else { return }
        let unifier = CatalogUnifier()
        let libraryByID = Dictionary(libraryItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let libraryByTMDB: [String: UnifiedMediaItem] = Dictionary(
            libraryItems.compactMap { item in
                guard let tmdb = item.externalIDs.tmdbID?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !tmdb.isEmpty else { return nil }
                return ("\(item.kind.rawValue)|\(tmdb.lowercased())", item)
            },
            uniquingKeysWith: { first, _ in first }
        )

        func mergeWithLibrary(_ items: [UnifiedMediaItem]) -> [UnifiedMediaItem] {
            items.map { item in
                var candidates: [UnifiedMediaItem] = [item]
                if let match = libraryByID[item.id] {
                    candidates.append(match)
                } else if let tmdb = item.externalIDs.tmdbID?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !tmdb.isEmpty,
                          let match = libraryByTMDB["\(item.kind.rawValue)|\(tmdb.lowercased())"] {
                    candidates.append(match)
                }
                guard candidates.count > 1 else { return item }
                return unifier.unify(candidates).first ?? item
            }
        }

        continueWatching = mergeWithLibrary(continueWatching)
        recentlyAdded = mergeWithLibrary(recentlyAdded)
    }

    private func persistToDiskCache() {
        DiskCatalogCache.save(
            CachedCatalogSnapshot(
                continueWatching: continueWatching,
                recentVideos: recentlyAdded,
                recentAudiobooks: audiobooksInProgress,
                libraries: libraries,
                libraryItems: libraryItems,
                allAudiobooks: allAudiobooks
            )
        )
    }

    // MARK: - Search

    func search(_ rawQuery: String, servers: [ServerConnectionSnapshot]) async {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !servers.isEmpty, query.count >= 2 else {
            clearSearch()
            return
        }

        do {
            try await Task.sleep(for: .milliseconds(250))
        } catch {
            return
        }

        let generation = UUID()
        searchGeneration = generation
        isSearching = true

        let result = await repository.search(query: query, servers: servers)
        guard searchGeneration == generation else { return }

        searchItems = result.items.sorted {
            $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        searchAudiobooks = result.audiobooks
        searchIssues = result.issues
        isSearching = false
    }

    func clearSearch() {
        searchGeneration = UUID()
        searchItems = []
        searchAudiobooks = []
        searchIssues = []
        isSearching = false
    }

    func reset() {
        loadGeneration = UUID()
        libraryGeneration = UUID()
        searchGeneration = UUID()
        loadedLibraryServerIDs.removeAll()
        continueWatching = []
        recentlyAdded = []
        audiobooksInProgress = []
        libraries = []
        libraryItems = []
        allAudiobooks = []
        clearSearch()
        issues = []
        isLoading = false
        isLoadingLibrary = false
        hasLoaded = false
        lastUpdated = nil
    }

    private func mergeLibraries(_ incoming: [MediaLibrary]) {
        var merged = libraries
        for library in incoming {
            let exists = merged.contains {
                $0.serverID == library.serverID && $0.id == library.id
            }
            if !exists {
                merged.append(library)
            }
        }
        libraries = merged.sorted { lhs, rhs in
            if lhs.serverName != rhs.serverName {
                return lhs.serverName.localizedStandardCompare(rhs.serverName) == .orderedAscending
            }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }
}

import Foundation

/// Non-fatal per-server issue surfaced during catalog loading or search.
public struct CatalogIssue: Identifiable, Hashable, Sendable {
    public let serverName: String
    public let message: String
    public let isOffline: Bool

    public var id: String { "\(serverName)|\(message)" }
}

/// Unified Home catalog payload returned by `MediaCatalogRepository`.
public struct HomeCatalogResult: Sendable {
    public let continueWatching: [UnifiedMediaItem]
    public let recentlyAdded: [UnifiedMediaItem]
    public let audiobooksInProgress: [AudiobookItem]
    public let libraries: [MediaLibrary]
    public let issues: [CatalogIssue]
}

/// Unified Library catalog payload returned by `MediaCatalogRepository`.
public struct LibraryCatalogResult: Sendable {
    public let videos: [UnifiedMediaItem]
    public let audiobooks: [AudiobookItem]
    public let libraries: [MediaLibrary]
    public let issues: [CatalogIssue]
    public let loadedServerIDs: [UUID]
}

/// Unified Search payload returned by `MediaCatalogRepository`.
public struct SearchCatalogResult: Sendable {
    public let items: [UnifiedMediaItem]
    public let audiobooks: [AudiobookItem]
    public let issues: [CatalogIssue]
}

/// Per-server home payload prior to cross-server unification.
public struct CatalogServerHomePayload: Sendable {
    public let server: ServerConnectionSnapshot
    public let continueWatching: [UnifiedMediaItem]
    public let recentlyAdded: [UnifiedMediaItem]
    public let audiobooks: [AudiobookItem]
    public let libraries: [MediaLibrary]
    public let issues: [CatalogIssue]
}

/// Per-server library payload prior to cross-server unification.
public struct CatalogServerLibraryPayload: Sendable {
    public let server: ServerConnectionSnapshot
    public let videos: [UnifiedMediaItem]
    public let audiobooks: [AudiobookItem]
    public let libraries: [MediaLibrary]
    public let issues: [CatalogIssue]
}

/// Per-server search payload prior to cross-server unification.
public struct CatalogServerSearchPayload: Sendable {
    public let server: ServerConnectionSnapshot
    public let items: [UnifiedMediaItem]
    public let audiobooks: [AudiobookItem]
    public let issues: [CatalogIssue]
}

/// Uniform adapter seam implemented by each VOD/Audiobook server client.
public protocol MediaProvider: Sendable {
    var server: ServerConnectionSnapshot { get }
    func fetchHomePayload() async -> CatalogServerHomePayload
    func fetchLibraryPayload() async -> CatalogServerLibraryPayload
    func fetchSearchPayload(query: String) async -> CatalogServerSearchPayload
}

/// Deep repository that resolves server credentials, fans out requests concurrently,
/// and unifies results across Plex, Jellyfin, and Audiobookshelf.
public struct MediaCatalogRepository: Sendable {
    private let sessionStore: ServerSessionStore
    private let unifier: CatalogUnifier

    public init(
        sessionStore: ServerSessionStore = ServerSessionStore(),
        unifier: CatalogUnifier = CatalogUnifier()
    ) {
        self.sessionStore = sessionStore
        self.unifier = unifier
    }

    public func loadHome(servers: [ServerConnectionSnapshot]) async -> HomeCatalogResult {
        let payloads = await withTaskGroup(
            of: CatalogServerHomePayload.self,
            returning: [CatalogServerHomePayload].self
        ) { group in
            for server in servers {
                group.addTask {
                    await self.provider(for: server).fetchHomePayload()
                }
            }
            var collected: [CatalogServerHomePayload] = []
            for await payload in group {
                collected.append(payload)
            }
            return collected
        }

        return HomeCatalogResult(
            continueWatching: sortByPlayback(unifier.unify(payloads.flatMap(\.continueWatching))),
            recentlyAdded: sortByAdded(unifier.unify(payloads.flatMap(\.recentlyAdded))),
            audiobooksInProgress: dedupeAudiobooks(payloads.flatMap(\.audiobooks), sortByProgress: true),
            libraries: sortedLibraries(payloads.flatMap(\.libraries)),
            issues: payloads.flatMap(\.issues)
        )
    }

    public func loadLibrary(servers: [ServerConnectionSnapshot]) async -> LibraryCatalogResult {
        let payloads = await withTaskGroup(
            of: CatalogServerLibraryPayload.self,
            returning: [CatalogServerLibraryPayload].self
        ) { group in
            for server in servers {
                group.addTask {
                    await self.provider(for: server).fetchLibraryPayload()
                }
            }
            var collected: [CatalogServerLibraryPayload] = []
            for await payload in group {
                collected.append(payload)
            }
            return collected
        }

        return LibraryCatalogResult(
            videos: sortByAdded(unifier.unify(payloads.flatMap(\.videos))),
            audiobooks: dedupeAudiobooks(payloads.flatMap(\.audiobooks), sortByProgress: false),
            libraries: sortedLibraries(payloads.flatMap(\.libraries)),
            issues: payloads.flatMap(\.issues),
            loadedServerIDs: payloads.map(\.server.id)
        )
    }

    public func search(query: String, servers: [ServerConnectionSnapshot]) async -> SearchCatalogResult {
        let payloads = await withTaskGroup(
            of: CatalogServerSearchPayload.self,
            returning: [CatalogServerSearchPayload].self
        ) { group in
            for server in servers {
                group.addTask {
                    await self.provider(for: server).fetchSearchPayload(query: query)
                }
            }
            var collected: [CatalogServerSearchPayload] = []
            for await payload in group {
                collected.append(payload)
            }
            return collected
        }

        return SearchCatalogResult(
            items: unifier.unify(payloads.flatMap(\.items)),
            audiobooks: dedupeAudiobooks(payloads.flatMap(\.audiobooks), sortByProgress: false),
            issues: payloads.flatMap(\.issues)
        )
    }

    // MARK: - Provider Factory

    private func provider(for server: ServerConnectionSnapshot) -> any MediaProvider {
        if server.kind == .xtream {
            return EmptyMediaProvider(server: server)
        }

        let credentials: ServerCredentials
        do {
            credentials = try sessionStore.credentials(for: server)
        } catch {
            return FailingMediaProvider(server: server, message: error.localizedDescription)
        }

        switch server.kind {
        case .plex:
            return PlexMediaProvider(credentials: credentials)
        case .jellyfin:
            return JellyfinMediaProvider(credentials: credentials)
        case .audiobookshelf:
            return AudiobookshelfMediaProvider(credentials: credentials)
        case .xtream, .seerr:
            return EmptyMediaProvider(server: server)
        }
    }

    // MARK: - Sorting & Deduplication

    private func sortByPlayback(_ items: [UnifiedMediaItem]) -> [UnifiedMediaItem] {
        items.sorted { lhs, rhs in
            let left = lhs.lastPlayedAt ?? .distantPast
            let right = rhs.lastPlayedAt ?? .distantPast
            if left != right { return left > right }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    private func sortByAdded(_ items: [UnifiedMediaItem]) -> [UnifiedMediaItem] {
        items.sorted { lhs, rhs in
            let left = lhs.addedAt ?? .distantPast
            let right = rhs.addedAt ?? .distantPast
            if left != right { return left > right }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    private func sortedLibraries(_ items: [MediaLibrary]) -> [MediaLibrary] {
        var seen: Set<String> = []
        var unique: [MediaLibrary] = []
        for library in items {
            let key = "\(library.serverID.uuidString)|\(library.id)"
            if seen.insert(key).inserted {
                unique.append(library)
            }
        }
        return unique.sorted { lhs, rhs in
            if lhs.serverName != rhs.serverName {
                return lhs.serverName.localizedStandardCompare(rhs.serverName) == .orderedAscending
            }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    private func dedupeAudiobooks(
        _ items: [AudiobookItem],
        sortByProgress: Bool
    ) -> [AudiobookItem] {
        var seen: Set<String> = []
        var audiobooks: [AudiobookItem] = []
        for item in items {
            let key = "\(item.serverID.uuidString)|\(item.id)"
            if seen.insert(key).inserted {
                audiobooks.append(item)
            }
        }
        if sortByProgress {
            return audiobooks.sorted { lhs, rhs in
                let left = lhs.lastUpdatedAt ?? .distantPast
                let right = rhs.lastUpdatedAt ?? .distantPast
                if left != right { return left > right }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
        return audiobooks.sorted {
            $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }
}

// MARK: - Provider Adapters

private struct EmptyMediaProvider: MediaProvider {
    let server: ServerConnectionSnapshot

    func fetchHomePayload() async -> CatalogServerHomePayload {
        CatalogServerHomePayload(server: server, continueWatching: [], recentlyAdded: [], audiobooks: [], libraries: [], issues: [])
    }

    func fetchLibraryPayload() async -> CatalogServerLibraryPayload {
        CatalogServerLibraryPayload(server: server, videos: [], audiobooks: [], libraries: [], issues: [])
    }

    func fetchSearchPayload(query: String) async -> CatalogServerSearchPayload {
        CatalogServerSearchPayload(server: server, items: [], audiobooks: [], issues: [])
    }
}

private struct FailingMediaProvider: MediaProvider {
    let server: ServerConnectionSnapshot
    let message: String

    private var issue: CatalogIssue {
        CatalogIssue(serverName: server.name, message: message, isOffline: false)
    }

    func fetchHomePayload() async -> CatalogServerHomePayload {
        CatalogServerHomePayload(server: server, continueWatching: [], recentlyAdded: [], audiobooks: [], libraries: [], issues: [issue])
    }

    func fetchLibraryPayload() async -> CatalogServerLibraryPayload {
        CatalogServerLibraryPayload(server: server, videos: [], audiobooks: [], libraries: [], issues: [issue])
    }

    func fetchSearchPayload(query: String) async -> CatalogServerSearchPayload {
        CatalogServerSearchPayload(server: server, items: [], audiobooks: [], issues: [issue])
    }
}

private struct PlexMediaProvider: MediaProvider {
    let credentials: ServerCredentials
    var server: ServerConnectionSnapshot { credentials.server }

    private var client: PlexMediaClient {
        PlexMediaClient(
            baseURL: credentials.baseURL,
            token: credentials.token,
            serverID: server.id,
            serverName: server.name
        )
    }

    func fetchHomePayload() async -> CatalogServerHomePayload {
        async let libraries = outcome { try await client.fetchLibraries() }
        async let watching = outcome { try await client.fetchContinueWatching() }
        async let recent = outcome { try await client.fetchRecentlyAdded() }
        let (libraryResult, watchingResult, recentResult) = await (libraries, watching, recent)

        return CatalogServerHomePayload(
            server: server,
            continueWatching: watchingResult.value ?? [],
            recentlyAdded: recentResult.value ?? [],
            audiobooks: [],
            libraries: libraryResult.value ?? [],
            issues: [
                issue(for: watchingResult.failure, server: server),
                issue(for: recentResult.failure, server: server),
                issue(for: libraryResult.failure, server: server)
            ].compactMap { $0 }
        )
    }

    func fetchLibraryPayload() async -> CatalogServerLibraryPayload {
        let libraryResult = await outcome { try await client.fetchLibraries() }
        var videos: [UnifiedMediaItem] = []
        var issues: [CatalogIssue] = []
        if let failure = libraryResult.failure, let issue = issue(for: failure, server: server) {
            issues.append(issue)
        }
        let videoLibraries = (libraryResult.value ?? []).filter { $0.kind.isVideo }
        let fetchedResults = await withTaskGroup(of: ([UnifiedMediaItem], CatalogIssue?).self) { group in
            for library in videoLibraries {
                group.addTask {
                    let items = await outcome { try await self.client.fetchLibraryItems(sectionKey: library.id) }
                    let itemIssue = items.failure.flatMap { issue(for: $0, server: self.server) }
                    return (items.value ?? [], itemIssue)
                }
            }
            var collected: [([UnifiedMediaItem], CatalogIssue?)] = []
            for await result in group {
                collected.append(result)
            }
            return collected
        }
        for (items, itemIssue) in fetchedResults {
            videos.append(contentsOf: items)
            if let itemIssue { issues.append(itemIssue) }
        }
        return CatalogServerLibraryPayload(
            server: server,
            videos: videos,
            audiobooks: [],
            libraries: libraryResult.value ?? [],
            issues: issues
        )
    }

    func fetchSearchPayload(query: String) async -> CatalogServerSearchPayload {
        let result = await outcome { try await client.search(query: query) }
        return CatalogServerSearchPayload(
            server: server,
            items: result.value ?? [],
            audiobooks: [],
            issues: [issue(for: result.failure, server: server)].compactMap { $0 }
        )
    }
}

private struct JellyfinMediaProvider: MediaProvider {
    let credentials: ServerCredentials
    var server: ServerConnectionSnapshot { credentials.server }

    private var client: JellyfinMediaClient {
        JellyfinMediaClient(
            baseURL: credentials.baseURL,
            token: credentials.token,
            serverID: server.id,
            serverName: server.name
        )
    }

    func fetchHomePayload() async -> CatalogServerHomePayload {
        let userID: String
        do {
            userID = try await client.resolveUserID(preferredUsername: server.username)
        } catch {
            let issue = issue(for: failure(for: error), server: server)
            return CatalogServerHomePayload(
                server: server,
                continueWatching: [],
                recentlyAdded: [],
                audiobooks: [],
                libraries: [],
                issues: [issue].compactMap { $0 }
            )
        }

        async let libraries = outcome { try await client.fetchUserViews(userID: userID) }
        async let watching = outcome { try await client.fetchResume(userID: userID) }
        async let recent = outcome { try await client.fetchLatest(userID: userID) }
        let (libraryResult, watchingResult, recentResult) = await (libraries, watching, recent)

        return CatalogServerHomePayload(
            server: server,
            continueWatching: watchingResult.value ?? [],
            recentlyAdded: recentResult.value ?? [],
            audiobooks: [],
            libraries: libraryResult.value ?? [],
            issues: [
                issue(for: watchingResult.failure, server: server),
                issue(for: recentResult.failure, server: server),
                issue(for: libraryResult.failure, server: server)
            ].compactMap { $0 }
        )
    }

    func fetchLibraryPayload() async -> CatalogServerLibraryPayload {
        let userID: String
        do {
            userID = try await client.resolveUserID(preferredUsername: server.username)
        } catch {
            let issue = issue(for: failure(for: error), server: server)
            return CatalogServerLibraryPayload(server: server, videos: [], audiobooks: [], libraries: [], issues: [issue].compactMap { $0 })
        }

        let libraryResult = await outcome { try await client.fetchUserViews(userID: userID) }
        var videos: [UnifiedMediaItem] = []
        var issues: [CatalogIssue] = []
        if let failure = libraryResult.failure, let issue = issue(for: failure, server: server) {
            issues.append(issue)
        }
        let videoLibraries = (libraryResult.value ?? []).filter { $0.kind.isVideo }
        let fetchedResults = await withTaskGroup(of: ([UnifiedMediaItem], CatalogIssue?).self) { group in
            for library in videoLibraries {
                group.addTask {
                    let items = await outcome { try await self.client.fetchLibraryItems(userID: userID, libraryID: library.id) }
                    let itemIssue = items.failure.flatMap { issue(for: $0, server: self.server) }
                    return (items.value ?? [], itemIssue)
                }
            }
            var collected: [([UnifiedMediaItem], CatalogIssue?)] = []
            for await result in group {
                collected.append(result)
            }
            return collected
        }
        for (items, itemIssue) in fetchedResults {
            videos.append(contentsOf: items)
            if let itemIssue { issues.append(itemIssue) }
        }
        return CatalogServerLibraryPayload(
            server: server,
            videos: videos,
            audiobooks: [],
            libraries: libraryResult.value ?? [],
            issues: issues
        )
    }

    func fetchSearchPayload(query: String) async -> CatalogServerSearchPayload {
        do {
            let userID = try await client.resolveUserID(preferredUsername: server.username)
            let result = await outcome { try await client.search(userID: userID, query: query) }
            return CatalogServerSearchPayload(
                server: server,
                items: result.value ?? [],
                audiobooks: [],
                issues: [issue(for: result.failure, server: server)].compactMap { $0 }
            )
        } catch {
            let issue = issue(for: failure(for: error), server: server)
            return CatalogServerSearchPayload(server: server, items: [], audiobooks: [], issues: [issue].compactMap { $0 })
        }
    }
}

private struct AudiobookshelfMediaProvider: MediaProvider {
    let credentials: ServerCredentials
    var server: ServerConnectionSnapshot { credentials.server }

    private var client: AudiobookshelfMediaClient {
        AudiobookshelfMediaClient(
            baseURL: credentials.baseURL,
            token: credentials.token,
            serverID: server.id,
            serverName: server.name
        )
    }

    func fetchHomePayload() async -> CatalogServerHomePayload {
        async let libraries = outcome { try await client.fetchLibraries() }
        async let progress = outcome { try await client.fetchItemsInProgress() }
        let (libraryResult, progressResult) = await (libraries, progress)

        return CatalogServerHomePayload(
            server: server,
            continueWatching: [],
            recentlyAdded: [],
            audiobooks: progressResult.value ?? [],
            libraries: libraryResult.value ?? [],
            issues: [
                issue(for: progressResult.failure, server: server),
                issue(for: libraryResult.failure, server: server)
            ].compactMap { $0 }
        )
    }

    func fetchLibraryPayload() async -> CatalogServerLibraryPayload {
        let libraryResult = await outcome { try await client.fetchLibraryDescriptors() }
        var audiobooks: [AudiobookItem] = []
        var issues: [CatalogIssue] = []
        if let failure = libraryResult.failure, let issue = issue(for: failure, server: server) {
            issues.append(issue)
        }
        let descriptors = libraryResult.value ?? []
        for descriptor in descriptors where descriptor.kind == .audiobook {
            let items = await outcome { try await client.fetchLibraryItems(libraryID: descriptor.id) }
            audiobooks.append(contentsOf: items.value ?? [])
            if let failure = items.failure, let issue = issue(for: failure, server: server) {
                issues.append(issue)
            }
        }
        return CatalogServerLibraryPayload(
            server: server,
            videos: [],
            audiobooks: audiobooks,
            libraries: AudiobookshelfMediaClient.libraries(from: descriptors, serverID: server.id, serverName: server.name),
            issues: issues
        )
    }

    func fetchSearchPayload(query: String) async -> CatalogServerSearchPayload {
        let descriptors = await outcome { try await client.fetchLibraryDescriptors() }
        var books: [AudiobookItem] = []
        var issues: [CatalogIssue] = []
        if let failure = descriptors.failure, let issue = issue(for: failure, server: server) {
            issues.append(issue)
        }
        for descriptor in (descriptors.value ?? []).prefix(3) {
            let result = await outcome { try await client.search(libraryID: descriptor.id, query: query) }
            books.append(contentsOf: result.value ?? [])
            if let failure = result.failure, let issue = issue(for: failure, server: server) {
                issues.append(issue)
            }
        }
        return CatalogServerSearchPayload(server: server, items: [], audiobooks: books, issues: issues)
    }
}

// MARK: - Outcome Helpers

private struct ProviderOutcome<T: Sendable>: Sendable {
    let value: T?
    let failure: ProviderFailure?
}

private struct ProviderFailure: Sendable {
    let message: String
    let isOffline: Bool
}

private func outcome<T: Sendable>(
    _ operation: @Sendable () async throws -> T
) async -> ProviderOutcome<T> {
    do {
        return ProviderOutcome(value: try await operation(), failure: nil)
    } catch {
        return ProviderOutcome(value: nil, failure: failure(for: error))
    }
}

private func failure(for error: Error) -> ProviderFailure? {
    if error is CancellationError { return nil }
    if let urlError = error as? URLError {
        if urlError.code == .cancelled { return nil }
        let offlineCodes: Set<URLError.Code> = [
            .notConnectedToInternet,
            .cannotFindHost,
            .cannotConnectToHost,
            .networkConnectionLost,
            .timedOut,
            .dnsLookupFailed,
            .secureConnectionFailed
        ]
        return ProviderFailure(
            message: urlError.localizedDescription,
            isOffline: offlineCodes.contains(urlError.code)
        )
    }
    return ProviderFailure(message: error.localizedDescription, isOffline: false)
}

private func issue(for failure: ProviderFailure?, server: ServerConnectionSnapshot) -> CatalogIssue? {
    guard let failure else { return nil }
    return CatalogIssue(serverName: server.name, message: failure.message, isOffline: failure.isOffline)
}

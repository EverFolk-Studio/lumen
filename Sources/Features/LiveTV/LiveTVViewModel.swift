import LumenCore
import Foundation
import Observation

/// Loads Xtream live TV channels, categories and EPG.
@MainActor
@Observable
final class LiveTVViewModel {
    // MARK: - Types

    enum Filter: String, CaseIterable, Identifiable, Sendable {
        case all
        case favorites
        case recents

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "Todos"
            case .favorites: return "Favoritos"
            case .recents: return "Recientes"
            }
        }

        var symbol: String {
            switch self {
            case .all: return "rectangle.grid.2x2"
            case .favorites: return "star.fill"
            case .recents: return "clock.arrow.circlepath"
            }
        }
    }

    struct Issue: Identifiable, Hashable, Sendable {
        let serverName: String
        let message: String

        var id: String { "\(serverName)|\(message)" }
    }

    struct NowAndNext: Hashable, Sendable {
        let current: XtreamEPGProgram?
        let next: XtreamEPGProgram?
    }

    struct CategoryEntry: Identifiable, Hashable, Sendable {
        let serverID: UUID
        let serverName: String
        let category: XtreamCategory

        var id: String { "\(serverID.uuidString)|\(category.categoryID)" }
    }

    // MARK: - Dependencies

    @ObservationIgnored private let keychain: KeychainService
    @ObservationIgnored private let authClient: XtreamAuthClient
    @ObservationIgnored private let liveClient: XtreamLiveClient
    @ObservationIgnored private let cache: DiskEPGCache
    @ObservationIgnored private var loadGeneration = UUID()
    @ObservationIgnored private var passwordsByServer: [UUID: String] = [:]
    @ObservationIgnored private var loadingEPGKeys: Set<String> = []

    let preferences: LiveTVPreferencesStore

    // MARK: - State

    var servers: [ServerConnectionSnapshot] = []
    var channels: [XtreamChannel] = []
    var categoriesByServer: [UUID: [XtreamCategory]] = [:]
    var accountsByServer: [UUID: XtreamAccountInfo] = [:]
    var epgByChannel: [String: [XtreamEPGProgram]] = [:]
    var selectedServerID: UUID?
    var selectedCategory: CategoryEntry?
    var filter: Filter = .all
    var searchText = ""
    var isLoading = false
    var hasLoaded = false
    var issues: [Issue] = []
    var lastUpdated: Date?

    init(
        keychain: KeychainService = .shared,
        preferences: LiveTVPreferencesStore = LiveTVPreferencesStore(),
        cache: DiskEPGCache = DiskEPGCache(),
        authClient: XtreamAuthClient = XtreamAuthClient(),
        liveClient: XtreamLiveClient = XtreamLiveClient()
    ) {
        self.keychain = keychain
        self.preferences = preferences
        self.cache = cache
        self.authClient = authClient
        self.liveClient = liveClient
    }

    // MARK: - Loading

    func load(servers allServers: [ServerConnectionSnapshot], force: Bool = false) async {
        let xtreamServers = allServers.filter { $0.kind == .xtream }
        let previousIDs = servers.map(\.id)
        servers = xtreamServers

        guard !xtreamServers.isEmpty else {
            reset()
            return
        }

        let idsChanged = previousIDs != xtreamServers.map(\.id)
        if isLoading && !force && !idsChanged { return }
        if hasLoaded && !force && !idsChanged { return }

        isLoading = true
        let generation = UUID()
        loadGeneration = generation

        if channels.isEmpty, let cached = DiskXtreamCache.load() {
            let activeIDs = Set(xtreamServers.map(\.id))
            let filteredChannels = cached.channels.filter { activeIDs.contains($0.serverID) }
            if !filteredChannels.isEmpty {
                channels = filteredChannels
                categoriesByServer = cached.categoriesByServer.filter { activeIDs.contains($0.key) }
            }
        }

        var passwords: [UUID: String] = [:]
        var missingIssues: [Issue] = []
        for server in xtreamServers {
            if let password = try? keychain.token(for: ServersViewModel.tokenAccount(for: server.id)),
               !password.isEmpty {
                passwords[server.id] = password
            } else {
                missingIssues.append(Issue(
                    serverName: server.name,
                    message: "No hay contraseña guardada. Vuelve a conectar el servidor Xtream Codes."
                ))
            }
        }

        let authClient = self.authClient
        let liveClient = self.liveClient
        let loadable = xtreamServers.filter { passwords[$0.id] != nil }

        let payloads = await withTaskGroup(of: ServerPayload.self, returning: [ServerPayload].self) { group in
            for server in loadable {
                let password = passwords[server.id] ?? ""
                group.addTask {
                    await Self.loadServer(
                        server: server,
                        password: password,
                        authClient: authClient,
                        liveClient: liveClient
                    )
                }
            }
            var collected: [ServerPayload] = []
            for await payload in group {
                collected.append(payload)
            }
            return collected
        }

        guard loadGeneration == generation else { return }

        var newChannels: [XtreamChannel] = []
        var newCategories: [UUID: [XtreamCategory]] = [:]
        var newAccounts: [UUID: XtreamAccountInfo] = [:]
        var newIssues = missingIssues

        for payload in payloads {
            newChannels.append(contentsOf: payload.channels)
            newCategories[payload.server.id] = payload.categories
            if let account = payload.account {
                newAccounts[payload.server.id] = account
            }
            newIssues.append(contentsOf: payload.issues)
        }

        channels = newChannels
        categoriesByServer = newCategories
        accountsByServer = newAccounts
        issues = newIssues
        passwordsByServer = passwords

        if let selectedServerID, !xtreamServers.contains(where: { $0.id == selectedServerID }) {
            self.selectedServerID = nil
        }
        if let category = selectedCategory {
            let exists = (newCategories[category.serverID] ?? []).contains {
                $0.categoryID == category.category.categoryID
            }
            if !exists {
                selectedCategory = nil
            }
        }

        isLoading = false
        hasLoaded = true
        lastUpdated = .now
        if !newChannels.isEmpty {
            DiskXtreamCache.save(
                CachedXtreamSnapshot(
                    channels: newChannels,
                    categoriesByServer: newCategories
                )
            )
        }
    }

    private func reset() {
        loadGeneration = UUID()
        channels = []
        categoriesByServer = [:]
        accountsByServer = [:]
        epgByChannel = [:]
        passwordsByServer = [:]
        selectedServerID = nil
        selectedCategory = nil
        filter = .all
        searchText = ""
        issues = []
        isLoading = false
        hasLoaded = false
        lastUpdated = nil
    }

    // MARK: - Selection

    func selectServer(_ id: UUID?) {
        selectedServerID = id
        if let category = selectedCategory, let id, category.serverID != id {
            selectedCategory = nil
        }
    }

    func selectCategory(_ entry: CategoryEntry?) {
        selectedCategory = entry
        if let entry {
            selectedServerID = entry.serverID
        }
    }

    // MARK: - Favorites & recents

    func isFavorite(_ channel: XtreamChannel) -> Bool {
        preferences.isFavorite(channelID: channel.streamID, serverID: channel.serverID)
    }

    func toggleFavorite(_ channel: XtreamChannel) {
        preferences.toggleFavorite(channelID: channel.streamID, serverID: channel.serverID)
    }

    func recordRecent(_ channel: XtreamChannel) {
        preferences.recordRecent(channelID: channel.streamID, serverID: channel.serverID)
    }

    // MARK: - Categories

    var manageableCategories: [CategoryEntry] {
        var entries: [CategoryEntry] = []
        for server in servers {
            for category in categoriesByServer[server.id] ?? [] {
                entries.append(CategoryEntry(
                    serverID: server.id,
                    serverName: server.name,
                    category: category
                ))
            }
        }
        return entries.sorted { lhs, rhs in
            if lhs.serverName != rhs.serverName {
                return lhs.serverName.localizedStandardCompare(rhs.serverName) == .orderedAscending
            }
            return lhs.category.categoryName.localizedStandardCompare(rhs.category.categoryName) == .orderedAscending
        }
    }

    var visibleCategories: [CategoryEntry] {
        let scoped: [CategoryEntry]
        if let selectedServerID {
            scoped = manageableCategories.filter { $0.serverID == selectedServerID }
        } else {
            scoped = manageableCategories
        }
        return scoped.filter {
            !preferences.isCategoryHidden($0.category.categoryID, serverID: $0.serverID)
        }
    }

    func isCategoryHidden(_ categoryID: String, serverID: UUID) -> Bool {
        preferences.isCategoryHidden(categoryID, serverID: serverID)
    }

    func setCategoryHidden(_ categoryID: String, serverID: UUID, hidden: Bool) {
        preferences.setCategoryHidden(categoryID, serverID: serverID, hidden: hidden)
        if hidden,
           let category = selectedCategory,
           category.serverID == serverID,
           category.category.categoryID == categoryID {
            selectedCategory = nil
        }
    }

    // MARK: - Filtering

    var filteredChannels: [XtreamChannel] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let scoped = channels.filter { channel in
            if let selectedServerID, channel.serverID != selectedServerID {
                return false
            }
            if let selectedCategory {
                let sameServer = channel.serverID == selectedCategory.serverID
                let sameCategory = channel.categoryID == selectedCategory.category.categoryID
                if !sameServer || !sameCategory {
                    return false
                }
            }
            if isHidden(channel) {
                return false
            }
            switch filter {
            case .all:
                break
            case .favorites:
                if !isFavorite(channel) {
                    return false
                }
            case .recents:
                break
            }
            if !query.isEmpty {
                return matches(channel, query: query)
            }
            return true
        }

        guard filter == .recents else { return scoped }

        var byKey: [String: XtreamChannel] = [:]
        for channel in scoped {
            byKey[channel.cacheKey] = channel
        }
        let serverScope = selectedServerID.map { [$0] } ?? servers.map(\.id)
        var ordered: [XtreamChannel] = []
        for serverID in serverScope {
            for channelID in preferences.recentChannelIDs(for: serverID) {
                let key = "\(serverID.uuidString)|\(channelID)"
                if let channel = byKey[key] {
                    ordered.append(channel)
                }
            }
        }
        return ordered
    }

    private func isHidden(_ channel: XtreamChannel) -> Bool {
        guard let categoryID = channel.categoryID else { return false }
        return preferences.isCategoryHidden(categoryID, serverID: channel.serverID)
    }

    private func matches(_ channel: XtreamChannel, query: String) -> Bool {
        if channel.name.localizedCaseInsensitiveContains(query) {
            return true
        }
        if let epgID = channel.epgChannelID, epgID.localizedCaseInsensitiveContains(query) {
            return true
        }
        return (epgByChannel[channel.cacheKey] ?? []).contains {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.description.localizedCaseInsensitiveContains(query)
        }
    }

    // MARK: - EPG

    var epgRequestKey: String {
        [
            selectedServerID?.uuidString ?? "all",
            selectedCategory?.id ?? "all",
            filter.rawValue,
            searchText,
            String(channels.count)
        ].joined(separator: "|")
    }

    func programs(for channel: XtreamChannel) -> [XtreamEPGProgram] {
        (epgByChannel[channel.cacheKey] ?? []).sorted { $0.start < $1.start }
    }

    func nowAndNext(for channel: XtreamChannel, at date: Date = .now) -> NowAndNext {
        let programs = programs(for: channel)
        guard !programs.isEmpty else {
            return NowAndNext(current: nil, next: nil)
        }
        let current = programs.first { $0.isLive(at: date) }
        let next = programs.first { $0.start > date }
        return NowAndNext(current: current, next: next)
    }

    func ensureEPG(for channels: [XtreamChannel]) async {
        let targets = channels.prefix(48).filter {
            epgByChannel[$0.cacheKey] == nil && !loadingEPGKeys.contains($0.cacheKey)
        }
        guard !targets.isEmpty else { return }

        for channel in targets {
            loadingEPGKeys.insert(channel.cacheKey)
        }
        defer {
            for channel in targets {
                loadingEPGKeys.remove(channel.cacheKey)
            }
        }

        let cache = self.cache
        let liveClient = self.liveClient
        var serverLookup: [UUID: ServerConnectionSnapshot] = [:]
        for server in servers {
            serverLookup[server.id] = server
        }

        var index = 0
        while index < targets.count {
            let upperBound = min(index + 6, targets.count)
            let batch = Array(targets[index..<upperBound])
            index = upperBound

            await withTaskGroup(of: (String, [XtreamEPGProgram]).self) { group in
                for channel in batch {
                    guard let password = passwordsByServer[channel.serverID],
                          let server = serverLookup[channel.serverID],
                          let username = server.username,
                          let baseURL = ServerURL.normalized(server.baseURLString) else {
                        continue
                    }
                    group.addTask {
                        await Self.loadPrograms(
                            channel: channel,
                            baseURL: baseURL,
                            username: username,
                            password: password,
                            client: liveClient,
                            cache: cache
                        )
                    }
                }
                for await (key, programs) in group {
                    if !programs.isEmpty {
                        epgByChannel[key] = programs
                    }
                }
            }

            if Task.isCancelled { return }
        }
    }

    // MARK: - Account summary

    var connectionSummary: String? {
        let accounts: [XtreamAccountInfo]
        if let selectedServerID {
            accounts = [accountsByServer[selectedServerID]].compactMap { $0 }
        } else {
            accounts = servers.compactMap { accountsByServer[$0.id] }
        }
        guard !accounts.isEmpty else { return nil }
        let active = accounts.reduce(0) { $0 + $1.activeConnections }
        let max = accounts.reduce(0) { $0 + $1.maxConnections }
        guard max > 0 else { return nil }
        return "\(active)/\(max) conexiones"
    }

    var statusSubtitle: String {
        var parts: [String] = []
        parts.append("\(filteredChannels.count) \(filteredChannels.count == 1 ? "canal" : "canales")")
        if let connectionSummary {
            parts.append(connectionSummary)
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Payloads

    private struct ServerPayload: Sendable {
        let server: ServerConnectionSnapshot
        let account: XtreamAccountInfo?
        let categories: [XtreamCategory]
        let channels: [XtreamChannel]
        let issues: [Issue]
    }

    private struct Outcome<T: Sendable>: Sendable {
        let value: T?
        let message: String?
    }

    nonisolated private static func outcome<T: Sendable>(
        _ operation: @Sendable () async throws -> T
    ) async -> Outcome<T> {
        do {
            return Outcome(value: try await operation(), message: nil)
        } catch is CancellationError {
            return Outcome(value: nil, message: nil)
        } catch {
            if let urlError = error as? URLError, urlError.code == .cancelled {
                return Outcome(value: nil, message: nil)
            }
            return Outcome(value: nil, message: error.localizedDescription)
        }
    }

    nonisolated private static func loadServer(
        server: ServerConnectionSnapshot,
        password: String,
        authClient: XtreamAuthClient,
        liveClient: XtreamLiveClient
    ) async -> ServerPayload {
        guard let baseURL = ServerURL.normalized(server.baseURLString),
              let username = server.username?.trimmingCharacters(in: .whitespacesAndNewlines),
              !username.isEmpty else {
            return ServerPayload(
                server: server,
                account: nil,
                categories: [],
                channels: [],
                issues: [Issue(
                    serverName: server.name,
                    message: "Faltan la URL o el usuario del servidor Xtream Codes."
                )]
            )
        }

        async let accountOutcome = outcome {
            try await authClient.authenticate(baseURL: baseURL, username: username, password: password)
        }
        async let categoriesOutcome = outcome {
            try await liveClient.fetchCategories(baseURL: baseURL, username: username, password: password)
        }
        async let channelsOutcome = outcome {
            try await liveClient.fetchChannels(
                baseURL: baseURL,
                username: username,
                password: password,
                serverID: server.id,
                serverName: server.name
            )
        }

        let (account, categories, channels) = await (accountOutcome, categoriesOutcome, channelsOutcome)

        var issues: [Issue] = []
        if let message = channels.message {
            issues.append(Issue(serverName: server.name, message: message))
        }
        if let message = categories.message, !issues.contains(where: { $0.message == message }) {
            issues.append(Issue(serverName: server.name, message: message))
        }
        if let message = account.message, channels.value == nil,
           !issues.contains(where: { $0.message == message }) {
            issues.append(Issue(serverName: server.name, message: message))
        }

        return ServerPayload(
            server: server,
            account: account.value?.account,
            categories: categories.value ?? [],
            channels: channels.value ?? [],
            issues: issues
        )
    }

    nonisolated private static func loadPrograms(
        channel: XtreamChannel,
        baseURL: URL,
        username: String,
        password: String,
        client: XtreamLiveClient,
        cache: DiskEPGCache
    ) async -> (String, [XtreamEPGProgram]) {
        if let cached = await cache.programs(for: channel.cacheKey), !cached.isEmpty {
            return (channel.cacheKey, cached)
        }
        do {
            let programs = try await client.fetchShortEPG(
                baseURL: baseURL,
                username: username,
                password: password,
                streamID: channel.streamID,
                limit: 4
            )
            if !programs.isEmpty {
                try? await cache.store(programs, for: channel.cacheKey)
            }
            return (channel.cacheKey, programs)
        } catch {
            return (channel.cacheKey, [])
        }
    }
}

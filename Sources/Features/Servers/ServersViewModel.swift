import LumenCore
import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class ServersViewModel {
    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private let keychain: KeychainService
    @ObservationIgnored private let plexClient: PlexAuthClient
    @ObservationIgnored private let jellyfinClient: JellyfinAuthClient
    @ObservationIgnored private let audiobookshelfClient: AudiobookshelfAuthClient
    @ObservationIgnored private let xtreamAuthClient: XtreamAuthClient

    @ObservationIgnored private var plexPollingTask: Task<Void, Never>?
    @ObservationIgnored private var jellyfinPollingTask: Task<Void, Never>?

    var servers: [ServerConnectionSnapshot] = []
    var isPresentingAddServer = false
    var isWorking = false
    var errorMessage: String?
    var successCount = 0
    var errorCount = 0

    var plexPin: PlexPin?
    /// URL de autorización OAuth directo de Plex (generada cuando hay un PIN disponible).
    var plexAuthURL: URL?
    var jellyfinQuickConnect: JellyfinQuickConnectState?
    var xtreamTestAccount: XtreamAccountInfo?
    var isTestingXtream = false
    var xtreamTestCount = 0

    init(
        modelContext: ModelContext,
        keychain: KeychainService = .shared,
        plexClient: PlexAuthClient = PlexAuthClient(),
        jellyfinClient: JellyfinAuthClient = JellyfinAuthClient(),
        audiobookshelfClient: AudiobookshelfAuthClient = AudiobookshelfAuthClient(),
        xtreamAuthClient: XtreamAuthClient = XtreamAuthClient()
    ) {
        self.modelContext = modelContext
        self.keychain = keychain
        self.plexClient = plexClient
        self.jellyfinClient = jellyfinClient
        self.audiobookshelfClient = audiobookshelfClient
        self.xtreamAuthClient = xtreamAuthClient
    }

    // MARK: - Loading

    func loadServers() {
        do {
            let descriptor = FetchDescriptor<ServerConnection>(
                sortBy: [SortDescriptor(\.createdAt, order: .forward)]
            )
            servers = try modelContext.fetch(descriptor).map(\.snapshot)
        } catch {
            presentMessage("No se pudieron cargar los servidores guardados.")
        }
    }

    func setActive(_ server: ServerConnectionSnapshot) {
        do {
            let connections = try modelContext.fetch(FetchDescriptor<ServerConnection>())
            for connection in connections {
                connection.isActive = connection.id == server.id
            }
            try modelContext.save()
            loadServers()
        } catch {
            presentMessage("No se pudo cambiar el servidor activo.")
        }
    }

    func renameServer(_ server: ServerConnectionSnapshot, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            let targetID = server.id
            let descriptor = FetchDescriptor<ServerConnection>(
                predicate: #Predicate { $0.id == targetID }
            )
            if let existing = try modelContext.fetch(descriptor).first {
                existing.name = trimmed
                try modelContext.save()
                loadServers()
            }
        } catch {
            presentMessage("No se pudo renombrar el servidor.")
        }
    }

    func deleteServer(_ server: ServerConnectionSnapshot) {
        do {
            let connections = try modelContext.fetch(FetchDescriptor<ServerConnection>())
            guard let connection = connections.first(where: { $0.id == server.id }) else {
                return
            }
            try? keychain.deleteToken(account: Self.tokenAccount(for: server.id))
            modelContext.delete(connection)
            try modelContext.save()
            activateFirstServerIfNeeded()
            loadServers()
            successCount += 1
        } catch {
            presentMessage("No se pudo eliminar el servidor.")
        }
    }

    // MARK: - Plex

    func beginPlexSignIn() {
        cancelPlexSignIn()
        clearError()
        isWorking = true

        plexPollingTask = Task { [weak self] in
            guard let self else { return }
            do {
                let pin = try await self.plexClient.requestPin()
                self.plexPin = pin
                // Build the official Plex direct OAuth authorization URL:
                // https://app.plex.tv/auth#?clientID=<clientIdentifier>&code=<pin.code>&context[device][product]=<productName>
                self.plexAuthURL = URL(string: "https://app.plex.tv/auth#?clientID=\(DeviceIdentity.clientIdentifier)&code=\(pin.code)&context%5Bdevice%5D%5Bproduct%5D=Lumen")
                self.isWorking = false
                try await self.waitForPlexAuthorization(pin: pin)
            } catch {
                self.isWorking = false
                if Task.isCancelled { return }
                self.presentError(error)
            }
        }
    }

    func cancelPlexSignIn() {
        plexPollingTask?.cancel()
        plexPollingTask = nil
        plexPin = nil
        isWorking = false
    }

    private func waitForPlexAuthorization(pin: PlexPin) async throws {
        let deadline = Date().addingTimeInterval(300)
        while Date() < deadline {
            try Task.checkCancellation()
            try await Task.sleep(for: .seconds(2))
            try Task.checkCancellation()

            let updated = try await plexClient.checkPin(id: pin.id)
            plexPin = updated

            if let token = updated.authToken, !token.isEmpty {
                try await finishPlexSignIn(accountToken: token)
                return
            }
        }
        throw PlexAuthError.timedOut
    }

    private func finishPlexSignIn(accountToken: String) async throws {
        let resources = try await plexClient.fetchResources(token: accountToken)
        let mediaServers = resources.filter {
            $0.isMediaServer && !($0.accessToken ?? "").isEmpty
        }

        var connected = 0
        for resource in mediaServers {
            guard let connectionURL = resource.bestConnection?.uri else { continue }
            try upsertConnection(
                kind: .plex,
                name: resource.name,
                baseURLString: connectionURL,
                username: nil,
                serverIdentifier: resource.clientIdentifier,
                token: resource.accessToken ?? accountToken
            )
            connected += 1
        }

        guard connected > 0 else {
            throw PlexAuthError.noServers
        }

        plexPin = nil
        isWorking = false
        successCount += 1
        loadServers()
    }

    // MARK: - Jellyfin

    func signInJellyfin(baseURL: String, username: String, password: String) async {
        guard !isWorking else { return }
        clearError()

        guard let url = ServerURL.normalized(baseURL) else {
            presentMessage("Introduce una URL válida, por ejemplo http://mi-servidor:8096.")
            return
        }
        let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUsername.isEmpty, !password.isEmpty else {
            presentMessage("Introduce tu usuario y contraseña de Jellyfin.")
            return
        }

        isWorking = true
        defer { isWorking = false }

        do {
            let result = try await jellyfinClient.signIn(
                baseURL: url,
                username: trimmedUsername,
                password: password
            )
            let info = try? await jellyfinClient.fetchServerInfo(baseURL: url)
            try persistJellyfinConnection(baseURL: url, result: result, info: info)
            successCount += 1
            loadServers()
        } catch {
            presentError(error)
        }
    }

    func beginJellyfinQuickConnect(baseURL: String) async {
        guard !isWorking else { return }
        clearError()

        guard let url = ServerURL.normalized(baseURL) else {
            presentMessage("Introduce una URL válida, por ejemplo http://mi-servidor:8096.")
            return
        }

        cancelJellyfinQuickConnect()
        isWorking = true

        do {
            let state = try await jellyfinClient.initiateQuickConnect(baseURL: url)
            jellyfinQuickConnect = state
            isWorking = false

            jellyfinPollingTask = Task { [weak self] in
                guard let self else { return }
                do {
                    try await self.waitForJellyfinQuickConnect(baseURL: url, secret: state.secret)
                } catch {
                    self.isWorking = false
                    if Task.isCancelled { return }
                    self.presentError(error)
                }
            }
        } catch {
            isWorking = false
            presentError(error)
        }
    }

    func cancelJellyfinQuickConnect() {
        jellyfinPollingTask?.cancel()
        jellyfinPollingTask = nil
        jellyfinQuickConnect = nil
        isWorking = false
    }

    func cancelPendingSignIns() {
        cancelPlexSignIn()
        cancelJellyfinQuickConnect()
    }

    private func waitForJellyfinQuickConnect(baseURL: URL, secret: String) async throws {
        let deadline = Date().addingTimeInterval(300)
        while Date() < deadline {
            try Task.checkCancellation()
            try await Task.sleep(for: .seconds(2))
            try Task.checkCancellation()

            let state = try await jellyfinClient.checkQuickConnect(baseURL: baseURL, secret: secret)
            jellyfinQuickConnect = state

            if state.isAuthenticated {
                let result = try await jellyfinClient.authenticateWithQuickConnect(
                    baseURL: baseURL,
                    secret: secret
                )
                let info = try? await jellyfinClient.fetchServerInfo(baseURL: baseURL)
                try persistJellyfinConnection(baseURL: baseURL, result: result, info: info)
                jellyfinQuickConnect = nil
                successCount += 1
                loadServers()
                return
            }
        }
        throw JellyfinAuthError.timedOut
    }

    private func persistJellyfinConnection(
        baseURL: URL,
        result: JellyfinAuthResult,
        info: JellyfinServerInfo?
    ) throws {
        let identifier = info?.id ?? result.serverId ?? ServerURL.displayName(for: baseURL)
        let name = info?.serverName ?? ServerURL.displayName(for: baseURL)
        try upsertConnection(
            kind: .jellyfin,
            name: name,
            baseURLString: baseURL.absoluteString,
            username: result.user.name,
            serverIdentifier: identifier,
            token: result.accessToken
        )
    }

    // MARK: - Audiobookshelf

    func signInAudiobookshelf(baseURL: String, username: String, password: String) async {
        guard !isWorking else { return }
        clearError()

        guard let url = ServerURL.normalized(baseURL) else {
            presentMessage("Introduce una URL válida, por ejemplo http://mi-servidor:13378.")
            return
        }
        let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUsername.isEmpty, !password.isEmpty else {
            presentMessage("Introduce tu usuario y contraseña de Audiobookshelf.")
            return
        }

        isWorking = true
        defer { isWorking = false }

        do {
            let response = try await audiobookshelfClient.login(
                baseURL: url,
                username: trimmedUsername,
                password: password
            )
            try upsertConnection(
                kind: .audiobookshelf,
                name: "Audiobookshelf · \(ServerURL.displayName(for: url))",
                baseURLString: url.absoluteString,
                username: response.user.username,
                serverIdentifier: ServerURL.displayName(for: url),
                token: response.user.token
            )
            successCount += 1
            loadServers()
        } catch {
            presentError(error)
        }
    }

    // MARK: - Seerr (Overseerr / Jellyseerr)

    var hasConnectedPlexAccount: Bool {
        servers.contains(where: { $0.kind == .plex && $0.isActive })
    }

    func signInSeerrLocal(baseURL: String, email: String, password: String, customName: String = "") async {
        guard !isWorking else { return }
        clearError()

        guard let url = ServerURL.normalized(baseURL) else {
            presentMessage("Introduce una URL válida de Seerr.")
            return
        }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            presentMessage("Introduce tu email y contraseña de Seerr.")
            return
        }

        isWorking = true
        defer { isWorking = false }

        do {
            let cookieToken = try await SeerrClient.signInLocal(baseURL: url, email: trimmedEmail, password: password)
            let trimmedName = customName.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = trimmedName.isEmpty ? "Seerr · \(ServerURL.displayName(for: url))" : trimmedName
            try upsertConnection(
                kind: .seerr,
                name: displayName,
                baseURLString: url.absoluteString,
                username: trimmedEmail,
                serverIdentifier: ServerURL.displayName(for: url),
                token: cookieToken
            )
            successCount += 1
            loadServers()
        } catch {
            presentError(error)
        }
    }

    func signInSeerrWithPlex(baseURL: String, customName: String = "") async {
        guard !isWorking else { return }
        clearError()

        guard let url = ServerURL.normalized(baseURL) else {
            presentMessage("Introduce una URL válida de Seerr.")
            return
        }
        guard let plexServer = servers.first(where: { $0.kind == .plex && $0.isActive }),
              let plexToken = try? keychain.token(for: plexServer.id.uuidString),
              !plexToken.isEmpty else {
            presentMessage("Conecta primero tu cuenta de Plex en Servidores para usar este método.")
            return
        }

        isWorking = true
        defer { isWorking = false }

        do {
            let cookieToken = try await SeerrClient.signInWithPlex(baseURL: url, plexToken: plexToken)
            let trimmedName = customName.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = trimmedName.isEmpty ? "Seerr · \(ServerURL.displayName(for: url))" : trimmedName
            try upsertConnection(
                kind: .seerr,
                name: displayName,
                baseURLString: url.absoluteString,
                username: "Plex",
                serverIdentifier: ServerURL.displayName(for: url),
                token: cookieToken
            )
            successCount += 1
            loadServers()
        } catch {
            presentError(error)
        }
    }

    func signInSeerr(baseURL: String, apiKey: String, customName: String = "") async {
        guard !isWorking else { return }
        clearError()

        guard let url = ServerURL.normalized(baseURL) else {
            presentMessage("Introduce una URL válida de Seerr.")
            return
        }
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            presentMessage("Introduce la API Key de Seerr.")
            return
        }

        isWorking = true
        defer { isWorking = false }

        do {
            let client = SeerrClient(baseURL: url, apiKey: trimmedKey)
            _ = try await client.testConnection()
            let trimmedName = customName.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = trimmedName.isEmpty
                ? "Seerr · \(ServerURL.displayName(for: url))"
                : trimmedName
            try upsertConnection(
                kind: .seerr,
                name: displayName,
                baseURLString: url.absoluteString,
                username: nil,
                serverIdentifier: ServerURL.displayName(for: url),
                token: trimmedKey
            )
            successCount += 1
            loadServers()
        } catch {
            presentError(error)
        }
    }

    // MARK: - Xtream Codes

    func testXtream(baseURL: String, username: String, password: String) async {
        guard !isTestingXtream else { return }
        clearError()
        xtreamTestAccount = nil

        guard let credentials = xtreamCredentials(
            baseURL: baseURL,
            username: username,
            password: password
        ) else {
            return
        }

        isTestingXtream = true
        defer { isTestingXtream = false }

        do {
            let result = try await xtreamAuthClient.authenticate(
                baseURL: credentials.url,
                username: credentials.username,
                password: credentials.password
            )
            xtreamTestAccount = result.account
            xtreamTestCount += 1
        } catch {
            presentError(error)
        }
    }

    func signInXtream(
        baseURL: String,
        username: String,
        password: String,
        customName: String = ""
    ) async {
        guard !isWorking else { return }
        clearError()

        guard let credentials = xtreamCredentials(
            baseURL: baseURL,
            username: username,
            password: password
        ) else {
            return
        }

        isWorking = true
        defer { isWorking = false }

        let trimmedName = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = trimmedName.isEmpty
            ? "Xtream · \(ServerURL.displayName(for: credentials.url))"
            : trimmedName

        do {
            let result = try await xtreamAuthClient.authenticate(
                baseURL: credentials.url,
                username: credentials.username,
                password: credentials.password
            )
            try upsertConnection(
                kind: .xtream,
                name: displayName,
                baseURLString: credentials.url.absoluteString,
                username: credentials.username,
                serverIdentifier: "xtream|\(ServerURL.displayName(for: credentials.url))|\(credentials.username)",
                token: credentials.password
            )
            xtreamTestAccount = result.account
            successCount += 1
            loadServers()
        } catch {
            presentError(error)
        }
    }

    private func xtreamCredentials(
        baseURL: String,
        username: String,
        password: String
    ) -> (url: URL, username: String, password: String)? {
        guard let url = ServerURL.normalized(baseURL) else {
            presentMessage("Introduce una URL válida, por ejemplo http://mi-proveedor.tv:8080.")
            return nil
        }
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !password.isEmpty else {
            presentMessage("Introduce tu usuario y contraseña de Xtream Codes.")
            return nil
        }
        return (url, trimmed, password)
    }

    // MARK: - Persistence

    private func upsertConnection(
        kind: ServerKind,
        name: String,
        baseURLString: String,
        username: String?,
        serverIdentifier: String,
        token: String
    ) throws {
        let connections = try modelContext.fetch(FetchDescriptor<ServerConnection>())
        let existing = connections.first {
            $0.kindRaw == kind.rawValue && $0.serverIdentifier == serverIdentifier
        }

        let connection: ServerConnection
        if let existing {
            existing.name = name
            existing.baseURLString = baseURLString
            existing.username = username
            existing.lastConnectedAt = .now
            connection = existing
        } else {
            let newConnection = ServerConnection(
                kind: kind,
                name: name,
                baseURLString: baseURLString,
                username: username,
                serverIdentifier: serverIdentifier,
                isActive: connections.isEmpty
            )
            modelContext.insert(newConnection)
            connection = newConnection
        }

        try keychain.saveToken(token, account: Self.tokenAccount(for: connection.id))
        try modelContext.save()
    }

    private func activateFirstServerIfNeeded() {
        do {
            let connections = try modelContext.fetch(FetchDescriptor<ServerConnection>())
            guard !connections.isEmpty else { return }
            guard !connections.contains(where: \.isActive) else { return }
            connections[0].isActive = true
            try modelContext.save()
        } catch {
            presentMessage("No se pudo actualizar el servidor activo.")
        }
    }

    nonisolated static func tokenAccount(for id: UUID) -> String {
        ServerSessionStore.tokenAccount(for: id)
    }

    // MARK: - Errors

    private func clearError() {
        errorMessage = nil
    }

    private func presentError(_ error: Error) {
        if error is CancellationError || Task.isCancelled { return }
        presentMessage(error.localizedDescription)
    }

    private func presentMessage(_ message: String) {
        errorMessage = message
        errorCount += 1
    }
}

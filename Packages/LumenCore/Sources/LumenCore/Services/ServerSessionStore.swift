import Foundation

/// Resolved, authenticated connection details for a saved server.
public struct ServerCredentials: Sendable, Hashable {
    public let server: ServerConnectionSnapshot
    public let baseURL: URL
    public let token: String
}

/// Centralizes Keychain token storage and URL resolution for all server features.
public struct ServerSessionStore: Sendable {
    private let keychain: KeychainService

    public init(keychain: KeychainService = .shared) {
        self.keychain = keychain
    }

    public static func tokenAccount(for serverID: UUID) -> String {
        "server.\(serverID.uuidString)"
    }

    public func token(for serverID: UUID) -> String? {
        try? keychain.token(for: Self.tokenAccount(for: serverID))
    }

    public func saveToken(_ token: String, for serverID: UUID) throws {
        try keychain.saveToken(token, account: Self.tokenAccount(for: serverID))
    }

    public func deleteToken(for serverID: UUID) throws {
        try keychain.deleteToken(account: Self.tokenAccount(for: serverID))
    }

    public func credentials(for server: ServerConnectionSnapshot) throws -> ServerCredentials {
        guard let baseURL = ServerURL.normalized(server.baseURLString) else {
            throw MediaClientError.invalidURL
        }
        guard let token = token(for: server.id), !token.isEmpty else {
            throw MediaClientError.missingToken
        }
        return ServerCredentials(server: server, baseURL: baseURL, token: token)
    }

    public func credentials(
        for serverID: UUID,
        in servers: [ServerConnectionSnapshot]
    ) throws -> ServerCredentials {
        guard let server = servers.first(where: { $0.id == serverID }) else {
            throw MediaClientError.missingToken
        }
        return try credentials(for: server)
    }
}

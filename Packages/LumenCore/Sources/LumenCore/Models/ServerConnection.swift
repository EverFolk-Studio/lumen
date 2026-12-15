import Foundation
import SwiftData

/// The kinds of media servers Lumen can connect to.
public enum ServerKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case plex
    case jellyfin
    case audiobookshelf
    case xtream
    case seerr

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .plex:
            return "Plex"
        case .jellyfin:
            return "Jellyfin"
        case .audiobookshelf:
            return "Audiobookshelf"
        case .xtream:
            return "Xtream Codes"
        case .seerr:
            return "Seerr"
        }
    }

    public var symbolName: String {
        switch self {
        case .plex:
            return "play.rectangle.on.rectangle"
        case .jellyfin:
            return "sparkles.tv"
        case .audiobookshelf:
            return "headphones"
        case .xtream:
            return "tv.and.mediabox"
        case .seerr:
            return "sparkles.rectangle.stack"
        }
    }

    public var summary: String {
        switch self {
        case .plex:
            return "Vincula tu cuenta y Lumen descubrirá tus servidores automáticamente."
        case .jellyfin:
            return "Conéctate con usuario y contraseña o con Quick Connect."
        case .audiobookshelf:
            return "Accede a tus audiolibros y podcasts con la URL de tu servidor."
        case .xtream:
            return "Conecta tu proveedor de TV con usuario, contraseña y guía EPG."
        case .seerr:
            return "Conecta Overseerr / Jellyseerr / Seerr para solicitar títulos que falten."
        }
    }
}

/// Persisted server connection. Tokens never live here; they are stored in the Keychain.
@Model
public final class ServerConnection {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var kindRaw: String
    public var baseURLString: String
    public var username: String?
    public var serverIdentifier: String
    public var isActive: Bool
    public var createdAt: Date
    public var lastConnectedAt: Date?

    public init(
        id: UUID = UUID(),
        kind: ServerKind,
        name: String,
        baseURLString: String,
        username: String? = nil,
        serverIdentifier: String,
        isActive: Bool = false,
        createdAt: Date = .now,
        lastConnectedAt: Date? = .now
    ) {
        self.id = id
        self.name = name
        self.kindRaw = kind.rawValue
        self.baseURLString = baseURLString
        self.username = username
        self.serverIdentifier = serverIdentifier
        self.isActive = isActive
        self.createdAt = createdAt
        self.lastConnectedAt = lastConnectedAt
    }

    public var kind: ServerKind {
        get { ServerKind(rawValue: kindRaw) ?? .plex }
        set { kindRaw = newValue.rawValue }
    }

    public var baseURL: URL? {
        URL(string: baseURLString)
    }

    public var snapshot: ServerConnectionSnapshot {
        ServerConnectionSnapshot(
            id: id,
            name: name,
            kind: kind,
            baseURLString: baseURLString,
            username: username,
            serverIdentifier: serverIdentifier,
            isActive: isActive,
            createdAt: createdAt,
            lastConnectedAt: lastConnectedAt
        )
    }
}

/// A `Sendable` value type safe to pass across concurrency boundaries.
public struct ServerConnectionSnapshot: Sendable, Identifiable, Hashable {
    public let id: UUID
    public let name: String
    public let kind: ServerKind
    public let baseURLString: String
    public let username: String?
    public let serverIdentifier: String
    public let isActive: Bool
    public let createdAt: Date
    public let lastConnectedAt: Date?

    public var hostDisplayName: String {
        guard let url = URL(string: baseURLString), let host = url.host else {
            return baseURLString
        }
        if let port = url.port {
            return "\(host):\(port)"
        }
        return host
    }

    /// Retrieves the authentication token from Keychain via `ServerSessionStore`.
    public var token: String? {
        ServerSessionStore().token(for: id)
    }

    public var baseURL: URL? {
        URL(string: baseURLString)
    }
}

extension ServerConnection {
    /// Finds the first active server connection matching the given ID and kind, with token from Keychain.
    public static func firstMatching(
        id: UUID,
        kind: ServerKind,
        modelContext: ModelContext
    ) async -> (baseURL: URL, token: String)? {
        let descriptor = FetchDescriptor<ServerConnection>(
            predicate: #Predicate { conn in
                conn.id == id && conn.kindRaw == kind.rawValue && conn.isActive
            }
        )
        guard let conn = try? modelContext.fetch(descriptor).first,
              let baseURL = conn.baseURL,
              let token = conn.snapshot.token else {
            return nil
        }
        return (baseURL, token)
    }
}

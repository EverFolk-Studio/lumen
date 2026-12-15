import Foundation

public enum PlexAuthError: LocalizedError, Sendable, Equatable {
    case invalidResponse
    case httpStatus(Int)
    case decodingFailed
    case noServers
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Plex devolvió una respuesta no válida."
        case .httpStatus(let code):
            return "Plex respondió con el código \(code). Inténtalo de nuevo."
        case .decodingFailed:
            return "No se pudo interpretar la respuesta de Plex."
        case .noServers:
            return "La cuenta de Plex no tiene servidores multimedia disponibles."
        case .timedOut:
            return "La vinculación con Plex ha caducado. Genera un código nuevo."
        }
    }
}

/// Plex PIN returned by `POST /api/v2/pins` and `GET /api/v2/pins/{id}`.
public struct PlexPin: Codable, Sendable, Equatable {
    public let id: Int
    public let code: String
    public let product: String?
    public let trusted: Bool?
    public let clientIdentifier: String?
    public let expiresIn: Int?
    public let createdAt: String?
    public let expiresAt: String?
    public let authToken: String?
}

/// One network endpoint advertised by a Plex resource.
public struct PlexConnection: Codable, Sendable, Equatable {
    public let protocolName: String?
    public let address: String
    public let port: Int
    public let uri: String
    public let local: Bool?
    public let relay: Bool?
    public let ipv6: Bool?

    public enum CodingKeys: String, CodingKey {
        case protocolName = "protocol"
        case address
        case port
        case uri
        case local
        case relay
        case ipv6 = "IPv6"
    }
}

/// A resource returned by `GET /api/v2/resources`.
public struct PlexResource: Codable, Sendable, Equatable, Identifiable {
    public let clientIdentifier: String
    public let name: String
    public let product: String?
    public let productVersion: String?
    public let platform: String?
    public let provides: String?
    public let accessToken: String?
    public let owned: Bool?
    public let connections: [PlexConnection]?

    public var id: String { clientIdentifier }

    public var isMediaServer: Bool {
        guard let provides else { return false }
        return provides
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .contains("server")
    }

    /// Prefers a local, non-relay connection for owned servers, and a remote direct HTTPS connection for shared servers.
    public var bestConnection: PlexConnection? {
        let isOwned = owned == true
        return (connections ?? []).min { lhs, rhs in
            Self.score(lhs, isOwned: isOwned) < Self.score(rhs, isOwned: isOwned)
        }
    }

    private static func score(_ connection: PlexConnection, isOwned: Bool) -> Int {
        var score = 0
        if isOwned {
            if connection.local != true { score += 4 }
        } else {
            // Shared servers' `local == true` addresses belong to the friend's LAN and are unreachable.
            if connection.local == true { score += 100 }
        }
        if connection.relay == true { score += 2 }
        if connection.protocolName?.lowercased() != "https" { score += 1 }
        return score
    }
}

/// Plex authentication and server discovery client.
public actor PlexAuthClient {
    private let session: URLSession
    private let clientIdentifier: String
    private let productName: String
    private let deviceName: String
    private let version: String

    public init(
        clientIdentifier: String = DeviceIdentity.clientIdentifier,
        productName: String = "Lumen",
        deviceName: String = "Lumen for iOS",
        version: String = "0.1.0",
        session: URLSession = .shared
    ) {
        self.clientIdentifier = clientIdentifier
        self.productName = productName
        self.deviceName = deviceName
        self.version = version
        self.session = session
    }

    /// Creates a strong PIN: `POST https://plex.tv/api/v2/pins?strong=true`.
    public func requestPin() async throws -> PlexPin {
        guard var components = URLComponents(string: "https://plex.tv/api/v2/pins") else {
            throw PlexAuthError.invalidResponse
        }
        components.queryItems = [URLQueryItem(name: "strong", value: "true")]
        guard let url = components.url else {
            throw PlexAuthError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        applyHeaders(to: &request)
        return try await send(request, as: PlexPin.self)
    }

    /// Checks a PIN: `GET https://plex.tv/api/v2/pins/{id}`.
    public func checkPin(id: Int) async throws -> PlexPin {
        guard let url = URL(string: "https://plex.tv/api/v2/pins/\(id)") else {
            throw PlexAuthError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyHeaders(to: &request)
        return try await send(request, as: PlexPin.self)
    }

    /// Lists account resources: `GET https://plex.tv/api/v2/resources?includeHttps=1&includeRelay=1`.
    public func fetchResources(token: String) async throws -> [PlexResource] {
        guard var components = URLComponents(string: "https://plex.tv/api/v2/resources") else {
            throw PlexAuthError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "includeHttps", value: "1"),
            URLQueryItem(name: "includeRelay", value: "1")
        ]
        guard let url = components.url else {
            throw PlexAuthError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyHeaders(to: &request)
        request.setValue(token, forHTTPHeaderField: "X-Plex-Token")
        return try await send(request, as: [PlexResource].self)
    }

    private func applyHeaders(to request: inout URLRequest) {
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(clientIdentifier, forHTTPHeaderField: "X-Plex-Client-Identifier")
        request.setValue(productName, forHTTPHeaderField: "X-Plex-Product")
        request.setValue(version, forHTTPHeaderField: "X-Plex-Version")
        request.setValue(deviceName, forHTTPHeaderField: "X-Plex-Device")
        request.setValue(deviceName, forHTTPHeaderField: "X-Plex-Device-Name")
        request.setValue("iOS", forHTTPHeaderField: "X-Plex-Platform")
        request.setValue(ProcessInfo.processInfo.operatingSystemVersionString, forHTTPHeaderField: "X-Plex-Platform-Version")
    }

    private func send<T: Decodable & Sendable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw PlexAuthError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw PlexAuthError.httpStatus(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw PlexAuthError.decodingFailed
        }
    }

    /// Builds the official Plex direct OAuth authorization URL from a PIN.
    /// - Parameter pin: The Plex PIN received from `requestPin()`.
    /// - Returns: A URL string `https://app.plex.tv/auth#?clientID=<clientIdentifier>&code=<pin.code>&context%5Bdevice%5D%5Bproduct%5D=<productName>`.
    public func authorizationURL(for pin: PlexPin) -> URL? {
        let string = "https://app.plex.tv/auth#?clientID=\(clientIdentifier)&code=\(pin.code)&context%5Bdevice%5D%5Bproduct%5D=\(productName)"
        return URL(string: string)
    }
}

// MARK: - URL Building Support

/// Configuration for Plex direct OAuth authorization URL construction.
public struct PlexAuthConfiguration: Sendable {
    /// The Plex client identifier used in the OAuth URL.
    public let clientIdentifier: String
    /// The Plex product name used in the OAuth URL.
    public let productName: String
    
    public init(clientIdentifier: String, productName: String) {
        self.clientIdentifier = clientIdentifier
        self.productName = productName
    }
}

/// Builds a Plex direct OAuth authorization URL from a PIN and configuration.
/// - Parameters:
///   - pin: The Plex PIN received from `requestPin()`.
///   - config: The authorization configuration containing client identifier and product name.
/// - Returns: A URL `https://app.plex.tv/auth#?clientID=<clientIdentifier>&code=<pin.code>&context%5Bdevice%5D%5Bproduct%5D=<productName>`.
public func buildPlexAuthorizationURL(for pin: PlexPin, with config: PlexAuthConfiguration) -> URL? {
    let string = "https://app.plex.tv/auth#?clientID=\(config.clientIdentifier)&code=\(pin.code)&context%5Bdevice%5D%5Bproduct%5D=\(config.productName)"
    return URL(string: string)
}

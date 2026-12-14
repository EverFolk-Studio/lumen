import Foundation

public enum JellyfinAuthError: LocalizedError, Sendable, Equatable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)
    case decodingFailed
    case timedOut
    case emptyCredentials

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "La URL de Jellyfin no es válida."
        case .invalidResponse:
            return "Jellyfin devolvió una respuesta no válida."
        case .httpStatus(let code):
            return "Jellyfin respondió con el código \(code)."
        case .decodingFailed:
            return "No se pudo interpretar la respuesta de Jellyfin."
        case .timedOut:
            return "Quick Connect ha caducado. Inicia el proceso de nuevo."
        case .emptyCredentials:
            return "Introduce tu usuario y contraseña de Jellyfin."
        }
    }
}

public struct JellyfinUser: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let serverId: String?

    public enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case serverId = "ServerId"
    }
}

public struct JellyfinAuthResult: Codable, Sendable, Equatable {
    public let user: JellyfinUser
    public let accessToken: String
    public let serverId: String?

    public enum CodingKeys: String, CodingKey {
        case user = "User"
        case accessToken = "AccessToken"
        case serverId = "ServerId"
    }
}

public struct JellyfinQuickConnectState: Codable, Sendable, Equatable {
    public let secret: String
    public let code: String?
    public let authenticated: Bool?

    public enum CodingKeys: String, CodingKey {
        case secret = "Secret"
        case code = "Code"
        case authenticated = "Authenticated"
    }

    public var isAuthenticated: Bool { authenticated ?? false }
}

public struct JellyfinServerInfo: Codable, Sendable, Equatable {
    public let serverName: String?
    public let id: String?
    public let version: String?

    public enum CodingKeys: String, CodingKey {
        case serverName = "ServerName"
        case id = "Id"
        case version = "Version"
    }
}

/// Jellyfin authentication client supporting credentials and Quick Connect.
public actor JellyfinAuthClient {
    private let session: URLSession
    private let deviceIdentifier: String
    private let clientName = "Lumen"
    private let deviceName = "Lumen for iOS"
    private let version = "0.1.0"

    public init(
        deviceIdentifier: String = DeviceIdentity.clientIdentifier,
        session: URLSession = .shared
    ) {
        self.deviceIdentifier = deviceIdentifier
        self.session = session
    }

    /// `POST /Users/AuthenticateByName`
    public func signIn(baseURL: URL, username: String, password: String) async throws -> JellyfinAuthResult {
        guard !username.isEmpty, !password.isEmpty else {
            throw JellyfinAuthError.emptyCredentials
        }
        guard let url = endpoint(baseURL, path: "Users/AuthenticateByName") else {
            throw JellyfinAuthError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyHeaders(to: &request)
        request.httpBody = try JSONEncoder().encode(JellyfinCredentials(username: username, password: password))

        return try await send(request, as: JellyfinAuthResult.self)
    }

    /// `POST /QuickConnect/Initiate`
    public func initiateQuickConnect(baseURL: URL) async throws -> JellyfinQuickConnectState {
        guard let url = endpoint(baseURL, path: "QuickConnect/Initiate") else {
            throw JellyfinAuthError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        applyHeaders(to: &request)
        return try await send(request, as: JellyfinQuickConnectState.self)
    }

    /// `GET /QuickConnect/Connect?secret=...`
    public func checkQuickConnect(baseURL: URL, secret: String) async throws -> JellyfinQuickConnectState {
        guard let url = endpoint(
            baseURL,
            path: "QuickConnect/Connect",
            queryItems: [URLQueryItem(name: "secret", value: secret)]
        ) else {
            throw JellyfinAuthError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyHeaders(to: &request)
        return try await send(request, as: JellyfinQuickConnectState.self)
    }

    /// `POST /Users/AuthenticateWithQuickConnect`
    public func authenticateWithQuickConnect(baseURL: URL, secret: String) async throws -> JellyfinAuthResult {
        guard let url = endpoint(baseURL, path: "Users/AuthenticateWithQuickConnect") else {
            throw JellyfinAuthError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyHeaders(to: &request)
        request.httpBody = try JSONEncoder().encode(JellyfinQuickConnectSecret(secret: secret))

        return try await send(request, as: JellyfinAuthResult.self)
    }

    /// `GET /System/Info/Public` — used for the friendly server name.
    public func fetchServerInfo(baseURL: URL) async throws -> JellyfinServerInfo {
        guard let url = endpoint(baseURL, path: "System/Info/Public") else {
            throw JellyfinAuthError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyHeaders(to: &request)
        return try await send(request, as: JellyfinServerInfo.self)
    }

    private func endpoint(
        _ baseURL: URL,
        path: String,
        queryItems: [URLQueryItem]? = nil
    ) -> URL? {
        var url = baseURL
        for component in path.split(separator: "/") {
            url.appendPathComponent(String(component))
        }
        guard let queryItems, !queryItems.isEmpty else {
            return url
        }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.queryItems = queryItems
        return components.url
    }

    private func applyHeaders(to request: inout URLRequest) {
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "MediaBrowser Client=\"\(clientName)\", Device=\"\(deviceName)\", DeviceId=\"\(deviceIdentifier)\", Version=\"\(version)\"",
            forHTTPHeaderField: "X-Emby-Authorization"
        )
    }

    private func send<T: Decodable & Sendable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw JellyfinAuthError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw JellyfinAuthError.httpStatus(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw JellyfinAuthError.decodingFailed
        }
    }
}

private struct JellyfinCredentials: Codable, Sendable {
    let username: String
    let password: String

    enum CodingKeys: String, CodingKey {
        case username = "Username"
        case password = "Pw"
    }
}

private struct JellyfinQuickConnectSecret: Codable, Sendable {
    let secret: String

    enum CodingKeys: String, CodingKey {
        case secret = "Secret"
    }
}

import Foundation

public enum XtreamAuthError: LocalizedError, Sendable, Equatable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)
    case decodingFailed
    case invalidCredentials
    case emptyCredentials

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "La URL de Xtream Codes no es válida."
        case .invalidResponse:
            return "Xtream Codes devolvió una respuesta no válida."
        case .httpStatus(let code):
            return "Xtream Codes respondió con el código \(code)."
        case .decodingFailed:
            return "No se pudo interpretar la respuesta de Xtream Codes."
        case .invalidCredentials:
            return "Usuario o contraseña de Xtream Codes no válidos."
        case .emptyCredentials:
            return "Introduce tu usuario y contraseña de Xtream Codes."
        }
    }
}

/// Xtream Codes authentication client (`player_api.php`).
public struct XtreamAuthClient: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func authenticate(baseURL: URL, username: String, password: String) async throws -> XtreamAuthResponse {
        guard !username.isEmpty, !password.isEmpty else {
            throw XtreamAuthError.emptyCredentials
        }
        guard let url = Self.playerAPIURL(baseURL: baseURL, username: username, password: password) else {
            throw XtreamAuthError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw XtreamAuthError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw XtreamAuthError.httpStatus(http.statusCode)
        }

        let result = try Self.decodeAuthResponse(from: data)
        guard result.account.isAuthenticated else {
            throw XtreamAuthError.invalidCredentials
        }
        return result
    }

    // MARK: - Fixture-friendly helpers

    public static func playerAPIURL(baseURL: URL, username: String, password: String) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path + "/player_api.php"
        components.queryItems = [
            URLQueryItem(name: "username", value: username),
            URLQueryItem(name: "password", value: password)
        ]
        return components.url
    }

    public static func decodeAuthResponse(from data: Data) throws -> XtreamAuthResponse {
        let envelope: Envelope
        do {
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        } catch {
            throw XtreamAuthError.decodingFailed
        }

        let account = XtreamAccountInfo(
            status: envelope.userInfo.status,
            expDate: envelope.userInfo.expDate,
            activeConnections: envelope.userInfo.activeConnections,
            maxConnections: envelope.userInfo.maxConnections,
            serverInfo: envelope.serverInfo,
            isAuthenticated: envelope.userInfo.isAuthenticated
        )
        return XtreamAuthResponse(account: account, serverInfo: envelope.serverInfo)
    }

    private struct Envelope: Decodable {
        let userInfo: XtreamAccountInfo
        let serverInfo: XtreamServerInfo?

        enum CodingKeys: String, CodingKey {
            case userInfo = "user_info"
            case serverInfo = "server_info"
        }
    }
}

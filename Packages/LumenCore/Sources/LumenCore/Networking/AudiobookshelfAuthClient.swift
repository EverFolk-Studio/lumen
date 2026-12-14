import Foundation

public enum AudiobookshelfAuthError: LocalizedError, Sendable, Equatable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)
    case decodingFailed
    case emptyCredentials

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "La URL de Audiobookshelf no es válida."
        case .invalidResponse:
            return "Audiobookshelf devolvió una respuesta no válida."
        case .httpStatus(let code):
            return "Audiobookshelf respondió con el código \(code). Revisa tus credenciales."
        case .decodingFailed:
            return "No se pudo interpretar la respuesta de Audiobookshelf."
        case .emptyCredentials:
            return "Introduce tu usuario y contraseña de Audiobookshelf."
        }
    }
}

public struct AudiobookshelfUser: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let username: String
    public let token: String
    public let type: String?
    public let isActive: Bool?
}

public struct AudiobookshelfLoginResponse: Codable, Sendable, Equatable {
    public let user: AudiobookshelfUser
}

/// Audiobookshelf authentication client.
public actor AudiobookshelfAuthClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// `POST /login` — returns the JWT stored in `user.token`.
    public func login(baseURL: URL, username: String, password: String) async throws -> AudiobookshelfLoginResponse {
        guard !username.isEmpty, !password.isEmpty else {
            throw AudiobookshelfAuthError.emptyCredentials
        }

        let url = baseURL.appendingPathComponent("login")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(AudiobookshelfCredentials(username: username, password: password))

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AudiobookshelfAuthError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AudiobookshelfAuthError.httpStatus(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(AudiobookshelfLoginResponse.self, from: data)
        } catch {
            throw AudiobookshelfAuthError.decodingFailed
        }
    }
}

private struct AudiobookshelfCredentials: Codable, Sendable {
    let username: String
    let password: String
}

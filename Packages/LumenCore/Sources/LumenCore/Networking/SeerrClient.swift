import Foundation

public enum SeerrError: LocalizedError, Sendable, Equatable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "La URL de Seerr no es válida."
        case .invalidResponse:
            return "Seerr devolvió una respuesta no válida."
        case .httpStatus(let code):
            if code == 401 || code == 403 {
                return "API Key de Seerr incorrecta o sin permisos."
            }
            return "Seerr respondió con el código \(code)."
        }
    }
}

public struct SeerrStatus: Codable, Sendable {
    public let version: String?
    public let commitTag: String?
}

public struct SeerrCreditItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let tmdbID: Int
    public let mediaType: String // "movie" | "tv"
    public let title: String
    public let year: Int?
    public let posterURL: URL?
    public let overview: String?
    public let rating: Double?
    /// Seerr status: 1 unknown, 2 pending, 3 processing, 4 partially available, 5 available.
    public var status: Int?

    public var isAvailable: Bool {
        status == 4 || status == 5
    }

    public var isRequested: Bool {
        status == 2 || status == 3
    }
}

/// Client for Jellyseerr / Overseerr / Seerr API (`/api/v1`).
public actor SeerrClient {
    private let baseURL: URL
    private let apiKey: String
    private let session: URLSession

    public init(baseURL: URL, apiKey: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.session = session
    }

    public func testConnection() async throws -> SeerrStatus {
        let data = try await send(path: "api/v1/status", method: "GET")
        return try JSONDecoder().decode(SeerrStatus.self, from: data)
    }

    public func searchPersonID(name: String) async throws -> Int? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let data = try await send(
            path: "api/v1/search",
            method: "GET",
            queryItems: [
                URLQueryItem(name: "query", value: trimmed),
                URLQueryItem(name: "page", value: "1")
            ]
        )
        let decoded = try JSONDecoder().decode(SeerrSearchResponse.self, from: data)
        return decoded.results?.first { $0.mediaType == "person" }?.id
    }

    public func fetchPersonCredits(tmdbPersonID: Int) async throws -> [SeerrCreditItem] {
        let data = try await send(
            path: "api/v1/person/\(tmdbPersonID)/combined_credits",
            method: "GET"
        )
        let decoded = try JSONDecoder().decode(SeerrCombinedCreditsResponse.self, from: data)
        var seen = Set<String>()
        var items: [SeerrCreditItem] = []

        for entry in decoded.cast ?? [] {
            guard let tmdbID = entry.id,
                  let mediaType = entry.mediaType,
                  mediaType == "movie" || mediaType == "tv" else {
                continue
            }
            let title = (entry.title ?? entry.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }

            let key = "\(mediaType)-\(tmdbID)"
            guard seen.insert(key).inserted else { continue }

            let dateString = entry.releaseDate ?? entry.firstAirDate
            let year = dateString.flatMap { str -> Int? in
                guard str.count >= 4 else { return nil }
                return Int(str.prefix(4))
            }
            let posterURL = entry.posterPath.flatMap { path in
                URL(string: "https://image.tmdb.org/t/p/w500\(path)")
            }

            items.append(
                SeerrCreditItem(
                    id: key,
                    tmdbID: tmdbID,
                    mediaType: mediaType,
                    title: title,
                    year: year,
                    posterURL: posterURL,
                    overview: entry.overview,
                    rating: entry.voteAverage,
                    status: entry.mediaInfo?.status
                )
            )
        }

        return items.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
    }

    public func requestMedia(tmdbID: Int, mediaType: String) async throws {
        let payload = SeerrRequestBody(mediaType: mediaType, mediaId: tmdbID)
        let body = try JSONEncoder().encode(payload)
        _ = try await send(path: "api/v1/request", method: "POST", body: body)
    }

    public static func signInLocal(
        baseURL: URL,
        email: String,
        password: String,
        session: URLSession = .shared
    ) async throws -> String {
        let body = try JSONEncoder().encode(SeerrLocalAuthBody(email: email, password: password))
        return try await authenticate(baseURL: baseURL, path: "api/v1/auth/local", body: body, session: session)
    }

    public static func signInWithPlex(
        baseURL: URL,
        plexToken: String,
        session: URLSession = .shared
    ) async throws -> String {
        let body = try JSONEncoder().encode(SeerrPlexAuthBody(authToken: plexToken))
        return try await authenticate(baseURL: baseURL, path: "api/v1/auth/plex", body: body, session: session)
    }

    private static func authenticate(
        baseURL: URL,
        path: String,
        body: Data,
        session: URLSession
    ) async throws -> String {
        guard let url = MediaRequest.url(baseURL: baseURL, path: path) else {
            throw SeerrError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SeerrError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SeerrError.httpStatus(http.statusCode)
        }

        let headers = http.allHeaderFields.reduce(into: [String: String]()) { dict, pair in
            if let k = pair.key as? String, let v = pair.value as? String {
                dict[k] = v
            }
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: headers, for: url)
        if let sid = cookies.first(where: { $0.name == "connect.sid" }) {
            return "cookie:connect.sid=\(sid.value)"
        }
        if let first = cookies.first {
            return "cookie:\(first.name)=\(first.value)"
        }
        throw SeerrError.invalidResponse
    }

    // MARK: - Networking

    private func send(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Data? = nil
    ) async throws -> Data {
        guard let url = MediaRequest.url(baseURL: baseURL, path: path, queryItems: queryItems) else {
            throw SeerrError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if apiKey.hasPrefix("cookie:") {
            let cookieValue = String(apiKey.dropFirst("cookie:".count))
            request.setValue(cookieValue, forHTTPHeaderField: "Cookie")
        } else {
            request.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SeerrError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SeerrError.httpStatus(http.statusCode)
        }
        return data
    }
}

// MARK: - DTOs

private struct SeerrRequestBody: Encodable {
    let mediaType: String
    let mediaId: Int
}

private struct SeerrLocalAuthBody: Encodable {
    let email: String
    let password: String
}

private struct SeerrPlexAuthBody: Encodable {
    let authToken: String
}

private struct SeerrSearchResponse: Decodable {
    let results: [SeerrSearchResult]?
}

private struct SeerrSearchResult: Decodable {
    let id: Int?
    let mediaType: String?
}

private struct SeerrCombinedCreditsResponse: Decodable {
    let cast: [SeerrCreditDTO]?
}

private struct SeerrCreditDTO: Decodable {
    let id: Int?
    let mediaType: String?
    let title: String?
    let name: String?
    let posterPath: String?
    let overview: String?
    let releaseDate: String?
    let firstAirDate: String?
    let voteAverage: Double?
    let mediaInfo: SeerrMediaInfoDTO?
}

private struct SeerrMediaInfoDTO: Decodable {
    let status: Int?
}

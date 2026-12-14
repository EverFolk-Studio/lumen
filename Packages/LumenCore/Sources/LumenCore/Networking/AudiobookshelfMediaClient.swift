import Foundation

// MARK: - DTOs

public struct AudiobookshelfLibrariesResponse: Codable, Sendable {
    public let libraries: [AudiobookshelfLibrary]
}

public struct AudiobookshelfLibrary: Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let mediaType: String?

    public var kind: MediaKind {
        mediaType?.lowercased() == "podcast" ? .podcast : .audiobook
    }
}

public struct AudiobookshelfAuthor: Codable, Hashable, Sendable {
    public let name: String?
}

public struct AudiobookshelfMetadata: Codable, Hashable, Sendable {
    public let title: String?
    public let subtitle: String?
    public let authorName: String?
    public let narratorName: String?
    public let description: String?
    public let publishedYear: String?
    public let genres: [String]?
    public let authors: [AudiobookshelfAuthor]?
    public let narrators: [String]?
}

public struct AudiobookshelfBook: Codable, Hashable, Sendable {
    public let id: String?
    public let title: String?
    public let metadata: AudiobookshelfMetadata?
    public let duration: Double?
    public let coverPath: String?
}

public struct AudiobookshelfProgress: Codable, Hashable, Sendable {
    public let duration: Double?
    public let currentTime: Double?
    public let progress: Double?
    public let isFinished: Bool?
    public let lastUpdate: Int64?
    public let startedAt: Int64?
    public let finishedAt: Int64?
}

public struct AudiobookshelfLibraryItem: Codable, Hashable, Sendable {
    public let id: String
    public let libraryId: String?
    public let mediaType: String?
    public let media: AudiobookshelfBook?
    public let userMediaProgress: AudiobookshelfProgress?
    public let progress: AudiobookshelfProgress?
    public let addedAt: Int64?
    public let updatedAt: Int64?

    public var effectiveProgress: AudiobookshelfProgress? {
        userMediaProgress ?? progress
    }
}

public struct AudiobookshelfItemsInProgressResponse: Codable, Sendable {
    public let libraryItems: [AudiobookshelfLibraryItem]?
}

public struct AudiobookshelfLibraryItemsResponse: Codable, Sendable {
    public let results: [AudiobookshelfLibraryItem]?
}

public struct AudiobookshelfSearchResult: Codable, Sendable {
    public let libraryItem: AudiobookshelfLibraryItem?
}

public struct AudiobookshelfSearchResponse: Codable, Sendable {
    public let book: [AudiobookshelfSearchResult]?
    public let podcast: [AudiobookshelfSearchResult]?
}

// MARK: - Client

/// Read-only Audiobookshelf client for libraries, progress and cover art.
public struct AudiobookshelfMediaClient: Sendable {
    public let baseURL: URL
    public let token: String
    public let serverID: UUID
    public let serverName: String
    private let session: URLSession

    public init(
        baseURL: URL,
        token: String,
        serverID: UUID,
        serverName: String,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.token = token
        self.serverID = serverID
        self.serverName = serverName
        self.session = session
    }

    // MARK: Reads

    public func fetchLibraryDescriptors() async throws -> [AudiobookshelfLibrary] {
        let data = try await get("api/libraries")
        return try Self.decodeLibraries(from: data)
    }

    public func fetchLibraries() async throws -> [MediaLibrary] {
        Self.libraries(
            from: try await fetchLibraryDescriptors(),
            serverID: serverID,
            serverName: serverName
        )
    }

    public func fetchItemsInProgress() async throws -> [AudiobookItem] {
        let data = try await get("api/me/items-in-progress")
        return Self.audiobooks(
            from: try Self.decodeItemsInProgress(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func fetchLibraryItems(libraryID: String) async throws -> [AudiobookItem] {
        let data = try await get(
            "api/libraries/\(libraryID)/items",
            queryItems: [
                URLQueryItem(name: "limit", value: "500"),
                URLQueryItem(name: "sort", value: "addedAt"),
                URLQueryItem(name: "desc", value: "1")
            ]
        )
        return Self.audiobooks(
            from: try Self.decodeLibraryItems(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func search(libraryID: String, query: String) async throws -> [AudiobookItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let data = try await get(
            "api/libraries/\(libraryID)/search",
            queryItems: [URLQueryItem(name: "q", value: trimmed)]
        )
        return Self.audiobooks(
            from: try Self.decodeSearch(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    // MARK: Requests

    private func get(_ path: String, queryItems: [URLQueryItem] = []) async throws -> Data {
        guard let url = MediaRequest.url(baseURL: baseURL, path: path, queryItems: queryItems) else {
            throw MediaClientError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw MediaClientError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw MediaClientError.httpStatus(http.statusCode)
        }
        return data
    }

    // MARK: Fixture-friendly decoding

    public static func decodeLibraries(from data: Data) throws -> [AudiobookshelfLibrary] {
        try MediaJSON.decode(AudiobookshelfLibrariesResponse.self, from: data).libraries
    }

    public static func decodeItemsInProgress(from data: Data) throws -> [AudiobookshelfLibraryItem] {
        try MediaJSON.decode(AudiobookshelfItemsInProgressResponse.self, from: data).libraryItems ?? []
    }

    public static func decodeLibraryItems(from data: Data) throws -> [AudiobookshelfLibraryItem] {
        try MediaJSON.decode(AudiobookshelfLibraryItemsResponse.self, from: data).results ?? []
    }

    public static func decodeSearch(from data: Data) throws -> [AudiobookshelfLibraryItem] {
        let response = try MediaJSON.decode(AudiobookshelfSearchResponse.self, from: data)
        let results = (response.book ?? []) + (response.podcast ?? [])
        return results.compactMap(\.libraryItem)
    }

    // MARK: Mapping

    public static func libraries(
        from libraries: [AudiobookshelfLibrary],
        serverID: UUID,
        serverName: String
    ) -> [MediaLibrary] {
        libraries.map { library in
            MediaLibrary(
                id: library.id,
                serverID: serverID,
                serverName: serverName,
                serverKind: .audiobookshelf,
                title: library.name,
                kind: library.kind
            )
        }
    }

    public static func audiobooks(
        from items: [AudiobookshelfLibraryItem],
        serverID: UUID,
        serverName: String,
        baseURL: URL,
        token: String
    ) -> [AudiobookItem] {
        items.compactMap { item in
            guard let book = item.media else { return nil }
            let title = book.metadata?.title ?? book.title ?? ""
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

            let progress = item.effectiveProgress
            let author = book.metadata?.authorName
                ?? book.metadata?.authors?.compactMap(\.name).joined(separator: ", ")
            let narrator = book.metadata?.narratorName
                ?? book.metadata?.narrators?.joined(separator: ", ")
            let duration = book.duration ?? progress?.duration ?? 0
            let currentTime = progress?.currentTime ?? 0

            return AudiobookItem(
                id: item.id,
                serverID: serverID,
                serverName: serverName,
                libraryID: item.libraryId ?? "",
                title: title,
                author: author?.isEmpty == true ? nil : author,
                narrator: narrator?.isEmpty == true ? nil : narrator,
                overview: book.metadata?.description,
                coverURL: coverURL(
                    itemID: item.id,
                    baseURL: baseURL,
                    token: token
                ),
                durationSeconds: duration,
                currentTimeSeconds: currentTime,
                isFinished: progress?.isFinished ?? false,
                lastUpdatedAt: ServerDateParser.date(fromEpochMilliseconds: progress?.lastUpdate)
            )
        }
    }

    public static func coverURL(itemID: String, baseURL: URL, token: String) -> URL? {
        MediaRequest.url(
            baseURL: baseURL,
            path: "api/items/\(itemID)/cover",
            queryItems: [URLQueryItem(name: "token", value: token)]
        )
    }
}

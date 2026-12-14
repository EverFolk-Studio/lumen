import Foundation

// MARK: - DTOs

public struct JellyfinProviderIDs: Codable, Hashable, Sendable {
    public let tmdb: String?
    public let imdb: String?
    public let tvdb: String?

    public enum CodingKeys: String, CodingKey {
        case tmdb = "Tmdb"
        case imdb = "Imdb"
        case tvdb = "Tvdb"
    }
}

public struct JellyfinImageTags: Codable, Hashable, Sendable {
    public let primary: String?

    public enum CodingKeys: String, CodingKey {
        case primary = "Primary"
    }
}

public struct JellyfinUserData: Codable, Hashable, Sendable {
    public let playbackPositionTicks: Int64?
    public let played: Bool?
    public let lastPlayedDate: String?

    public enum CodingKeys: String, CodingKey {
        case playbackPositionTicks = "PlaybackPositionTicks"
        case played = "Played"
        case lastPlayedDate = "LastPlayedDate"
    }
}

public struct JellyfinMediaStream: Codable, Hashable, Sendable {
    public let type: String?
    public let codec: String?
    public let height: Int?
    public let channels: Int?
    public let videoRange: String?

    public enum CodingKeys: String, CodingKey {
        case type = "Type"
        case codec = "Codec"
        case height = "Height"
        case channels = "Channels"
        case videoRange = "VideoRange"
    }
}

public struct JellyfinMediaSource: Codable, Hashable, Sendable {
    public let mediaStreams: [JellyfinMediaStream]?

    public enum CodingKeys: String, CodingKey {
        case mediaStreams = "MediaStreams"
    }
}

public struct JellyfinItem: Codable, Sendable {
    public let id: String
    public let name: String?
    public let originalTitle: String?
    public let overview: String?
    public let taglines: [String]?
    public let productionYear: Int?
    public let communityRating: Double?
    public let runTimeTicks: Int64?
    public let type: String?
    public let genres: [String]?
    public let imageTags: JellyfinImageTags?
    public let backdropImageTags: [String]?
    public let providerIds: JellyfinProviderIDs?
    public let userData: JellyfinUserData?
    public let mediaSources: [JellyfinMediaSource]?
    public let seriesName: String?
    public let indexNumber: Int?
    public let parentIndexNumber: Int?
    public let dateCreated: String?

    public enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case originalTitle = "OriginalTitle"
        case overview = "Overview"
        case taglines = "Taglines"
        case productionYear = "ProductionYear"
        case communityRating = "CommunityRating"
        case runTimeTicks = "RunTimeTicks"
        case type = "Type"
        case genres = "Genres"
        case imageTags = "ImageTags"
        case backdropImageTags = "BackdropImageTags"
        case providerIds = "ProviderIds"
        case userData = "UserData"
        case mediaSources = "MediaSources"
        case seriesName = "SeriesName"
        case indexNumber = "IndexNumber"
        case parentIndexNumber = "ParentIndexNumber"
        case dateCreated = "DateCreated"
    }

    public var kind: MediaKind? {
        switch type?.lowercased() {
        case "movie", "video": return .movie
        case "series": return .series
        case "episode": return .episode
        default: return nil
        }
    }

    public var durationSeconds: TimeInterval? {
        guard let runTimeTicks, runTimeTicks > 0 else { return nil }
        return TimeInterval(runTimeTicks) / 10_000_000
    }

    public var playbackPositionSeconds: TimeInterval? {
        guard let ticks = userData?.playbackPositionTicks, ticks > 0 else { return nil }
        return TimeInterval(ticks) / 10_000_000
    }

    public var title: String {
        let name = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard type?.lowercased() == "episode", let seriesName, !seriesName.isEmpty else {
            return name
        }
        return name.isEmpty ? seriesName : "\(seriesName) · \(name)"
    }
}

public struct JellyfinView: Codable, Sendable {
    public let id: String
    public let name: String?
    public let collectionType: String?

    public enum CodingKeys: String, CodingKey {
        case id = "Id"
        case name = "Name"
        case collectionType = "CollectionType"
    }
}

public struct JellyfinViewsResponse: Codable, Sendable {
    public let items: [JellyfinView]

    public enum CodingKeys: String, CodingKey {
        case items = "Items"
    }
}

public struct JellyfinItemsResponse: Codable, Sendable {
    public let items: [JellyfinItem]?

    public enum CodingKeys: String, CodingKey {
        case items = "Items"
    }
}

// MARK: - Client

/// Read-only Jellyfin client for views, resume, latest and search.
public struct JellyfinMediaClient: Sendable {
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

    public func resolveUserID(preferredUsername: String?) async throws -> String {
        if let data = try? await get("Users/Me"),
           let user = try? MediaJSON.decode(JellyfinUser.self, from: data) {
            return user.id
        }

        let data = try await get("Users")
        let users = try MediaJSON.decode([JellyfinUser].self, from: data)
        if let username = preferredUsername?.trimmingCharacters(in: .whitespacesAndNewlines),
           !username.isEmpty,
           let match = users.first(where: { $0.name.caseInsensitiveCompare(username) == .orderedSame }) {
            return match.id
        }
        if let first = users.first {
            return first.id
        }
        throw MediaClientError.missingUserIdentifier
    }

    public func fetchUserViews(userID: String) async throws -> [MediaLibrary] {
        let data = try await get("Users/\(userID)/Views")
        return Self.libraries(
            from: try Self.decodeViews(from: data),
            serverID: serverID,
            serverName: serverName
        )
    }

    public func fetchResume(userID: String) async throws -> [UnifiedMediaItem] {
        let data = try await get(
            "Users/\(userID)/Items/Resume",
            queryItems: [
                URLQueryItem(name: "limit", value: "24"),
                URLQueryItem(name: "mediaTypes", value: "Video"),
                URLQueryItem(name: "fields", value: Self.itemFields),
                URLQueryItem(name: "enableImageTypes", value: "Primary,Backdrop")
            ]
        )
        return Self.mediaItems(
            from: try Self.decodeItems(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func fetchLatest(userID: String) async throws -> [UnifiedMediaItem] {
        let data = try await get(
            "Users/\(userID)/Items/Latest",
            queryItems: [
                URLQueryItem(name: "limit", value: "24"),
                URLQueryItem(name: "includeItemTypes", value: "Movie,Series"),
                URLQueryItem(name: "fields", value: Self.itemFields),
                URLQueryItem(name: "enableImageTypes", value: "Primary,Backdrop")
            ]
        )
        return Self.mediaItems(
            from: try Self.decodeLatest(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func search(userID: String, query: String) async throws -> [UnifiedMediaItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let data = try await get(
            "Users/\(userID)/Items",
            queryItems: [
                URLQueryItem(name: "searchTerm", value: trimmed),
                URLQueryItem(name: "recursive", value: "true"),
                URLQueryItem(name: "includeItemTypes", value: "Movie,Series"),
                URLQueryItem(name: "limit", value: "40"),
                URLQueryItem(name: "fields", value: Self.itemFields),
                URLQueryItem(name: "enableImageTypes", value: "Primary,Backdrop")
            ]
        )
        return Self.mediaItems(
            from: try Self.decodeItems(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func fetchLibraryItems(userID: String, libraryID: String) async throws -> [UnifiedMediaItem] {
        let data = try await get(
            "Users/\(userID)/Items",
            queryItems: [
                URLQueryItem(name: "parentId", value: libraryID),
                URLQueryItem(name: "recursive", value: "true"),
                URLQueryItem(name: "includeItemTypes", value: "Movie,Series"),
                URLQueryItem(name: "limit", value: "500"),
                URLQueryItem(name: "sortBy", value: "DateCreated"),
                URLQueryItem(name: "sortOrder", value: "Descending"),
                URLQueryItem(name: "fields", value: Self.itemFields),
                URLQueryItem(name: "enableImageTypes", value: "Primary,Backdrop")
            ]
        )
        return Self.mediaItems(
            from: try Self.decodeItems(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    private static let itemFields = "Overview,Genres,ProviderIds,MediaSources,Taglines,DateCreated"

    // MARK: Requests

    private func get(_ path: String, queryItems: [URLQueryItem] = []) async throws -> Data {
        guard let url = MediaRequest.url(baseURL: baseURL, path: path, queryItems: queryItems) else {
            throw MediaClientError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(token, forHTTPHeaderField: "X-Emby-Token")
        request.setValue(
            "MediaBrowser Client=\"Lumen\", Device=\"Lumen for iOS\", DeviceId=\"\(DeviceIdentity.clientIdentifier)\", Version=\"0.1.0\", Token=\"\(token)\"",
            forHTTPHeaderField: "X-Emby-Authorization"
        )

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

    public static func decodeViews(from data: Data) throws -> [JellyfinView] {
        try MediaJSON.decode(JellyfinViewsResponse.self, from: data).items
    }

    public static func decodeItems(from data: Data) throws -> [JellyfinItem] {
        try MediaJSON.decode(JellyfinItemsResponse.self, from: data).items ?? []
    }

    public static func decodeLatest(from data: Data) throws -> [JellyfinItem] {
        try MediaJSON.decode([JellyfinItem].self, from: data)
    }

    // MARK: Mapping

    public static func libraries(
        from views: [JellyfinView],
        serverID: UUID,
        serverName: String
    ) -> [MediaLibrary] {
        views.compactMap { view in
            let kind: MediaKind?
            switch view.collectionType?.lowercased() {
            case "movies": kind = .movie
            case "tvshows": kind = .series
            case "books", "audiobooks": kind = .audiobook
            default: kind = nil
            }
            guard let kind, let name = view.name else { return nil }
            return MediaLibrary(
                id: view.id,
                serverID: serverID,
                serverName: serverName,
                serverKind: .jellyfin,
                title: name,
                kind: kind
            )
        }
    }

    public static func mediaItems(
        from items: [JellyfinItem],
        serverID: UUID,
        serverName: String,
        baseURL: URL,
        token: String
    ) -> [UnifiedMediaItem] {
        items.compactMap { item in
            guard let kind = item.kind else { return nil }
            let title = item.title
            guard !title.isEmpty else { return nil }

            let streamURL = MediaRequest.url(
                baseURL: baseURL,
                path: "Videos/\(item.id)/stream",
                queryItems: [
                    URLQueryItem(name: "static", value: "true"),
                    URLQueryItem(name: "api_key", value: token)
                ]
            )
            let source = sourceCopy(
                for: item,
                streamURL: streamURL,
                serverID: serverID,
                serverName: serverName,
                baseURL: baseURL,
                token: token
            )

            return UnifiedMediaItem(
                id: "jellyfin-\(serverID.uuidString)-\(item.id)",
                title: title,
                originalTitle: item.originalTitle,
                year: item.productionYear,
                kind: kind,
                overview: item.overview,
                tagline: item.taglines?.first,
                genres: item.genres ?? [],
                rating: item.communityRating,
                posterURL: posterURL(for: item, baseURL: baseURL, token: token),
                backdropURL: backdropURL(for: item, baseURL: baseURL, token: token),
                externalIDs: MediaExternalIDs(
                    tmdbID: item.providerIds?.tmdb,
                    imdbID: item.providerIds?.imdb,
                    tvdbID: item.providerIds?.tvdb
                ),
                durationSeconds: item.durationSeconds,
                playbackPositionSeconds: item.playbackPositionSeconds,
                lastPlayedAt: ServerDateParser.parseISO8601(item.userData?.lastPlayedDate),
                addedAt: ServerDateParser.parseISO8601(item.dateCreated),
                sources: [source]
            )
        }
    }

    public static func posterURL(for item: JellyfinItem, baseURL: URL, token: String) -> URL? {
        guard let tag = item.imageTags?.primary else { return nil }
        return MediaRequest.url(
            baseURL: baseURL,
            path: "Items/\(item.id)/Images/Primary",
            queryItems: [
                URLQueryItem(name: "maxWidth", value: "600"),
                URLQueryItem(name: "quality", value: "90"),
                URLQueryItem(name: "tag", value: tag),
                URLQueryItem(name: "api_key", value: token)
            ]
        )
    }

    public static func backdropURL(for item: JellyfinItem, baseURL: URL, token: String) -> URL? {
        guard let tag = item.backdropImageTags?.first else { return nil }
        return MediaRequest.url(
            baseURL: baseURL,
            path: "Items/\(item.id)/Images/Backdrop/0",
            queryItems: [
                URLQueryItem(name: "maxWidth", value: "1920"),
                URLQueryItem(name: "quality", value: "90"),
                URLQueryItem(name: "tag", value: tag),
                URLQueryItem(name: "api_key", value: token)
            ]
        )
    }

    private static func sourceCopy(
        for item: JellyfinItem,
        streamURL: URL?,
        serverID: UUID,
        serverName: String,
        baseURL: URL,
        token: String
    ) -> MediaSourceCopy {
        let streams = item.mediaSources?.first?.mediaStreams ?? []
        let video = streams.first { $0.type?.caseInsensitiveCompare("Video") == .orderedSame }
        let audio = streams.first { $0.type?.caseInsensitiveCompare("Audio") == .orderedSame }

        return MediaSourceCopy(
            id: "jellyfin-\(serverID.uuidString)-\(item.id)",
            serverID: serverID,
            serverName: serverName,
            serverKind: .jellyfin,
            itemID: item.id,
            streamURL: streamURL,
            resolutionLabel: MediaFormatting.resolution(fromHeight: video?.height),
            audioCodecLabel: MediaFormatting.audioCodec(audio?.codec, channels: audio?.channels),
            videoCodecLabel: MediaFormatting.videoCodec(video?.codec),
            isHDR: MediaFormatting.isHDR(video?.videoRange),
            durationSeconds: item.durationSeconds,
            playbackPositionSeconds: item.playbackPositionSeconds,
            serverBaseURL: baseURL,
            accessToken: token
        )
    }
}

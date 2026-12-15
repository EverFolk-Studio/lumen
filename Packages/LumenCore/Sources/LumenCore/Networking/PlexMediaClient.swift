import Foundation

// MARK: - DTOs

/// One section returned by `GET /library/sections`.
public struct PlexLibraryDirectory: Codable, Hashable, Sendable {
    public let key: String?
    public let title: String?
    public let type: String?

    public var mediaKind: MediaKind? {
        switch type?.lowercased() {
        case "movie": return .movie
        case "show": return .series
        default: return nil
        }
    }
}

/// Plex metadata entry used by hubs, recently added and search.
public struct PlexRoleTag: Codable, Sendable {
    public let id: Int?
    public let tag: String?
    public let role: String?
    public let thumb: String?
}

public struct PlexMediaMetadata: Codable, Sendable {
    public let ratingKey: String?
    public let key: String?
    public let guid: String?
    public let type: String?
    public let title: String?
    public let originalTitle: String?
    public let grandparentTitle: String?
    public let parentTitle: String?
    public let summary: String?
    public let tagline: String?
    public let contentRating: String?
    public let audienceRating: Double?
    public let year: Int?
    public let rating: Double?
    public let duration: Int?
    public let viewOffset: Int?
    public let lastViewedAt: Int?
    public let addedAt: Int?
    public let studio: String?
    public let thumb: String?
    public let art: String?
    public let guids: [PlexGuid]?
    public let media: [PlexMedia]?
    public let genres: [PlexTag]?
    public let roles: [PlexRoleTag]?

    public enum CodingKeys: String, CodingKey {
        case ratingKey, key, guid, type, title, originalTitle, summary, tagline
        case contentRating, audienceRating
        case grandparentTitle, parentTitle, year, rating, duration
        case viewOffset, lastViewedAt, addedAt, studio, thumb, art
        case guids = "Guid"
        case media = "Media"
        case genres = "Genre"
        case roles = "Role"
    }
}

public struct PlexGuid: Codable, Hashable, Sendable {
    public let id: String?
}

public struct PlexMedia: Codable, Hashable, Sendable {
    public let videoResolution: String?
    public let videoCodec: String?
    public let audioCodec: String?
    public let audioChannels: Int?
    public let videoDynamicRange: String?
    public let videoProfile: String?
    public let duration: Int?
    public let parts: [PlexPart]?

    public enum CodingKeys: String, CodingKey {
        case videoResolution, videoCodec, audioCodec, audioChannels
        case videoDynamicRange, videoProfile, duration
        case parts = "Part"
    }
}

public struct PlexPart: Codable, Hashable, Sendable {
    public let key: String?
    public let size: Int?
}

public struct PlexTag: Codable, Hashable, Sendable {
    public let tag: String?
}

public struct PlexSearchHub: Codable, Sendable {
    public let type: String?
    public let title: String?
    public let metadata: [PlexMediaMetadata]?

    public enum CodingKeys: String, CodingKey {
        case type, title
        case metadata = "Metadata"
    }
}

public struct PlexLibrarySectionsResponse: Codable, Sendable {
    public let mediaContainer: PlexLibrarySectionContainer

    public enum CodingKeys: String, CodingKey {
        case mediaContainer = "MediaContainer"
    }
}

public struct PlexLibrarySectionContainer: Codable, Sendable {
    public let directory: [PlexLibraryDirectory]?

    public enum CodingKeys: String, CodingKey {
        case directory = "Directory"
    }
}

public struct PlexMetadataResponse: Codable, Sendable {
    public let mediaContainer: PlexMetadataContainer

    public enum CodingKeys: String, CodingKey {
        case mediaContainer = "MediaContainer"
    }
}

public struct PlexMetadataContainer: Codable, Sendable {
    public let metadata: [PlexMediaMetadata]?
    public let hub: [PlexSearchHub]?

    public enum CodingKeys: String, CodingKey {
        case metadata = "Metadata"
        case hub = "Hub"
    }
}

// MARK: - Client

/// Read-only Plex client for libraries, hubs and authenticated media URLs.
public struct PlexMediaClient: Sendable {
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

    public func fetchLibraries() async throws -> [MediaLibrary] {
        let data = try await get("library/sections")
        return Self.libraries(
            from: try Self.decodeLibraries(from: data),
            serverID: serverID,
            serverName: serverName
        )
    }

    public func fetchContinueWatching() async throws -> [UnifiedMediaItem] {
        let data = try await get("hubs/continueWatching")
        return Self.mediaItems(
            from: try Self.decodeMediaItems(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func fetchRecentlyAdded() async throws -> [UnifiedMediaItem] {
        let data = try await get("library/recentlyAdded")
        return Self.mediaItems(
            from: try Self.decodeMediaItems(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func search(query: String) async throws -> [UnifiedMediaItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let data = try await get(
            "hubs/search",
            queryItems: [
                URLQueryItem(name: "query", value: trimmed),
                URLQueryItem(name: "limit", value: "40")
            ]
        )
        return Self.mediaItems(
            from: try Self.decodeMediaItems(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func fetchLibraryItems(sectionKey: String) async throws -> [UnifiedMediaItem] {
        let data = try await get(
            "library/sections/\(sectionKey)/all",
            queryItems: [URLQueryItem(name: "X-Plex-Container-Size", value: "500")]
        )
        return Self.mediaItems(
            from: try Self.decodeMediaItems(from: data),
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            token: token
        )
    }

    public func fetchItemDetail(ratingKey: String) async throws -> MediaDetailMetadata {
        let data = try await get(
            "library/metadata/\(ratingKey)",
            queryItems: [
                URLQueryItem(name: "X-Plex-Token", value: token)
            ]
        )

        let metadata = try MediaJSON.decode(PlexMetadataResponse.self, from: data).mediaContainer
        guard let entry = metadata.metadata?.first else {
            throw MediaClientError.invalidResponse
        }

        // Decode ratings: contentRating (e.g. "R"), rating (audience), audienceRating
        let contentRating = entry.contentRating
        let rating = entry.rating
        let audienceRating = entry.audienceRating
        let summary = entry.summary

        // Build technical details from Media[0].Part[0]
        let media = entry.media?.first
        let part = media?.parts?.first

        // Dimensions label (simplified)
        let dimensionsLabel: String? = nil

        // Bitrate from part size/duration estimation
        let bitrateMbps: Double?
        if let size = part?.size, let duration = entry.duration {
            let durationSeconds = TimeInterval(duration) / 1000
            bitrateMbps = Double(size) / durationSeconds / 1_000_000
        } else {
            bitrateMbps = nil
        }

        // Frame rate and codec are available through the detailed endpoint;
        // for now use item-level metadata values
        let frameRate: Double? = nil
        let videoCodec: String? = nil

        // Dynamic range label
        let dynamicRangeLabel: String? = nil

        // Audio and subtitle tracks - available through detailed endpoint
        let audioTracks: [String] = []
        let subtitleTracks: [String] = []

        let people: [MediaPerson] = (entry.roles ?? []).compactMap { role in
            guard let name = role.tag?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else {
                return nil
            }
            let imageURL: URL?
            if let thumb = role.thumb, !thumb.isEmpty {
                if thumb.hasPrefix("http://") || thumb.hasPrefix("https://") {
                    imageURL = URL(string: thumb)
                } else {
                    imageURL = Self.authenticatedURL(baseURL: baseURL, path: thumb, token: token)
                }
            } else {
                imageURL = nil
            }
            return MediaPerson(
                id: role.id.map(String.init) ?? name,
                name: name,
                role: role.role,
                imageURL: imageURL
            )
        }

        return MediaDetailMetadata(
            officialRating: contentRating,
            criticRating: rating,
            communityRating: audienceRating,
            fileSizeBytes: nil,
            dimensionsLabel: dimensionsLabel,
            bitrateMbps: bitrateMbps,
            frameRate: frameRate,
            dynamicRangeLabel: dynamicRangeLabel,
            videoCodec: videoCodec,
            audioTracks: audioTracks,
            subtitleTracks: subtitleTracks,
            people: people,
            overview: summary
        )
    }

    // MARK: Requests

    private func get(_ path: String, queryItems: [URLQueryItem] = []) async throws -> Data {
        let authItems = [URLQueryItem(name: "X-Plex-Token", value: token)]
        guard let url = MediaRequest.url(
            baseURL: baseURL,
            path: path,
            queryItems: queryItems + authItems
        ) else {
            throw MediaClientError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(token, forHTTPHeaderField: "X-Plex-Token")
        request.setValue(DeviceIdentity.clientIdentifier, forHTTPHeaderField: "X-Plex-Client-Identifier")
        request.setValue("Lumen", forHTTPHeaderField: "X-Plex-Product")
        request.setValue("0.1.0", forHTTPHeaderField: "X-Plex-Version")
        request.setValue("Lumen for iOS", forHTTPHeaderField: "X-Plex-Device")
        request.setValue("iOS", forHTTPHeaderField: "X-Plex-Platform")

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

    public static func decodeLibraries(from data: Data) throws -> [PlexLibraryDirectory] {
        let response = try MediaJSON.decode(PlexLibrarySectionsResponse.self, from: data)
        return response.mediaContainer.directory ?? []
    }

    public static func decodeMediaItems(from data: Data) throws -> [PlexMediaMetadata] {
        let container = try MediaJSON.decode(PlexMetadataResponse.self, from: data).mediaContainer
        var items = container.metadata ?? []
        if let hubs = container.hub {
            items.append(contentsOf: hubs.flatMap { $0.metadata ?? [] })
        }
        return items
    }

    // MARK: Mapping

    public static func libraries(
        from directories: [PlexLibraryDirectory],
        serverID: UUID,
        serverName: String
    ) -> [MediaLibrary] {
        directories.compactMap { directory in
            guard let key = directory.key,
                  let title = directory.title,
                  let kind = directory.mediaKind else {
                return nil
            }
            return MediaLibrary(
                id: key,
                serverID: serverID,
                serverName: serverName,
                serverKind: .plex,
                title: title,
                kind: kind
            )
        }
    }

    public static func mediaItems(
        from metadata: [PlexMediaMetadata],
        serverID: UUID,
        serverName: String,
        baseURL: URL,
        token: String
    ) -> [UnifiedMediaItem] {
        metadata.compactMap { entry in
            guard let ratingKey = entry.ratingKey,
                  let kind = mediaKind(forPlexType: entry.type) else {
                return nil
            }

            let title = displayTitle(for: entry)
            guard !title.isEmpty else { return nil }

            let durationSeconds = entry.duration.map { TimeInterval($0) / 1000 }
            let position = entry.viewOffset.map { TimeInterval($0) / 1000 }
            let source = sourceCopy(
                for: entry,
                ratingKey: ratingKey,
                serverID: serverID,
                serverName: serverName,
                baseURL: baseURL,
                token: token
            )

            return UnifiedMediaItem(
                id: "plex-\(serverID.uuidString)-\(ratingKey)",
                title: title,
                originalTitle: entry.originalTitle,
                year: entry.year,
                kind: kind,
                overview: entry.summary,
                tagline: entry.tagline,
                genres: entry.genres?.compactMap(\.tag) ?? [],
                rating: entry.rating,
                posterURL: authenticatedURL(baseURL: baseURL, path: entry.thumb, token: token),
                backdropURL: authenticatedURL(baseURL: baseURL, path: entry.art, token: token),
                externalIDs: externalIDs(for: entry),
                durationSeconds: durationSeconds,
                playbackPositionSeconds: position,
                lastPlayedAt: ServerDateParser.date(fromEpochSeconds: entry.lastViewedAt),
                addedAt: ServerDateParser.date(fromEpochSeconds: entry.addedAt),
                studio: entry.studio,
                sources: [source]
            )
        }
    }

    public static func mediaKind(forPlexType type: String?) -> MediaKind? {
        switch type?.lowercased() {
        case "movie": return .movie
        case "show": return .series
        case "episode": return .episode
        default: return nil
        }
    }

    public static func externalIDs(for entry: PlexMediaMetadata) -> MediaExternalIDs {
        var tmdb: String?
        var imdb: String?
        var tvdb: String?

        func consume(_ raw: String) {
            let value = raw.split(separator: "?", maxSplits: 1).first.map(String.init) ?? raw
            switch true {
            case value.hasPrefix("tmdb://"):
                tmdb = String(value.dropFirst("tmdb://".count))
            case value.hasPrefix("imdb://"):
                imdb = String(value.dropFirst("imdb://".count))
            case value.hasPrefix("tvdb://"):
                tvdb = String(value.dropFirst("tvdb://".count))
            case value.hasPrefix("com.plexapp.agents.imdb://"):
                imdb = String(value.dropFirst("com.plexapp.agents.imdb://".count))
            case value.hasPrefix("com.plexapp.agents.themoviedb://"):
                tmdb = String(value.dropFirst("com.plexapp.agents.themoviedb://".count))
            case value.hasPrefix("com.plexapp.agents.thetvdb://"):
                tvdb = String(value.dropFirst("com.plexapp.agents.thetvdb://".count))
            default:
                break
            }
        }

        entry.guids?.forEach { guid in
            if let id = guid.id { consume(id) }
        }
        if let legacy = entry.guid {
            consume(legacy)
        }

        return MediaExternalIDs(tmdbID: tmdb, imdbID: imdb, tvdbID: tvdb)
    }

    public static func authenticatedURL(baseURL: URL, path: String?, token: String) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            guard var components = URLComponents(string: path) else { return nil }
            var items = components.queryItems ?? []
            items.append(URLQueryItem(name: "X-Plex-Token", value: token))
            components.queryItems = items
            return components.url
        }
        return MediaRequest.url(
            baseURL: baseURL,
            path: path,
            queryItems: [URLQueryItem(name: "X-Plex-Token", value: token)]
        )
    }

    public static func streamURL(
        for entry: PlexMediaMetadata,
        baseURL: URL,
        token: String
    ) -> URL? {
        if let partKey = entry.media?.first?.parts?.first?.key {
            return authenticatedURL(baseURL: baseURL, path: partKey, token: token)
        }
        guard let ratingKey = entry.ratingKey else { return nil }
        return MediaRequest.url(
            baseURL: baseURL,
            path: "library/metadata/\(ratingKey)/file",
            queryItems: [URLQueryItem(name: "X-Plex-Token", value: token)]
        )
    }

    private static func displayTitle(for entry: PlexMediaMetadata) -> String {
        let title = entry.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard entry.type?.lowercased() == "episode", let series = entry.grandparentTitle else {
            return title
        }
        return title.isEmpty ? series : "\(series) · \(title)"
    }

    private static func sourceCopy(
        for entry: PlexMediaMetadata,
        ratingKey: String,
        serverID: UUID,
        serverName: String,
        baseURL: URL,
        token: String
    ) -> MediaSourceCopy {
        let media = entry.media?.first
        let hdrSource = media?.videoDynamicRange ?? media?.videoProfile
        let duration = entry.duration ?? media?.duration

        return MediaSourceCopy(
            id: "plex-\(serverID.uuidString)-\(ratingKey)",
            serverID: serverID,
            serverName: serverName,
            serverKind: .plex,
            itemID: ratingKey,
            streamURL: streamURL(for: entry, baseURL: baseURL, token: token),
            resolutionLabel: MediaFormatting.resolution(fromPlex: media?.videoResolution),
            audioCodecLabel: MediaFormatting.audioCodec(media?.audioCodec, channels: media?.audioChannels),
            videoCodecLabel: MediaFormatting.videoCodec(media?.videoCodec),
            isHDR: MediaFormatting.isHDR(hdrSource),
            durationSeconds: duration.map { TimeInterval($0) / 1000 },
            playbackPositionSeconds: entry.viewOffset.map { TimeInterval($0) / 1000 },
            serverBaseURL: baseURL,
            accessToken: token
        )
    }
}

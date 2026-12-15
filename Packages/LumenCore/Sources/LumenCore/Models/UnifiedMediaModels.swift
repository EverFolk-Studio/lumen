import Foundation

/// The kinds of media Lumen can display in the unified catalog.
public enum MediaKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case movie
    case series
    case episode
    case audiobook
    case podcast

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .movie: return "Película"
        case .series: return "Serie"
        case .episode: return "Episodio"
        case .audiobook: return "Audiolibro"
        case .podcast: return "Pódcast"
        }
    }

    public var pluralName: String {
        switch self {
        case .movie: return "Películas"
        case .series: return "Series"
        case .episode: return "Episodios"
        case .audiobook: return "Audiolibros"
        case .podcast: return "Pódcasts"
        }
    }

    public var symbolName: String {
        switch self {
        case .movie: return "film"
        case .series: return "tv"
        case .episode: return "rectangle.stack.badge.play"
        case .audiobook: return "headphones"
        case .podcast: return "dot.radiowaves.left.and.right"
        }
    }

    public var isVideo: Bool {
        self == .movie || self == .series || self == .episode
    }

    public var isAudio: Bool {
        self == .audiobook || self == .podcast
    }
}

/// External identifiers shared by Plex and Jellyfin.
public struct MediaExternalIDs: Codable, Hashable, Sendable {
    public let tmdbID: String?
    public let imdbID: String?
    public let tvdbID: String?

    public init(tmdbID: String? = nil, imdbID: String? = nil, tvdbID: String? = nil) {
        self.tmdbID = tmdbID
        self.imdbID = imdbID
        self.tvdbID = tvdbID
    }

    public var hasAnyID: Bool {
        [tmdbID, imdbID, tvdbID].contains { value in
            guard let value else { return false }
            return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}

/// One playable copy of a title on one connected server.
public struct MediaSourceCopy: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let serverID: UUID
    public let serverName: String
    public let serverKind: ServerKind
    public let itemID: String
    public let streamURL: URL?
    public let resolutionLabel: String?
    public let audioCodecLabel: String?
    public let videoCodecLabel: String?
    public let isHDR: Bool
    public let durationSeconds: TimeInterval?
    public let playbackPositionSeconds: TimeInterval?
    public let serverBaseURL: URL?
    public let accessToken: String?

    public init(
        id: String,
        serverID: UUID,
        serverName: String,
        serverKind: ServerKind,
        itemID: String,
        streamURL: URL? = nil,
        resolutionLabel: String? = nil,
        audioCodecLabel: String? = nil,
        videoCodecLabel: String? = nil,
        isHDR: Bool = false,
        durationSeconds: TimeInterval? = nil,
        playbackPositionSeconds: TimeInterval? = nil,
        serverBaseURL: URL? = nil,
        accessToken: String? = nil
    ) {
        self.id = id
        self.serverID = serverID
        self.serverName = serverName
        self.serverKind = serverKind
        self.itemID = itemID
        self.streamURL = streamURL
        self.resolutionLabel = resolutionLabel
        self.audioCodecLabel = audioCodecLabel
        self.videoCodecLabel = videoCodecLabel
        self.isHDR = isHDR
        self.durationSeconds = durationSeconds
        self.playbackPositionSeconds = playbackPositionSeconds
        self.serverBaseURL = serverBaseURL
        self.accessToken = accessToken
    }

    public var progressFraction: Double? {
        guard let durationSeconds, durationSeconds > 0,
              let playbackPositionSeconds, playbackPositionSeconds > 0 else {
            return nil
        }
        return min(max(playbackPositionSeconds / durationSeconds, 0), 1)
    }

    public var codecSummary: String? {
        let parts = [videoCodecLabel, audioCodecLabel].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(serverID, forKey: .serverID)
        try container.encode(serverName, forKey: .serverName)
        try container.encode(serverKind, forKey: .serverKind)
        try container.encode(itemID, forKey: .itemID)
        try container.encodeIfPresent(streamURL, forKey: .streamURL)
        try container.encodeIfPresent(resolutionLabel, forKey: .resolutionLabel)
        try container.encodeIfPresent(audioCodecLabel, forKey: .audioCodecLabel)
        try container.encodeIfPresent(videoCodecLabel, forKey: .videoCodecLabel)
        try container.encode(isHDR, forKey: .isHDR)
        try container.encodeIfPresent(durationSeconds, forKey: .durationSeconds)
        try container.encodeIfPresent(playbackPositionSeconds, forKey: .playbackPositionSeconds)
        try container.encodeIfPresent(serverBaseURL, forKey: .serverBaseURL)
        try container.encodeIfPresent(accessToken, forKey: .accessToken)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        serverID = try container.decode(UUID.self, forKey: .serverID)
        serverName = try container.decode(String.self, forKey: .serverName)
        serverKind = try container.decode(ServerKind.self, forKey: .serverKind)
        itemID = try container.decode(String.self, forKey: .itemID)
        streamURL = try container.decodeIfPresent(URL.self, forKey: .streamURL)
        resolutionLabel = try container.decodeIfPresent(String.self, forKey: .resolutionLabel)
        audioCodecLabel = try container.decodeIfPresent(String.self, forKey: .audioCodecLabel)
        videoCodecLabel = try container.decodeIfPresent(String.self, forKey: .videoCodecLabel)
        isHDR = try container.decode(Bool.self, forKey: .isHDR)
        durationSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .durationSeconds)
        playbackPositionSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .playbackPositionSeconds)
        serverBaseURL = try container.decodeIfPresent(URL.self, forKey: .serverBaseURL)
        accessToken = try container.decodeIfPresent(String.self, forKey: .accessToken)
    }

    private enum CodingKeys: String, CodingKey {
        case id, serverID, serverName, serverKind, itemID, streamURL, resolutionLabel
        case audioCodecLabel, videoCodecLabel, isHDR, durationSeconds, playbackPositionSeconds
        case serverBaseURL, accessToken
    }
}

/// A title unified across every connected server.
public struct UnifiedMediaItem: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let title: String
    public let originalTitle: String?
    public let year: Int?
    public let kind: MediaKind
    public let overview: String?
    public let tagline: String?
    public let genres: [String]
    public let rating: Double?
    public let posterURL: URL?
    public let backdropURL: URL?
    public let externalIDs: MediaExternalIDs
    public let durationSeconds: TimeInterval?
    public let playbackPositionSeconds: TimeInterval?
    public let lastPlayedAt: Date?
    public let addedAt: Date?
    public let studio: String?
    public let sources: [MediaSourceCopy]

    public init(
        id: String,
        title: String,
        originalTitle: String? = nil,
        year: Int? = nil,
        kind: MediaKind,
        overview: String? = nil,
        tagline: String? = nil,
        genres: [String] = [],
        rating: Double? = nil,
        posterURL: URL? = nil,
        backdropURL: URL? = nil,
        externalIDs: MediaExternalIDs = MediaExternalIDs(),
        durationSeconds: TimeInterval? = nil,
        playbackPositionSeconds: TimeInterval? = nil,
        lastPlayedAt: Date? = nil,
        addedAt: Date? = nil,
        studio: String? = nil,
        sources: [MediaSourceCopy] = []
    ) {
        self.id = id
        self.title = title
        self.originalTitle = originalTitle
        self.year = year
        self.kind = kind
        self.overview = overview
        self.tagline = tagline
        self.genres = genres
        self.rating = rating
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.externalIDs = externalIDs
        self.durationSeconds = durationSeconds
        self.playbackPositionSeconds = playbackPositionSeconds
        self.lastPlayedAt = lastPlayedAt
        self.addedAt = addedAt
        self.studio = studio
        self.sources = sources
    }

    public var progressFraction: Double? {
        guard let durationSeconds, durationSeconds > 0,
              let playbackPositionSeconds, playbackPositionSeconds > 0 else {
            return nil
        }
        return min(max(playbackPositionSeconds / durationSeconds, 0), 1)
    }

    public var isInProgress: Bool {
        if let progressFraction { return progressFraction > 0 && progressFraction < 0.98 }
        return false
    }

    public var sourceCount: Int { sources.count }

    public var serverKinds: [ServerKind] {
        var seen: Set<ServerKind> = []
        return sources.compactMap { source in
            seen.insert(source.serverKind).inserted ? source.serverKind : nil
        }
    }

    public var bestResolutionLabel: String? {
        sources.compactMap(\.resolutionLabel).first
    }

    public var hasHDR: Bool {
        sources.contains(where: \.isHDR)
    }

    public var durationLabel: String? {
        MediaFormat.duration(durationSeconds)
    }

    public var ratingLabel: String? {
        MediaFormat.rating(rating)
    }

    public var yearLabel: String? {
        year.map(String.init)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(originalTitle, forKey: .originalTitle)
        try container.encodeIfPresent(year, forKey: .year)
        try container.encode(kind, forKey: .kind)
        try container.encodeIfPresent(overview, forKey: .overview)
        try container.encodeIfPresent(tagline, forKey: .tagline)
        try container.encode(genres, forKey: .genres)
        try container.encodeIfPresent(rating, forKey: .rating)
        try container.encodeIfPresent(posterURL, forKey: .posterURL)
        try container.encodeIfPresent(backdropURL, forKey: .backdropURL)
        try container.encode(externalIDs, forKey: .externalIDs)
        try container.encodeIfPresent(durationSeconds, forKey: .durationSeconds)
        try container.encodeIfPresent(playbackPositionSeconds, forKey: .playbackPositionSeconds)
        try container.encodeIfPresent(lastPlayedAt, forKey: .lastPlayedAt)
        try container.encodeIfPresent(addedAt, forKey: .addedAt)
        try container.encode(sources, forKey: .sources)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        originalTitle = try container.decodeIfPresent(String.self, forKey: .originalTitle)
        year = try container.decodeIfPresent(Int.self, forKey: .year)
        kind = try container.decode(MediaKind.self, forKey: .kind)
        overview = try container.decodeIfPresent(String.self, forKey: .overview)
        tagline = try container.decodeIfPresent(String.self, forKey: .tagline)
        genres = try container.decode([String].self, forKey: .genres)
        rating = try container.decodeIfPresent(Double.self, forKey: .rating)
        posterURL = try container.decodeIfPresent(URL.self, forKey: .posterURL)
        backdropURL = try container.decodeIfPresent(URL.self, forKey: .backdropURL)
        externalIDs = try container.decode(MediaExternalIDs.self, forKey: .externalIDs)
        durationSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .durationSeconds)
        playbackPositionSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .playbackPositionSeconds)
        lastPlayedAt = try container.decodeIfPresent(Date.self, forKey: .lastPlayedAt)
        addedAt = try container.decodeIfPresent(Date.self, forKey: .addedAt)
        studio = try container.decodeIfPresent(String.self, forKey: .studio)
        sources = try container.decode([MediaSourceCopy].self, forKey: .sources)
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, originalTitle, year, kind, overview, tagline, genres, rating
        case posterURL, backdropURL, externalIDs, durationSeconds, playbackPositionSeconds
        case lastPlayedAt, addedAt, studio, sources
    }
}

/// A single audiobook (or podcast episode container) from Audiobookshelf.
public struct AudiobookItem: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let serverID: UUID
    public let serverName: String
    public let libraryID: String
    public let title: String
    public let author: String?
    public let narrator: String?
    public let overview: String?
    public let coverURL: URL?
    public let durationSeconds: TimeInterval
    public let currentTimeSeconds: TimeInterval
    public let isFinished: Bool
    public let lastUpdatedAt: Date?

    public init(
        id: String,
        serverID: UUID,
        serverName: String,
        libraryID: String,
        title: String,
        author: String? = nil,
        narrator: String? = nil,
        overview: String? = nil,
        coverURL: URL? = nil,
        durationSeconds: TimeInterval = 0,
        currentTimeSeconds: TimeInterval = 0,
        isFinished: Bool = false,
        lastUpdatedAt: Date? = nil
    ) {
        self.id = id
        self.serverID = serverID
        self.serverName = serverName
        self.libraryID = libraryID
        self.title = title
        self.author = author
        self.narrator = narrator
        self.overview = overview
        self.coverURL = coverURL
        self.durationSeconds = durationSeconds
        self.currentTimeSeconds = currentTimeSeconds
        self.isFinished = isFinished
        self.lastUpdatedAt = lastUpdatedAt
    }

    public var progressFraction: Double? {
        guard durationSeconds > 0, currentTimeSeconds > 0 else { return nil }
        return min(max(currentTimeSeconds / durationSeconds, 0), 1)
    }

    public var progressPercentLabel: String? {
        guard let progressFraction else { return nil }
        return "\(Int((progressFraction * 100).rounded())) %"
    }

    public var durationLabel: String? {
        MediaFormat.duration(durationSeconds)
    }

    public var remainingLabel: String? {
        guard durationSeconds > 0 else { return nil }
        return MediaFormat.duration(max(durationSeconds - currentTimeSeconds, 0))
    }

    public var authorOrNarratorLabel: String? {
        if let author, !author.isEmpty { return author }
        if let narrator, !narrator.isEmpty { return "Narrado por \(narrator)" }
        return nil
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(serverID, forKey: .serverID)
        try container.encode(serverName, forKey: .serverName)
        try container.encode(libraryID, forKey: .libraryID)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(author, forKey: .author)
        try container.encodeIfPresent(narrator, forKey: .narrator)
        try container.encodeIfPresent(overview, forKey: .overview)
        try container.encodeIfPresent(coverURL, forKey: .coverURL)
        try container.encode(durationSeconds, forKey: .durationSeconds)
        try container.encode(currentTimeSeconds, forKey: .currentTimeSeconds)
        try container.encode(isFinished, forKey: .isFinished)
        try container.encodeIfPresent(lastUpdatedAt, forKey: .lastUpdatedAt)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        serverID = try container.decode(UUID.self, forKey: .serverID)
        serverName = try container.decode(String.self, forKey: .serverName)
        libraryID = try container.decode(String.self, forKey: .libraryID)
        title = try container.decode(String.self, forKey: .title)
        author = try container.decodeIfPresent(String.self, forKey: .author)
        narrator = try container.decodeIfPresent(String.self, forKey: .narrator)
        overview = try container.decodeIfPresent(String.self, forKey: .overview)
        coverURL = try container.decodeIfPresent(URL.self, forKey: .coverURL)
        durationSeconds = try container.decode(TimeInterval.self, forKey: .durationSeconds)
        currentTimeSeconds = try container.decode(TimeInterval.self, forKey: .currentTimeSeconds)
        isFinished = try container.decode(Bool.self, forKey: .isFinished)
        lastUpdatedAt = try container.decodeIfPresent(Date.self, forKey: .lastUpdatedAt)
    }

    private enum CodingKeys: String, CodingKey {
        case id, serverID, serverName, libraryID, title, author, narrator, overview
        case coverURL, durationSeconds, currentTimeSeconds, isFinished, lastUpdatedAt
    }
}

/// A person involved with a media title (actor, director, etc.).
public struct MediaPerson: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let name: String
    public let role: String?
    public let imageURL: URL?

    public init(id: String, name: String, role: String? = nil, imageURL: URL? = nil) {
        self.id = id
        self.name = name
        self.role = role
        self.imageURL = imageURL
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        role = try container.decodeIfPresent(String.self, forKey: .role)
        imageURL = try container.decodeIfPresent(URL.self, forKey: .imageURL)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(role, forKey: .role)
        try container.encodeIfPresent(imageURL, forKey: .imageURL)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, role, imageURL
    }
}

/// One audio or subtitle stream for technical detail display.
public struct MediaStreamInfo: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let title: String
    public let language: String?
    public let codec: String?
    public let channelsLabel: String?
    public let bitrateKbps: Int?
    public let isDefault: Bool

    public init(
        id: String,
        title: String,
        language: String? = nil,
        codec: String? = nil,
        channelsLabel: String? = nil,
        bitrateKbps: Int? = nil,
        isDefault: Bool = false
    ) {
        self.id = id
        self.title = title
        self.language = language
        self.codec = codec
        self.channelsLabel = channelsLabel
        self.bitrateKbps = bitrateKbps
        self.isDefault = isDefault
    }
}

/// Detailed metadata for a media item detail view.
public struct MediaDetailMetadata: Codable, Equatable, Sendable {
    public var officialRating: String?
    public var criticRating: Double?
    public var communityRating: Double?
    public var fileSizeBytes: Int64?
    public var dimensionsLabel: String?
    public var bitrateMbps: Double?
    public var frameRate: Double?
    public var dynamicRangeLabel: String?
    public var videoCodec: String?
    public var audioTracks: [String]
    public var subtitleTracks: [String]
    public var audioStreams: [MediaStreamInfo]
    public var subtitleStreams: [MediaStreamInfo]
    public var people: [MediaPerson]
    public var overview: String?

    public init(
        officialRating: String? = nil,
        criticRating: Double? = nil,
        communityRating: Double? = nil,
        fileSizeBytes: Int64? = nil,
        dimensionsLabel: String? = nil,
        bitrateMbps: Double? = nil,
        frameRate: Double? = nil,
        dynamicRangeLabel: String? = nil,
        videoCodec: String? = nil,
        audioTracks: [String] = [],
        subtitleTracks: [String] = [],
        audioStreams: [MediaStreamInfo] = [],
        subtitleStreams: [MediaStreamInfo] = [],
        people: [MediaPerson] = [],
        overview: String? = nil
    ) {
        self.officialRating = officialRating
        self.criticRating = criticRating
        self.communityRating = communityRating
        self.fileSizeBytes = fileSizeBytes
        self.dimensionsLabel = dimensionsLabel
        self.bitrateMbps = bitrateMbps
        self.frameRate = frameRate
        self.dynamicRangeLabel = dynamicRangeLabel
        self.videoCodec = videoCodec
        self.audioTracks = audioTracks
        self.subtitleTracks = subtitleTracks
        self.audioStreams = audioStreams
        self.subtitleStreams = subtitleStreams
        self.people = people
        self.overview = overview
    }

    public static var empty: MediaDetailMetadata {
        MediaDetailMetadata()
    }
}

// MARK: - Codable conformance for MediaDetailMetadata

extension MediaDetailMetadata {
    public static func == (lhs: MediaDetailMetadata, rhs: MediaDetailMetadata) -> Bool {
        lhs.officialRating == rhs.officialRating
            && lhs.criticRating == rhs.criticRating
            && lhs.communityRating == rhs.communityRating
            && lhs.fileSizeBytes == rhs.fileSizeBytes
            && lhs.dimensionsLabel == rhs.dimensionsLabel
            && lhs.bitrateMbps == rhs.bitrateMbps
            && lhs.frameRate == rhs.frameRate
            && lhs.dynamicRangeLabel == rhs.dynamicRangeLabel
            && lhs.videoCodec == rhs.videoCodec
            && lhs.audioTracks == rhs.audioTracks
            && lhs.subtitleTracks == rhs.subtitleTracks
            && lhs.audioStreams == rhs.audioStreams
            && lhs.subtitleStreams == rhs.subtitleStreams
            && lhs.people == rhs.people
            && lhs.overview == rhs.overview
    }
}

/// One library exposed by a connected server.
public struct MediaLibrary: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let serverID: UUID
    public let serverName: String
    public let serverKind: ServerKind
    public let title: String
    public let kind: MediaKind

    public init(
        id: String,
        serverID: UUID,
        serverName: String,
        serverKind: ServerKind,
        title: String,
        kind: MediaKind
    ) {
        self.id = id
        self.serverID = serverID
        self.serverName = serverName
        self.serverKind = serverKind
        self.title = title
        self.kind = kind
    }

    public var subtitle: String {
        "\(serverKind.displayName) · \(kind.displayName)"
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(serverID, forKey: .serverID)
        try container.encode(serverName, forKey: .serverName)
        try container.encode(serverKind, forKey: .serverKind)
        try container.encode(title, forKey: .title)
        try container.encode(kind, forKey: .kind)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        serverID = try container.decode(UUID.self, forKey: .serverID)
        serverName = try container.decode(String.self, forKey: .serverName)
        serverKind = try container.decode(ServerKind.self, forKey: .serverKind)
        title = try container.decode(String.self, forKey: .title)
        kind = try container.decode(MediaKind.self, forKey: .kind)
    }

    private enum CodingKeys: String, CodingKey {
        case id, serverID, serverName, serverKind, title, kind
    }
}

// MARK: - Shared display formatting that stays `Sendable` (no formatter instances).

public enum MediaFormat {
    public static func duration(_ seconds: TimeInterval?) -> String? {
        guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
        let totalMinutes = Int((seconds / 60).rounded())
        guard totalMinutes > 0 else { return "< 1 min" }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes > 0 ? "\(hours) h \(minutes) min" : "\(hours) h"
        }
        return "\(minutes) min"
    }

    public static func rating(_ value: Double?) -> String? {
        guard let value, value > 0 else { return nil }
        return String(format: "%.1f", value)
    }

    public static func progress(_ value: Double?) -> String? {
        guard let value, value > 0 else { return nil }
        return "\(Int((value * 100).rounded())) %"
    }
}
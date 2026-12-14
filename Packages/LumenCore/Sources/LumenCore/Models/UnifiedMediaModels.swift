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
public struct MediaSourceCopy: Identifiable, Hashable, Sendable {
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
}

/// A title unified across every connected server.
public struct UnifiedMediaItem: Identifiable, Hashable, Sendable {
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
}

/// A single audiobook (or podcast episode container) from Audiobookshelf.
public struct AudiobookItem: Identifiable, Hashable, Sendable {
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
}

/// One library exposed by a connected server.
public struct MediaLibrary: Identifiable, Hashable, Sendable {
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
}

/// Shared display formatting that stays `Sendable` (no formatter instances).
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

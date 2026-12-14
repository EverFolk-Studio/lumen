import Foundation

// MARK: - Audiobook Track

/// A single audio file (track) within an Audiobookshelf library item.
public struct AudiobookTrack: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let duration: Double
    public let path: String
    public let mimeType: String
    public let size: Int64?
    public let bitrate: Int?
    public let sampleRate: Int?
    public let channels: Int?
    public let contentUrl: String

    /// Builds a fully authenticated stream URL for this track.
    /// - Parameters:
    ///   - baseURL: Server base URL (e.g., "https://abs.example.com").
    ///   - token: Bearer token for authentication.
    /// - Returns: Absolute URL with `token` query parameter appended.
    public func streamURL(baseURL: URL, token: String) -> URL? {
        var components = URLComponents(url: baseURL.appendingPathComponent(contentUrl), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "token", value: token)]
        return components?.url
    }
}

// MARK: - Audiobook Chapter

/// A chapter within an audiobook.
public struct AudiobookChapter: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let startSeconds: Double
    public let endSeconds: Double

    public enum CodingKeys: String, CodingKey {
        case id
        case title
        case startSeconds = "startOffset"
        case endSeconds = "endOffset"
    }

    public var duration: Double {
        endSeconds - startSeconds
    }
}

// MARK: - Audiobook Bookmark

/// A user-created bookmark at a specific timestamp within an audiobook.
public struct AudiobookBookmark: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let libraryItemID: String
    public let title: String
    public let timeSeconds: Double
    public let createdAt: Date

    public enum CodingKeys: String, CodingKey {
        case id
        case libraryItemID = "libraryItemId"
        case title
        case timeSeconds = "time"
        case createdAt
    }
}

// MARK: - Audiobook Playback Session

/// Full playback session data returned by `/api/items/{id}/play`.
public struct AudiobookPlaybackSession: Codable, Sendable {
    public let id: String
    public let libraryItemID: String
    public let audioTracks: [AudiobookTrack]
    public let chapters: [AudiobookChapter]
    public let currentTimeSeconds: Double
    public let durationSeconds: Double
    public let bookmarks: [AudiobookBookmark]
    public let mediaProgress: AudiobookMediaProgress?
    public let mediaMetadata: AudiobookMediaMetadata?

    public enum CodingKeys: String, CodingKey {
        case id
        case libraryItemID = "libraryItemId"
        case audioTracks
        case chapters
        case currentTimeSeconds = "currentTime"
        case durationSeconds = "duration"
        case bookmarks
        case mediaProgress
        case mediaMetadata
    }

    // MARK: - Helpers

    /// Total duration across all tracks (fallback to `durationSeconds` if tracks empty).
    public var totalDuration: Double {
        let tracksDuration = audioTracks.reduce(0) { $0 + $1.duration }
        return tracksDuration > 0 ? tracksDuration : durationSeconds
    }

    /// Maps a global book time (seconds from start of book) to a track index and local track time.
    /// - Returns: `(trackIndex, localTime)` or `nil` if out of bounds.
    public func mapGlobalTimeToTrack(_ globalTime: Double) -> (trackIndex: Int, localTime: Double)? {
        var accumulated: Double = 0
        for (index, track) in audioTracks.enumerated() {
            let trackEnd = accumulated + track.duration
            if globalTime < trackEnd || index == audioTracks.count - 1 {
                let localTime = max(0, min(track.duration, globalTime - accumulated))
                return (index, localTime)
            }
            accumulated = trackEnd
        }
        return nil
    }

    /// Maps a track index + local time back to global book time.
    public func mapTrackToGlobalTime(trackIndex: Int, localTime: Double) -> Double {
        guard trackIndex >= 0, trackIndex < audioTracks.count else { return 0 }
        let precedingDuration = audioTracks.prefix(trackIndex).reduce(0) { $0 + $1.duration }
        return precedingDuration + min(max(localTime, 0), audioTracks[trackIndex].duration)
    }

    /// Finds the current chapter for a given global time.
    public func chapter(at globalTime: Double) -> AudiobookChapter? {
        chapters.first { $0.startSeconds <= globalTime && globalTime < $0.endSeconds }
            ?? chapters.last { $0.startSeconds <= globalTime }
    }

    /// Finds the next chapter after a given global time.
    public func nextChapter(after globalTime: Double) -> AudiobookChapter? {
        chapters.first { $0.startSeconds > globalTime }
    }

    /// Finds the previous chapter before a given global time.
    public func previousChapter(before globalTime: Double) -> AudiobookChapter? {
        chapters.last { $0.endSeconds <= globalTime }
    }
}

// MARK: - Supporting DTOs

public struct AudiobookMediaProgress: Codable, Hashable, Sendable {
    public let currentTime: Double?
    public let duration: Double?
    public let progress: Double?
    public let isFinished: Bool?
    public let startedAt: Int64?
    public let finishedAt: Int64?
    public let lastUpdate: Int64?
}

public struct AudiobookMediaMetadata: Codable, Hashable, Sendable {
    public let title: String?
    public let authorName: String?
    public let narratorName: String?
    public let description: String?
    public let coverPath: String?
    public let duration: Double?
}

// MARK: - API Request/Response Bodies

public struct AudiobookshelfPlayRequest: Codable, Sendable {
    public let deviceInfo: DeviceInfo
    public let supportedMimeTypes: [String]

    public struct DeviceInfo: Codable, Sendable {
        public let clientName: String
        public let deviceId: String
    }

    public static func defaultRequest(deviceId: String) -> AudiobookshelfPlayRequest {
        AudiobookshelfPlayRequest(
            deviceInfo: DeviceInfo(clientName: "Lumen", deviceId: deviceId),
            supportedMimeTypes: ["audio/flac", "audio/mpeg", "audio/mp4", "audio/aac", "audio/ogg"]
        )
    }
}

public struct AudiobookshelfSyncProgressRequest: Codable, Sendable {
    public let currentTime: Double
    public let duration: Double
    public let timeListened: Double
    public let isFinished: Bool
}

public struct AudiobookshelfBookmarkRequest: Codable, Sendable {
    public let time: Double
    public let title: String?
}

// MARK: - Decoding Helpers (for Swift Testing)

extension AudiobookTrack {
    public static func decode(from data: Data) throws -> AudiobookTrack {
        try JSONDecoder.iso8601.decode(AudiobookTrack.self, from: data)
    }
}

extension AudiobookChapter {
    public static func decode(from data: Data) throws -> AudiobookChapter {
        try JSONDecoder.iso8601.decode(AudiobookChapter.self, from: data)
    }
}

extension AudiobookBookmark {
    public static func decode(from data: Data) throws -> AudiobookBookmark {
        try JSONDecoder.iso8601.decode(AudiobookBookmark.self, from: data)
    }
}

extension AudiobookPlaybackSession {
    public static func decode(from data: Data) throws -> AudiobookPlaybackSession {
        try JSONDecoder.iso8601.decode(AudiobookPlaybackSession.self, from: data)
    }
}

extension AudiobookshelfSyncProgressRequest {
    public static func encode(_ request: AudiobookshelfSyncProgressRequest) throws -> Data {
        try JSONEncoder.iso8601.encode(request)
    }
}

extension AudiobookshelfBookmarkRequest {
    public static func encode(_ request: AudiobookshelfBookmarkRequest) throws -> Data {
        try JSONEncoder.iso8601.encode(request)
    }
}

// MARK: - JSONDecoder/Encoder Extensions

extension JSONDecoder {
    public static let iso8601: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            let styles = [
                Date.ISO8601FormatStyle(includingFractionalSeconds: true),
                Date.ISO8601FormatStyle()
            ]
            for style in styles {
                if let date = try? style.parse(string) {
                    return date
                }
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO8601 date: \(string)"
            )
        }
        return decoder
    }()
}

extension JSONEncoder {
    public static let iso8601: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
}
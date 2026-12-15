import Foundation

/// Sendable client for Audiobookshelf playback operations: session start, progress sync, bookmarks, and stream URLs.
public struct AudiobookshelfPlaybackClient: Sendable {
    public let baseURL: URL
    public let token: String
    private let session: URLSession
    private let deviceId: String

    public init(
        baseURL: URL,
        token: String,
        deviceId: String,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.token = token
        self.deviceId = deviceId
        self.session = session
    }

    // MARK: - Playback Session

    /// Starts a playback session for an audiobook item.
    /// POST /api/items/{id}/play
    public func startPlaybackSession(itemID: String) async throws -> AudiobookPlaybackSession {
        let url = try requireURL("api/items/\(itemID)/play")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder.iso8601.encode(
            AudiobookshelfPlayRequest.defaultRequest(deviceId: deviceId)
        )

        let (data, response) = try await session.data(for: request)
        try validate(response)
        return try AudiobookPlaybackSession.decode(from: data)
    }

    /// Fetches detailed item information including chapters, tracks, and user bookmarks.
    /// GET /api/items/{id}?expanded=1
    public func fetchItemDetails(itemID: String) async throws -> AudiobookPlaybackSession {
        let url = try requireURL("api/items/\(itemID)", queryItems: [URLQueryItem(name: "expanded", value: "1")])
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        try validate(response)

        // Audiobookshelf /api/items/{id}?expanded=1 returns the item directly at root
        if let directItem = try? JSONDecoder.iso8601.decode(AudiobookshelfExpandedItem.self, from: data) {
            return try mapExpandedItemToSession(directItem)
        }
        let expandedItem = try JSONDecoder.iso8601.decode(AudiobookshelfExpandedItemResponse.self, from: data)
        return try mapExpandedItemToSession(expandedItem.item)
    }

    // MARK: - Progress Sync

    /// Syncs playback progress to the server.
    /// Primary: POST /api/session/{sessionID}/sync
    /// Fallback: PATCH /api/me/progress/{itemID}
    public func syncProgress(
        sessionID: String,
        itemID: String,
        currentTime: Double,
        duration: Double,
        timeListened: Double,
        isFinished: Bool
    ) async throws {
        // Try session-based sync first
        do {
            try await syncViaSession(
                sessionID: sessionID,
                currentTime: currentTime,
                duration: duration,
                timeListened: timeListened,
                isFinished: isFinished
            )
        } catch {
            // Fallback to user progress endpoint
            try await syncViaUserProgress(
                itemID: itemID,
                currentTime: currentTime,
                duration: duration,
                isFinished: isFinished
            )
        }
    }

    private func syncViaSession(
        sessionID: String,
        currentTime: Double,
        duration: Double,
        timeListened: Double,
        isFinished: Bool
    ) async throws {
        let url = try requireURL("api/session/\(sessionID)/sync")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder.iso8601.encode(
            AudiobookshelfSyncProgressRequest(
                currentTime: currentTime,
                duration: duration,
                timeListened: timeListened,
                isFinished: isFinished
            )
        )

        let (_, response) = try await session.data(for: request)
        try validate(response)
    }

    private func syncViaUserProgress(
        itemID: String,
        currentTime: Double,
        duration: Double,
        isFinished: Bool
    ) async throws {
        let url = try requireURL("api/me/progress/\(itemID)")
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let progressPayload = AudiobookshelfProgressPayload(
            currentTime: currentTime,
            duration: duration,
            progress: duration > 0 ? currentTime / duration : 0,
            isFinished: isFinished,
            lastUpdate: Int64(Date().timeIntervalSince1970 * 1000)
        )
        request.httpBody = try JSONEncoder.iso8601.encode(progressPayload)

        let (_, response) = try await session.data(for: request)
        try validate(response)
    }

    // MARK: - Bookmarks

    /// Creates a bookmark at the current playback position.
    /// POST /api/me/item/{itemID}/bookmark
    public func createBookmark(itemID: String, time: Double, title: String?) async throws -> AudiobookBookmark {
        let url = try requireURL("api/me/item/\(itemID)/bookmark")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder.iso8601.encode(
            AudiobookshelfBookmarkRequest(time: time, title: title)
        )

        let (data, response) = try await session.data(for: request)
        try validate(response)
        return try AudiobookBookmark.decode(from: data)
    }

    /// Deletes a bookmark at a specific time.
    /// DELETE /api/me/item/{itemID}/bookmark/{time}
    public func deleteBookmark(itemID: String, time: Double) async throws {
        let timeInt = Int(time.rounded())
        let url = try requireURL("api/me/item/\(itemID)/bookmark/\(timeInt)")
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (_, response) = try await session.data(for: request)
        try validate(response)
    }

    // MARK: - Stream URL Building

    /// Builds an authenticated stream URL for a track's contentUrl.
    /// Preserves existing query parameters and appends the token if missing.
    public func authenticatedStreamURL(for contentUrl: String) -> URL? {
        Self.buildStreamURL(baseURL: baseURL, contentUrl: contentUrl, token: token)
    }

    // MARK: - Private Helpers

    private func requireURL(_ path: String, queryItems: [URLQueryItem] = []) throws -> URL {
        guard let url = MediaRequest.url(baseURL: baseURL, path: path, queryItems: queryItems) else {
            throw MediaClientError.invalidURL
        }
        return url
    }

    private func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw MediaClientError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw MediaClientError.httpStatus(http.statusCode)
        }
    }

    // MARK: - Expanded Item Mapping

    private struct AudiobookshelfExpandedItemResponse: Codable, Sendable {
        let item: AudiobookshelfExpandedItem
    }

    private struct AudiobookshelfExpandedItem: Codable, Sendable {
        let id: String
        let libraryId: String
        let mediaType: String
        let media: AudiobookshelfExpandedMedia
        let userMediaProgress: AudiobookMediaProgress?
    }

    private struct AudiobookshelfExpandedMediaMetadata: Codable, Sendable {
        let title: String?
        let authorName: String?
        let narratorName: String?
        let description: String?
    }

    private struct AudiobookshelfExpandedMedia: Codable, Sendable {
        let metadata: AudiobookshelfExpandedMediaMetadata?
        let title: String?
        let authorName: String?
        let narratorName: String?
        let description: String?
        let coverPath: String?
        let duration: Double?
        let chapters: [AudiobookChapter]?
        let tracks: [AudiobookTrack]?
    }

    private func mapExpandedItemToSession(_ item: AudiobookshelfExpandedItem) throws -> AudiobookPlaybackSession {
        let tracks = item.media.tracks ?? []
        let chapters = item.media.chapters ?? []
        let progress = item.userMediaProgress
        let currentTime = progress?.currentTime ?? 0
        let duration = item.media.duration ?? progress?.duration ?? tracks.reduce(0) { $0 + $1.duration }

        // Build bookmarks from userMediaProgress if available (simplified)
        let bookmarks: [AudiobookBookmark] = []

        return AudiobookPlaybackSession(
            id: UUID().uuidString, // Local session ID; real one comes from /play endpoint
            libraryItemID: item.id,
            audioTracks: tracks,
            chapters: chapters,
            currentTimeSeconds: currentTime,
            durationSeconds: duration,
            bookmarks: bookmarks,
            mediaProgress: progress,
            mediaMetadata: AudiobookMediaMetadata(
                title: item.media.metadata?.title ?? item.media.title,
                authorName: item.media.metadata?.authorName ?? item.media.authorName,
                narratorName: item.media.metadata?.narratorName ?? item.media.narratorName,
                description: item.media.metadata?.description ?? item.media.description,
                coverPath: item.media.coverPath,
                duration: item.media.duration
            )
        )
    }
}

// MARK: - Progress Payload for User Progress Endpoint

private struct AudiobookshelfProgressPayload: Codable, Sendable {
    let currentTime: Double
    let duration: Double
    let progress: Double
    let isFinished: Bool
    let lastUpdate: Int64
}

// MARK: - Static Helpers for Testing

extension AudiobookshelfPlaybackClient {
    /// Builds a playback session start request body (for testing).
    public static func buildPlayRequest(deviceId: String) -> AudiobookshelfPlayRequest {
        AudiobookshelfPlayRequest.defaultRequest(deviceId: deviceId)
    }

    /// Builds a progress sync request body (for testing).
    public static func buildSyncRequest(
        currentTime: Double,
        duration: Double,
        timeListened: Double,
        isFinished: Bool
    ) -> AudiobookshelfSyncProgressRequest {
        AudiobookshelfSyncProgressRequest(
            currentTime: currentTime,
            duration: duration,
            timeListened: timeListened,
            isFinished: isFinished
        )
    }

    /// Builds a bookmark creation request body (for testing).
    public static func buildBookmarkRequest(time: Double, title: String?) -> AudiobookshelfBookmarkRequest {
        AudiobookshelfBookmarkRequest(time: time, title: title)
    }

    /// Builds an authenticated stream URL from components (for testing).
    public static func buildStreamURL(baseURL: URL, contentUrl: String, token: String) -> URL? {
        let trimmed = contentUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let resolved = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL,
              var components = URLComponents(url: resolved, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var items = components.queryItems ?? []
        if !items.contains(where: { $0.name.caseInsensitiveCompare("token") == .orderedSame }) {
            items.append(URLQueryItem(name: "token", value: token))
        }
        components.queryItems = items
        return components.url
    }
}
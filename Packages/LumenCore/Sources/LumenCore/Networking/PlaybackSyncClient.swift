import Foundation

/// Reports playback progress back to the server that owns the current copy.
///
/// The URL and payload builders are pure `static` helpers so they can be
/// covered by unit tests without touching the network.
public struct PlaybackSyncClient: Sendable {
    public let baseURL: URL
    public let token: String
    private let session: URLSession

    public init(baseURL: URL, token: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.token = token
        self.session = session
    }

    /// Builds a client from a copy, falling back to the token embedded in its
    /// authenticated stream URL when the copy predates `serverBaseURL`.
    public init?(source: MediaSourceCopy) {
        if let baseURL = source.serverBaseURL,
           let token = source.accessToken,
           !token.isEmpty {
            self.init(baseURL: baseURL, token: token)
            return
        }
        guard let streamURL = source.streamURL,
              let credentials = Self.credentials(from: streamURL) else {
            return nil
        }
        self.init(baseURL: credentials.baseURL, token: credentials.token)
    }

    // MARK: - Plex

    /// `POST {baseURL}/:/timeline?ratingKey=...&key=...&state=...&time=...&duration=...&X-Plex-Token=...`
    public func reportPlexProgress(
        ratingKey: String,
        key: String? = nil,
        state: PlaybackReportState,
        time: TimeInterval,
        duration: TimeInterval
    ) async {
        guard let url = Self.plexTimelineURL(
            baseURL: baseURL,
            token: token,
            ratingKey: ratingKey,
            key: key ?? "/library/metadata/\(ratingKey)",
            state: state,
            time: time,
            duration: duration
        ) else {
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(token, forHTTPHeaderField: "X-Plex-Token")
        request.setValue(DeviceIdentity.clientIdentifier, forHTTPHeaderField: "X-Plex-Client-Identifier")
        request.setValue("Lumen", forHTTPHeaderField: "X-Plex-Product")
        request.setValue("0.1.0", forHTTPHeaderField: "X-Plex-Version")
        request.setValue("Lumen for iOS", forHTTPHeaderField: "X-Plex-Device")
        request.setValue("iOS", forHTTPHeaderField: "X-Plex-Platform")

        _ = try? await session.data(for: request)
    }

    public static func plexTimelineURL(
        baseURL: URL,
        token: String,
        ratingKey: String,
        key: String,
        state: PlaybackReportState,
        time: TimeInterval,
        duration: TimeInterval
    ) -> URL? {
        let rawBase = baseURL.absoluteString
        let base = rawBase.hasSuffix("/") ? String(rawBase.dropLast()) : rawBase
        guard let endpoint = URL(string: base + "/:/timeline"),
              var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            return nil
        }

        components.queryItems = [
            URLQueryItem(name: "ratingKey", value: ratingKey),
            URLQueryItem(name: "key", value: key),
            URLQueryItem(name: "state", value: state.rawValue),
            URLQueryItem(name: "time", value: String(milliseconds(fromSeconds: time))),
            URLQueryItem(name: "duration", value: String(milliseconds(fromSeconds: duration))),
            URLQueryItem(name: "X-Plex-Token", value: token)
        ]
        return components.url
    }

    public static func milliseconds(fromSeconds seconds: TimeInterval) -> Int64 {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return Int64((seconds * 1_000).rounded())
    }

    // MARK: - Jellyfin

    public func reportJellyfinProgress(
        itemID: String,
        mediaSourceID: String?,
        positionSeconds: TimeInterval,
        isPaused: Bool,
        playSessionID: String? = nil
    ) async {
        guard let url = MediaRequest.url(
            baseURL: baseURL,
            path: "Sessions/Playing/Progress"
        ),
        let body = Self.jellyfinProgressPayload(
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            positionSeconds: positionSeconds,
            isPaused: isPaused,
            playSessionID: playSessionID
        ) else {
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        applyJellyfinHeaders(to: &request)
        _ = try? await session.data(for: request)
    }

    public func reportJellyfinStopped(
        itemID: String,
        mediaSourceID: String?,
        positionSeconds: TimeInterval,
        playSessionID: String? = nil
    ) async {
        guard let url = MediaRequest.url(
            baseURL: baseURL,
            path: "Sessions/Playing/Stopped"
        ),
        let body = Self.jellyfinStoppedPayload(
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            positionSeconds: positionSeconds,
            playSessionID: playSessionID
        ) else {
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        applyJellyfinHeaders(to: &request)
        _ = try? await session.data(for: request)
    }

    public static func jellyfinProgressPayload(
        itemID: String,
        mediaSourceID: String?,
        positionSeconds: TimeInterval,
        isPaused: Bool,
        playSessionID: String? = nil
    ) -> Data? {
        let payload = JellyfinProgressPayload(
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            positionTicks: jellyfinTicks(fromSeconds: positionSeconds),
            isPaused: isPaused,
            playSessionID: playSessionID
        )
        return try? JSONEncoder().encode(payload)
    }

    public static func jellyfinStoppedPayload(
        itemID: String,
        mediaSourceID: String?,
        positionSeconds: TimeInterval,
        playSessionID: String? = nil
    ) -> Data? {
        let payload = JellyfinStoppedPayload(
            itemID: itemID,
            mediaSourceID: mediaSourceID,
            positionTicks: jellyfinTicks(fromSeconds: positionSeconds),
            playSessionID: playSessionID
        )
        return try? JSONEncoder().encode(payload)
    }

    /// Jellyfin positions are expressed in 100-nanosecond ticks.
    public static func jellyfinTicks(fromSeconds seconds: TimeInterval) -> Int64 {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return Int64((seconds * 10_000_000).rounded())
    }

    // MARK: - Helpers

    private func applyJellyfinHeaders(to request: inout URLRequest) {
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(token, forHTTPHeaderField: "X-Emby-Token")
        request.setValue(
            "MediaBrowser Client=\"Lumen\", Device=\"Lumen for iOS\", DeviceId=\"\(DeviceIdentity.clientIdentifier)\", Version=\"0.1.0\", Token=\"\(token)\"",
            forHTTPHeaderField: "X-Emby-Authorization"
        )
    }

    private static func credentials(from streamURL: URL) -> (baseURL: URL, token: String)? {
        guard var components = URLComponents(url: streamURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let queryItems = components.queryItems ?? []
        let token = queryItems.first(where: { item in
            item.name == "X-Plex-Token" || item.name == "api_key"
        })?.value
        guard let token, !token.isEmpty else { return nil }

        components.path = ""
        components.queryItems = nil
        guard let baseURL = components.url else { return nil }
        return (baseURL, token)
    }
}

public enum PlaybackReportState: String, Sendable, CaseIterable {
    case playing
    case paused
    case stopped
}

// MARK: - Jellyfin payloads

private struct JellyfinProgressPayload: Encodable, Sendable {
    let itemID: String
    let mediaSourceID: String?
    let positionTicks: Int64
    let isPaused: Bool
    let playSessionID: String?
    let isMuted: Bool = false
    let playMethod: String = "DirectPlay"
    let canSeek: Bool = true

    enum CodingKeys: String, CodingKey {
        case itemID = "ItemId"
        case mediaSourceID = "MediaSourceId"
        case positionTicks = "PositionTicks"
        case isPaused = "IsPaused"
        case playSessionID = "PlaySessionId"
        case isMuted = "IsMuted"
        case playMethod = "PlayMethod"
        case canSeek = "CanSeek"
    }
}

private struct JellyfinStoppedPayload: Encodable, Sendable {
    let itemID: String
    let mediaSourceID: String?
    let positionTicks: Int64
    let playSessionID: String?
    let failed: Bool = false

    enum CodingKeys: String, CodingKey {
        case itemID = "ItemId"
        case mediaSourceID = "MediaSourceId"
        case positionTicks = "PositionTicks"
        case playSessionID = "PlaySessionId"
        case failed = "Failed"
    }
}

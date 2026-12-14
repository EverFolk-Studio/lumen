import Foundation

// MARK: - Account

/// Server metadata returned by Xtream's `player_api.php`.
public struct XtreamServerInfo: Codable, Sendable, Hashable {
    public let url: String?
    public let port: String?
    public let httpsPort: String?
    public let serverProtocol: String?
    public let timezone: String?

    public init(
        url: String? = nil,
        port: String? = nil,
        httpsPort: String? = nil,
        serverProtocol: String? = nil,
        timezone: String? = nil
    ) {
        self.url = url
        self.port = port
        self.httpsPort = httpsPort
        self.serverProtocol = serverProtocol
        self.timezone = timezone
    }

    public enum CodingKeys: String, CodingKey {
        case url
        case port
        case timezone
        case httpsPort = "https_port"
        case serverProtocol = "server_protocol"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        url = container.xtreamString(forKey: .url)
        port = container.xtreamString(forKey: .port)
        httpsPort = container.xtreamString(forKey: .httpsPort)
        serverProtocol = container.xtreamString(forKey: .serverProtocol)
        timezone = container.xtreamString(forKey: .timezone)
    }
}

/// `user_info` from `player_api.php`, with the sibling `server_info` attached.
public struct XtreamAccountInfo: Codable, Sendable, Hashable, Identifiable {
    public let status: String
    public let expDate: Date?
    public let activeConnections: Int
    public let maxConnections: Int
    public let serverInfo: XtreamServerInfo?
    public let isAuthenticated: Bool

    public var id: String {
        "\(status)|\(expDate?.timeIntervalSince1970 ?? 0)|\(maxConnections)"
    }

    public var isActive: Bool {
        isAuthenticated && status.caseInsensitiveCompare("active") == .orderedSame
    }

    public var isExpired: Bool {
        guard let expDate else { return false }
        return expDate < .now
    }

    public var connectionsLabel: String {
        "\(activeConnections)/\(maxConnections)"
    }

    public var expirationLabel: String? {
        guard let expDate else { return nil }
        return expDate.formatted(date: .abbreviated, time: .omitted)
    }

    public init(
        status: String,
        expDate: Date?,
        activeConnections: Int,
        maxConnections: Int,
        serverInfo: XtreamServerInfo?,
        isAuthenticated: Bool
    ) {
        self.status = status
        self.expDate = expDate
        self.activeConnections = activeConnections
        self.maxConnections = maxConnections
        self.serverInfo = serverInfo
        self.isAuthenticated = isAuthenticated
    }

    public enum CodingKeys: String, CodingKey {
        case status
        case expDate = "exp_date"
        case activeConnections = "active_cons"
        case maxConnections = "max_connections"
        case serverInfo = "server_info"
        case isAuthenticated = "auth"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let resolvedStatus = container.xtreamString(forKey: .status) ?? "Desconocido"
        status = resolvedStatus
        expDate = XtreamDateParser.date(fromEpoch: container.xtreamString(forKey: .expDate))
        activeConnections = container.xtreamInt(forKey: .activeConnections) ?? 0
        maxConnections = container.xtreamInt(forKey: .maxConnections) ?? 0
        serverInfo = try? container.decodeIfPresent(XtreamServerInfo.self, forKey: .serverInfo)
        if let auth = container.xtreamInt(forKey: .isAuthenticated) {
            isAuthenticated = auth == 1
        } else {
            isAuthenticated = resolvedStatus.caseInsensitiveCompare("active") == .orderedSame
        }
    }
}

/// Result of an Xtream authentication call.
public struct XtreamAuthResponse: Sendable, Hashable {
    public let account: XtreamAccountInfo
    public let serverInfo: XtreamServerInfo?
}

// MARK: - Categories

public struct XtreamCategory: Codable, Sendable, Hashable, Identifiable {
    public let categoryID: String
    public let categoryName: String

    public var id: String { categoryID }

    public init(categoryID: String, categoryName: String) {
        self.categoryID = categoryID
        self.categoryName = categoryName
    }

    public enum CodingKeys: String, CodingKey {
        case categoryID = "category_id"
        case categoryName = "category_name"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        categoryID = container.xtreamString(forKey: .categoryID) ?? ""
        categoryName = container.xtreamString(forKey: .categoryName) ?? "Sin categoría"
    }
}

// MARK: - Channels

public struct XtreamChannel: Codable, Sendable, Hashable, Identifiable {
    public static let unassignedServerID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    public let streamID: Int
    public let name: String
    public let streamIconURL: URL?
    public let epgChannelID: String?
    public let categoryID: String?
    public var serverID: UUID
    public var serverName: String
    public var hlsStreamURL: URL?
    public var tsStreamURL: URL?
    public var fallbackStreamURLs: [URL] = []

    public var id: String { "\(serverID.uuidString)|\(streamID)" }
    public var cacheKey: String { id }

    public init(
        streamID: Int,
        name: String,
        streamIconURL: URL? = nil,
        epgChannelID: String? = nil,
        categoryID: String? = nil,
        serverID: UUID = XtreamChannel.unassignedServerID,
        serverName: String = "",
        hlsStreamURL: URL? = nil,
        tsStreamURL: URL? = nil,
        fallbackStreamURLs: [URL] = []
    ) {
        self.streamID = streamID
        self.name = name
        self.streamIconURL = streamIconURL
        self.epgChannelID = epgChannelID
        self.categoryID = categoryID
        self.serverID = serverID
        self.serverName = serverName
        self.hlsStreamURL = hlsStreamURL
        self.tsStreamURL = tsStreamURL
        self.fallbackStreamURLs = fallbackStreamURLs
    }

    public enum CodingKeys: String, CodingKey {
        case streamID = "stream_id"
        case name
        case streamIconURL = "stream_icon"
        case epgChannelID = "epg_channel_id"
        case categoryID = "category_id"
        case serverID = "server_id"
        case serverName = "server_name"
        case hlsStreamURL = "hls_stream_url"
        case tsStreamURL = "ts_stream_url"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let identifier = container.xtreamInt(forKey: .streamID) ?? 0
        streamID = identifier
        name = container.xtreamString(forKey: .name) ?? "Canal \(identifier)"
        streamIconURL = XtreamModels.url(from: container.xtreamString(forKey: .streamIconURL))
        epgChannelID = container.xtreamString(forKey: .epgChannelID).flatMap { $0.isEmpty ? nil : $0 }
        categoryID = container.xtreamString(forKey: .categoryID).flatMap { $0.isEmpty ? nil : $0 }
        serverID = (try? container.decodeIfPresent(UUID.self, forKey: .serverID)) ?? Self.unassignedServerID
        serverName = container.xtreamString(forKey: .serverName) ?? ""
        hlsStreamURL = XtreamModels.url(from: container.xtreamString(forKey: .hlsStreamURL))
        tsStreamURL = XtreamModels.url(from: container.xtreamString(forKey: .tsStreamURL))
    }
}

// MARK: - EPG

public struct XtreamEPGProgram: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let description: String
    public let start: Date
    public let end: Date
    public var channelID: String
    public var isLiveNow: Bool

    public init(
        id: String,
        title: String,
        description: String,
        start: Date,
        end: Date,
        channelID: String = "",
        isLiveNow: Bool = false
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.start = start
        self.end = end
        self.channelID = channelID
        self.isLiveNow = isLiveNow
    }

    public func isLive(at date: Date = .now) -> Bool {
        start <= date && date < end
    }

    public func progress(at date: Date = .now) -> Double {
        let duration = end.timeIntervalSince(start)
        guard duration > 0 else { return 0 }
        return min(max(date.timeIntervalSince(start) / duration, 0), 1)
    }

    public var progress: Double { progress(at: .now) }

    public var timeRangeLabel: String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened)
        return "\(start.formatted(style)) – \(end.formatted(style))"
    }
}

// MARK: - Stream formats

public enum XtreamStreamFormat: String, Sendable, CaseIterable, Identifiable {
    case hls
    case ts

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .hls: return "m3u8"
        case .ts: return "ts"
        }
    }

    public var displayName: String {
        switch self {
        case .hls: return "HLS"
        case .ts: return "TS"
        }
    }
}

// MARK: - Decoding helpers

public enum XtreamModels {
    public static func url(from raw: String?) -> URL? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: trimmed)
    }
}

extension KeyedDecodingContainer {
    public func xtreamString(forKey key: Key) -> String? {
        if let value = try? decodeIfPresent(String.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return String(value) }
        if let value = try? decodeIfPresent(Int64.self, forKey: key) { return String(value) }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return String(value) }
        if let value = try? decodeIfPresent(Bool.self, forKey: key) { return value ? "1" : "0" }
        return nil
    }

    public func xtreamInt(forKey key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(String.self, forKey: key) { return Int(value) }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return Int(value) }
        if let value = try? decodeIfPresent(Bool.self, forKey: key) { return value ? 1 : 0 }
        return nil
    }
}

public enum XtreamDateParser {
    public static func date(fromEpoch raw: String?) -> Date? {
        guard let raw, let value = TimeInterval(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              value > 0 else {
            return nil
        }
        return Date(timeIntervalSince1970: value)
    }

    public static func date(fromXtreamString raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.date(from: raw)
    }

    public static func decodeBase64(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return raw }
        var value = raw
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = value.count % 4
        if remainder > 0 {
            value += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: value),
              let text = String(data: data, encoding: .utf8) else {
            return raw
        }
        return text
    }
}

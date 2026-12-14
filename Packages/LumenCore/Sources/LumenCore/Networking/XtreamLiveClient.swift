import Foundation

public enum XtreamLiveError: LocalizedError, Sendable, Equatable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)
    case decodingFailed

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "La dirección del servidor Xtream Codes no es válida."
        case .invalidResponse:
            return "Xtream Codes devolvió una respuesta no válida."
        case .httpStatus(let code):
            return "Xtream Codes respondió con el código \(code)."
        case .decodingFailed:
            return "No se pudo interpretar la guía de Xtream Codes."
        }
    }
}

/// Read-only Xtream Codes client for live categories, channels and EPG.
public struct XtreamLiveClient: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - Requests

    public func fetchCategories(baseURL: URL, username: String, password: String) async throws -> [XtreamCategory] {
        let data = try await get(
            baseURL: baseURL,
            username: username,
            password: password,
            action: "get_live_categories"
        )
        return try Self.decodeCategories(from: data)
    }

    public func fetchChannels(
        baseURL: URL,
        username: String,
        password: String,
        serverID: UUID,
        serverName: String
    ) async throws -> [XtreamChannel] {
        let data = try await get(
            baseURL: baseURL,
            username: username,
            password: password,
            action: "get_live_streams"
        )
        let raw = try Self.decodeChannels(from: data)
        return Self.mapChannels(
            raw,
            serverID: serverID,
            serverName: serverName,
            baseURL: baseURL,
            username: username,
            password: password
        )
    }

    public func fetchShortEPG(
        baseURL: URL,
        username: String,
        password: String,
        streamID: Int,
        limit: Int = 4
    ) async throws -> [XtreamEPGProgram] {
        let data = try await get(
            baseURL: baseURL,
            username: username,
            password: password,
            action: "get_short_epg",
            extraItems: [
                URLQueryItem(name: "stream_id", value: String(streamID)),
                URLQueryItem(name: "limit", value: String(limit))
            ]
        )
        let programs = try Self.decodeShortEPG(from: data)
        return programs.map { program in
            var copy = program
            if copy.channelID.isEmpty { copy.channelID = String(streamID) }
            return copy
        }
    }

    public func fetchXMLTV(baseURL: URL, username: String, password: String) async throws -> [XtreamEPGProgram] {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw XtreamLiveError.invalidURL
        }
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path + "/xmltv.php"
        components.queryItems = [
            URLQueryItem(name: "username", value: username),
            URLQueryItem(name: "password", value: password)
        ]
        guard let url = components.url else {
            throw XtreamLiveError.invalidURL
        }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else {
            throw XtreamLiveError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw XtreamLiveError.httpStatus(http.statusCode)
        }
        return XtreamXMLTVParser().parse(data: data)
    }

    private func get(
        baseURL: URL,
        username: String,
        password: String,
        action: String,
        extraItems: [URLQueryItem] = []
    ) async throws -> Data {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw XtreamLiveError.invalidURL
        }
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path + "/player_api.php"
        components.queryItems = [
            URLQueryItem(name: "username", value: username),
            URLQueryItem(name: "password", value: password),
            URLQueryItem(name: "action", value: action)
        ] + extraItems
        guard let url = components.url else {
            throw XtreamLiveError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw XtreamLiveError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw XtreamLiveError.httpStatus(http.statusCode)
        }
        return data
    }

    // MARK: - Decoding

    public static func decodeCategories(from data: Data) throws -> [XtreamCategory] {
        let decoder = JSONDecoder()
        if let categories = try? decoder.decode([XtreamCategory].self, from: data) {
            return categories
        }
        if let wrapper = try? decoder.decode(CategoryWrapper.self, from: data) {
            return wrapper.categories
        }
        throw XtreamLiveError.decodingFailed
    }

    public static func decodeChannels(from data: Data) throws -> [XtreamChannel] {
        let decoder = JSONDecoder()
        if let channels = try? decoder.decode([XtreamChannel].self, from: data) {
            return channels
        }
        if let wrapper = try? decoder.decode(ChannelWrapper.self, from: data) {
            return wrapper.channels
        }
        throw XtreamLiveError.decodingFailed
    }

    public static func decodeShortEPG(from data: Data) throws -> [XtreamEPGProgram] {
        let decoder = JSONDecoder()
        let listings: [XtreamEPGListing]
        if let wrapper = try? decoder.decode(EPGWrapper.self, from: data) {
            listings = wrapper.listings
        } else if let direct = try? decoder.decode([XtreamEPGListing].self, from: data) {
            listings = direct
        } else {
            throw XtreamLiveError.decodingFailed
        }

        return listings.map { listing in
            let start = XtreamDateParser.date(fromEpoch: listing.startTimestamp)
                ?? XtreamDateParser.date(fromXtreamString: listing.startText)
                ?? .distantPast
            let end = XtreamDateParser.date(fromEpoch: listing.stopTimestamp)
                ?? XtreamDateParser.date(fromXtreamString: listing.endText)
                ?? start
            let channelID = listing.channelID ?? ""
            let identifier = listing.id ?? "\(channelID)-\(Int(start.timeIntervalSince1970))"
            return XtreamEPGProgram(
                id: identifier,
                title: XtreamDateParser.decodeBase64(listing.title) ?? "",
                description: XtreamDateParser.decodeBase64(listing.description) ?? "",
                start: start,
                end: end,
                channelID: channelID,
                isLiveNow: (listing.nowPlaying ?? 0) == 1
            )
        }
    }

    // MARK: - Mapping

    public static func mapChannels(
        _ raw: [XtreamChannel],
        serverID: UUID,
        serverName: String,
        baseURL: URL,
        username: String,
        password: String
    ) -> [XtreamChannel] {
        raw.map { channel in
            var copy = channel
            copy.serverID = serverID
            copy.serverName = serverName
            copy.hlsStreamURL = streamURL(
                baseURL: baseURL,
                username: username,
                password: password,
                streamID: channel.streamID,
                format: .hls
            )
            copy.tsStreamURL = streamURL(
                baseURL: baseURL,
                username: username,
                password: password,
                streamID: channel.streamID,
                format: .ts
            )
            return copy
        }
    }

    public static func streamURL(
        baseURL: URL,
        username: String,
        password: String,
        streamID: Int,
        format: XtreamStreamFormat
    ) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var basePath = components.percentEncodedPath
        while basePath.hasSuffix("/") { basePath.removeLast() }

        let allowed = CharacterSet(
            charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~!$&'()*+,;=:@"
        )
        let user = username.addingPercentEncoding(withAllowedCharacters: allowed) ?? username
        let secret = password.addingPercentEncoding(withAllowedCharacters: allowed) ?? password

        components.percentEncodedPath = "\(basePath)/live/\(user)/\(secret)/\(streamID).\(format.fileExtension)"
        components.query = nil
        components.fragment = nil
        return components.url
    }

    // MARK: - Private wrappers

    private struct CategoryWrapper: Decodable {
        let categories: [XtreamCategory]
    }

    private struct ChannelWrapper: Decodable {
        let channels: [XtreamChannel]
    }

    private struct EPGWrapper: Decodable {
        let listings: [XtreamEPGListing]

        enum CodingKeys: String, CodingKey {
            case listings = "epg_listings"
        }
    }
}

// MARK: - Short EPG DTO

private struct XtreamEPGListing: Decodable {
    let id: String?
    let title: String?
    let description: String?
    let startTimestamp: String?
    let stopTimestamp: String?
    let startText: String?
    let endText: String?
    let channelID: String?
    let nowPlaying: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case startTimestamp = "start_timestamp"
        case stopTimestamp = "stop_timestamp"
        case startText = "start"
        case endText = "end"
        case channelID = "channel_id"
        case nowPlaying = "now_playing"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = container.xtreamString(forKey: .id)
        title = container.xtreamString(forKey: .title)
        description = container.xtreamString(forKey: .description)
        startTimestamp = container.xtreamString(forKey: .startTimestamp)
        stopTimestamp = container.xtreamString(forKey: .stopTimestamp)
        startText = container.xtreamString(forKey: .startText)
        endText = container.xtreamString(forKey: .endText)
        channelID = container.xtreamString(forKey: .channelID)
        nowPlaying = container.xtreamInt(forKey: .nowPlaying)
    }
}

// MARK: - XMLTV

public final class XtreamXMLTVParser: NSObject, XMLParserDelegate {
    private var programmes: [XtreamEPGProgram] = []
    private var currentChannel: String?
    private var currentStart: Date?
    private var currentEnd: Date?
    private var currentTitle: String?
    private var currentDescription: String?
    private var currentElement: String?

    public func parse(data: Data) -> [XtreamEPGProgram] {
        programmes = []
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return programmes
    }

    public func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName
        guard elementName == "programme" else { return }
        currentChannel = attributeDict["channel"]
        currentStart = Self.date(fromXMLTV: attributeDict["start"])
        currentEnd = Self.date(fromXMLTV: attributeDict["stop"])
        currentTitle = nil
        currentDescription = nil
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) {
        switch currentElement {
        case "title":
            currentTitle = (currentTitle ?? "") + string
        case "desc":
            currentDescription = (currentDescription ?? "") + string
        default:
            break
        }
    }

    public func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if elementName == "programme" {
            if let channel = currentChannel,
               let start = currentStart,
               let end = currentEnd,
               let title = currentTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
               !title.isEmpty {
                programmes.append(
                    XtreamEPGProgram(
                        id: "\(channel)-\(Int(start.timeIntervalSince1970))",
                        title: title,
                        description: currentDescription?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                        start: start,
                        end: end,
                        channelID: channel
                    )
                )
            }
            currentChannel = nil
            currentStart = nil
            currentEnd = nil
            currentTitle = nil
            currentDescription = nil
        }
        currentElement = nil
    }

    private static func date(fromXMLTV raw: String?) -> Date? {
        guard let raw else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMddHHmmss Z"
        if let date = formatter.date(from: raw) {
            return date
        }
        formatter.dateFormat = "yyyyMMddHHmmss"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.date(from: raw)
    }
}

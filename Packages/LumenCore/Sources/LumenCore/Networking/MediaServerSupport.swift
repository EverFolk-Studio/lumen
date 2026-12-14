import Foundation

/// Errors shared by the read-only media clients.
public enum MediaClientError: LocalizedError, Sendable, Equatable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)
    case decodingFailed
    case missingToken
    case missingUserIdentifier

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "La dirección del servidor no es válida."
        case .invalidResponse:
            return "El servidor devolvió una respuesta no válida."
        case .httpStatus(let code):
            return "El servidor respondió con el código \(code)."
        case .decodingFailed:
            return "No se pudo interpretar la respuesta del servidor."
        case .missingToken:
            return "No hay un token guardado para este servidor. Vuelve a conectarlo."
        case .missingUserIdentifier:
            return "No se pudo identificar el usuario de Jellyfin."
        }
    }
}

/// Builds URLs for servers that may live under a sub-path.
public enum MediaRequest {
    public static func url(
        baseURL: URL,
        path: String,
        queryItems: [URLQueryItem] = []
    ) -> URL? {
        var url = baseURL
        for component in path.split(separator: "/") {
            url.appendPathComponent(String(component))
        }
        guard !queryItems.isEmpty else { return url }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var items = components.queryItems ?? []
        items.append(contentsOf: queryItems)
        components.queryItems = items
        return components.url
    }
}

public enum MediaJSON {
    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw MediaClientError.decodingFailed
        }
    }
}

public enum ServerDateParser {
    public static func parseISO8601(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let styles = [
            Date.ISO8601FormatStyle(includingFractionalSeconds: true),
            Date.ISO8601FormatStyle()
        ]
        for style in styles {
            if let date = try? style.parse(raw) {
                return date
            }
        }
        return nil
    }

    public static func date(fromEpochSeconds raw: Int?) -> Date? {
        guard let raw, raw > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(raw))
    }

    public static func date(fromEpochMilliseconds raw: Int64?) -> Date? {
        guard let raw, raw > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(raw) / 1000)
    }
}

/// Label helpers shared by Plex and Jellyfin mappers.
public enum MediaFormatting {
    public static func resolution(fromPlex value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        switch value.lowercased() {
        case "4k", "2160", "2160p", "uhd":
            return "4K"
        case "1080", "1080p", "fhd":
            return "1080p"
        case "720", "720p":
            return "720p"
        case "480", "480p":
            return "480p"
        case "sd":
            return "SD"
        default:
            if Int(value) != nil {
                return "\(value)p"
            }
            return value.uppercased()
        }
    }

    public static func resolution(fromHeight height: Int?) -> String? {
        guard let height, height > 0 else { return nil }
        switch height {
        case 2000...:
            return "4K"
        case 1000..<2000:
            return "1080p"
        case 700..<1000:
            return "720p"
        default:
            return "SD"
        }
    }

    public static func videoCodec(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        switch raw.lowercased() {
        case "hevc", "h265", "h.265":
            return "HEVC"
        case "h264", "avc", "h.264":
            return "H.264"
        case "av1":
            return "AV1"
        case "vp9":
            return "VP9"
        case "mpeg4":
            return "MPEG-4"
        default:
            return raw.uppercased()
        }
    }

    public static func audioCodec(_ raw: String?, channels: Int?) -> String? {
        guard let raw, !raw.isEmpty else {
            return channelLabel(channels)
        }
        let codec: String
        switch raw.lowercased() {
        case "eac3", "e-ac-3":
            codec = "E-AC3"
        case "ac3":
            codec = "AC3"
        case "aac":
            codec = "AAC"
        case "truehd":
            codec = "TrueHD"
        case "dts", "dca":
            codec = "DTS"
        case "flac":
            codec = "FLAC"
        case "opus":
            codec = "Opus"
        case "mp3":
            codec = "MP3"
        default:
            codec = raw.uppercased()
        }
        guard let channels = channelLabel(channels) else { return codec }
        return "\(codec) \(channels)"
    }

    public static func isHDR(_ raw: String?) -> Bool {
        guard let raw, !raw.isEmpty else { return false }
        let value = raw.lowercased()
        return value.contains("hdr") || value.contains("dovi") || value.contains("dolby")
            || value.contains("hlg")
    }

    private static func channelLabel(_ channels: Int?) -> String? {
        guard let channels, channels > 0 else { return nil }
        switch channels {
        case 8:
            return "7.1"
        case 6:
            return "5.1"
        case 2:
            return "2.0"
        case 1:
            return "Mono"
        default:
            return "\(channels) canales"
        }
    }
}

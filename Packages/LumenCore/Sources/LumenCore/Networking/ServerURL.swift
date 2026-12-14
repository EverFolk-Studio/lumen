import Foundation

/// Normalises user-entered server URLs.
public enum ServerURL {
    public static func normalized(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard var components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return nil
        }

        components.scheme = scheme
        components.query = nil
        components.fragment = nil

        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path

        return components.url
    }

    public static func displayName(for url: URL) -> String {
        if let host = url.host {
            if let port = url.port {
                return "\(host):\(port)"
            }
            return host
        }
        return url.absoluteString
    }
}

public enum DeviceIdentity {
    private static let clientIdentifierKey = "lumen.client.identifier"

    /// Stable identifier shared by all API clients. Stored in UserDefaults,
    /// which is why the privacy manifest declares the UserDefaults API reason.
    public static var clientIdentifier: String {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: clientIdentifierKey), !existing.isEmpty {
            return existing
        }
        let identifier = UUID().uuidString
        defaults.set(identifier, forKey: clientIdentifierKey)
        return identifier
    }
}

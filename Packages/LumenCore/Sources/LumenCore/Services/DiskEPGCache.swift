import CryptoKit
import Foundation

/// Disk-backed EPG cache with a short TTL.
///
/// Xtream short-EPG responses are cheap but repeated on every scroll, so the
/// actor keeps them in the caches directory for 25 minutes. The key is hashed
/// with SHA-256 so channel identifiers never become file names.
public actor DiskEPGCache {
    private struct StoredEntry: Codable, Sendable {
        let programs: [XtreamEPGProgram]
        let storedAt: Date
    }

    private let directory: URL
    private let ttl: TimeInterval
    private let now: @Sendable () -> Date

    public init(
        directory: URL? = nil,
        ttl: TimeInterval = 25 * 60,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.directory = directory ?? Self.defaultDirectory
        self.ttl = ttl
        self.now = now
    }

    // MARK: - Reads

    public func programs(for key: String) -> [XtreamEPGProgram]? {
        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let entry = try? JSONDecoder().decode(StoredEntry.self, from: data) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        let age = now().timeIntervalSince(entry.storedAt)
        guard age <= ttl else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return entry.programs
    }

    // MARK: - Writes

    public func store(_ programs: [XtreamEPGProgram], for key: String) throws {
        try ensureDirectory()
        let entry = StoredEntry(programs: programs, storedAt: now())
        let data = try JSONEncoder().encode(entry)
        try data.write(to: fileURL(for: key), options: .atomic)
    }

    public func remove(for key: String) {
        try? FileManager.default.removeItem(at: fileURL(for: key))
    }

    public func removeAll() {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else {
            return
        }
        for url in contents {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - Paths

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
    }

    private func fileURL(for key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name).appendingPathExtension("json")
    }

    private static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("LumenEPG", isDirectory: true)
    }
}

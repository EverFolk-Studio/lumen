import Foundation
import SwiftData

/// Exports and deletes all locally stored user data (SwiftData, Keychain, EPG cache, UserDefaults)
/// and records explicit Terms & Privacy Policy consent timestamps.
public enum UserDataComplianceService {
    private static let termsAcceptedAtKey = "lumen.compliance.termsAcceptedAt"

    public struct ExportedServerSummary: Codable, Sendable, Equatable {
        public let id: UUID
        public let name: String
        public let kind: String
        public let baseURL: String
        public let username: String?
        public let isActive: Bool
        public let createdAt: Date
        public let lastConnectedAt: Date?
    }

    public struct LocalDataExport: Codable, Sendable, Equatable {
        public let exportedAt: Date
        public let appName: String
        public let organization: String
        public let retentionPolicy: String
        public let termsAcceptedAt: Date?
        public let servers: [ExportedServerSummary]
    }

    public static func acceptedTermsTimestamp(defaults: UserDefaults = .standard) -> Date? {
        let interval = defaults.double(forKey: termsAcceptedAtKey)
        guard interval > 0 else { return nil }
        return Date(timeIntervalSince1970: interval)
    }

    @discardableResult
    public static func recordTermsAcceptance(
        at date: Date = .now,
        defaults: UserDefaults = .standard
    ) -> Date {
        defaults.set(date.timeIntervalSince1970, forKey: termsAcceptedAtKey)
        return date
    }

    public static func clearTermsAcceptance(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: termsAcceptedAtKey)
    }

    public static func exportLocalDataJSON(
        servers: [ServerConnectionSnapshot],
        defaults: UserDefaults = .standard,
        exportedAt: Date = .now
    ) throws -> Data {
        let payload = LocalDataExport(
            exportedAt: exportedAt,
            appName: "Lumen",
            organization: "EverFolk Studio",
            retentionPolicy: "Todos los datos se almacenan exclusivamente en este dispositivo hasta que los elimines.",
            termsAcceptedAt: acceptedTermsTimestamp(defaults: defaults),
            servers: servers.map {
                ExportedServerSummary(
                    id: $0.id,
                    name: $0.name,
                    kind: $0.kind.displayName,
                    baseURL: $0.baseURLString,
                    username: $0.username,
                    isActive: $0.isActive,
                    createdAt: $0.createdAt,
                    lastConnectedAt: $0.lastConnectedAt
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    @MainActor
    public static func deleteAllLocalData(
        modelContext: ModelContext,
        keychain: KeychainService = .shared,
        epgCache: DiskEPGCache = DiskEPGCache(),
        defaults: UserDefaults = .standard
    ) async {
        let descriptor = FetchDescriptor<ServerConnection>()
        let connections = (try? modelContext.fetch(descriptor)) ?? []

        let sessionStore = ServerSessionStore(keychain: keychain)
        for connection in connections {
            try? sessionStore.deleteToken(for: connection.id)
            modelContext.delete(connection)
        }
        try? modelContext.save()

        await epgCache.removeAll()
        clearLiveTVPreferences(defaults: defaults)
        clearTermsAcceptance(defaults: defaults)
        defaults.removeObject(forKey: "lumen.client.identifier")
    }

    private static func clearLiveTVPreferences(defaults: UserDefaults) {
        let keys = defaults.dictionaryRepresentation().keys.filter {
            $0.hasPrefix("lumen.livetv.")
        }
        for key in keys {
            defaults.removeObject(forKey: key)
        }
    }
}

import Foundation
import SwiftData
import Testing
@testable import Lumen
@testable import LumenCore

@Suite("Lumen Compliance & Data Rights")
struct LumenComplianceTests {

    @Test("Exported local data JSON includes server metadata without secrets")
    func exportExcludesSecrets() throws {
        let suiteName = "lumen.compliance.export.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let acceptedAt = Date(timeIntervalSince1970: 1_765_000_000)
        UserDataComplianceService.recordTermsAcceptance(at: acceptedAt, defaults: defaults)

        let server = ServerConnectionSnapshot(
            id: UUID(),
            name: "Home Plex",
            kind: .plex,
            baseURLString: "https://media.example.com",
            username: "viewer",
            serverIdentifier: "machine-1",
            isActive: true,
            createdAt: acceptedAt,
            lastConnectedAt: acceptedAt
        )

        let data = try UserDataComplianceService.exportLocalDataJSON(
            servers: [server],
            defaults: defaults,
            exportedAt: acceptedAt
        )
        let jsonString = try #require(String(data: data, encoding: .utf8))

        #expect(jsonString.contains("Home Plex"))
        #expect(jsonString.contains("https://media.example.com"))
        #expect(!jsonString.contains("token"))
        #expect(!jsonString.contains("password"))
    }

    @Test("Terms acceptance timestamp records and clears cleanly")
    func termsConsentRoundTrip() {
        let suiteName = "lumen.compliance.consent.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(UserDataComplianceService.acceptedTermsTimestamp(defaults: defaults) == nil)

        let now = Date(timeIntervalSince1970: 1_765_100_000)
        UserDataComplianceService.recordTermsAcceptance(at: now, defaults: defaults)

        let loaded = UserDataComplianceService.acceptedTermsTimestamp(defaults: defaults)
        #expect(loaded?.timeIntervalSince1970 == now.timeIntervalSince1970)

        UserDataComplianceService.clearTermsAcceptance(defaults: defaults)
        #expect(UserDataComplianceService.acceptedTermsTimestamp(defaults: defaults) == nil)
    }

    @Test("Delete all local data clears SwiftData connections and preferences")
    @MainActor
    func deleteAllDataClearsStore() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: ServerConnection.self, configurations: config)
        let context = container.mainContext

        let connection = ServerConnection(
            kind: .jellyfin,
            name: "Test Jellyfin",
            baseURLString: "https://jf.example.com",
            username: "user",
            serverIdentifier: "jf-1",
            isActive: true
        )
        context.insert(connection)
        try context.save()

        let suiteName = "lumen.compliance.delete.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        UserDataComplianceService.recordTermsAcceptance(defaults: defaults)
        defaults.set(["101"], forKey: "lumen.livetv.favorites.test")
        defaults.set("device-uuid", forKey: "lumen.client.identifier")

        let tempCache = DiskEPGCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        await UserDataComplianceService.deleteAllLocalData(
            modelContext: context,
            epgCache: tempCache,
            defaults: defaults
        )

        let remaining = try context.fetch(FetchDescriptor<ServerConnection>())
        #expect(remaining.isEmpty)
        #expect(UserDataComplianceService.acceptedTermsTimestamp(defaults: defaults) == nil)
        #expect(defaults.object(forKey: "lumen.livetv.favorites.test") == nil)
        #expect(defaults.object(forKey: "lumen.client.identifier") == nil)
    }
}

import Foundation
import Testing
@testable import Lumen
@testable import LumenCore

@Suite("Lumen M2.5 — Live TV")
struct LumenLiveTVTests {
    private let serverID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!

    // MARK: - Xtream auth

    @Test("Xtream auth decodes status, connections and expiration")
    func xtreamAuthDecoding() throws {
        let json = """
        {
          "user_info": {
            "username": "lumen",
            "password": "secret",
            "message": "",
            "auth": 1,
            "status": "Active",
            "exp_date": "1767225600",
            "is_trial": "0",
            "active_cons": "1",
            "created_at": "1760000000",
            "max_connections": "3",
            "allowed_output_formats": ["m3u8", "ts"]
          },
          "server_info": {
            "url": "tv.example.com",
            "port": "8080",
            "https_port": "8443",
            "server_protocol": "http",
            "timezone": "Europe/Madrid"
          }
        }
        """

        let result = try XtreamAuthClient.decodeAuthResponse(from: Data(json.utf8))

        #expect(result.account.isAuthenticated)
        #expect(result.account.isActive)
        #expect(result.account.status == "Active")
        #expect(result.account.activeConnections == 1)
        #expect(result.account.maxConnections == 3)
        #expect(result.account.connectionsLabel == "1/3")
        #expect(result.account.expDate == Date(timeIntervalSince1970: 1_767_225_600))
        #expect(result.account.serverInfo?.url == "tv.example.com")
        #expect(result.account.serverInfo?.port == "8080")
        #expect(result.serverInfo?.timezone == "Europe/Madrid")
    }

    @Test("Xtream auth marks an inactive account")
    func xtreamAuthInactive() throws {
        let json = """
        {
          "user_info": {
            "auth": 0,
            "status": "Disabled",
            "active_cons": "0",
            "max_connections": "0"
          }
        }
        """

        let result = try XtreamAuthClient.decodeAuthResponse(from: Data(json.utf8))

        #expect(!result.account.isAuthenticated)
        #expect(!result.account.isActive)
        #expect(result.account.expDate == nil)
    }

    // MARK: - Live categories & channels

    @Test("Xtream live categories decode")
    func xtreamCategoriesDecoding() throws {
        let json = """
        [
          { "category_id": "10", "category_name": "Deportes", "parent_id": 0 },
          { "category_id": "20", "category_name": "Cine", "parent_id": 0 }
        ]
        """

        let categories = try XtreamLiveClient.decodeCategories(from: Data(json.utf8))

        #expect(categories.count == 2)
        #expect(categories[0].categoryID == "10")
        #expect(categories[0].categoryName == "Deportes")
        #expect(categories[0].id == "10")
        #expect(categories[1].categoryName == "Cine")
    }

    @Test("Xtream live streams decode and build HLS and TS URLs")
    func xtreamChannelsDecoding() throws {
        let json = """
        [
          {
            "num": 1,
            "name": "La 1 HD",
            "stream_type": "live",
            "stream_id": 1024,
            "stream_icon": "https://img.example.com/la1.png",
            "epg_channel_id": "la1.es",
            "added": "1760000000",
            "category_id": "10",
            "custom_sid": "",
            "tv_archive": 0,
            "direct_source": ""
          }
        ]
        """

        let raw = try XtreamLiveClient.decodeChannels(from: Data(json.utf8))

        #expect(raw.count == 1)
        #expect(raw[0].streamID == 1024)
        #expect(raw[0].name == "La 1 HD")
        #expect(raw[0].epgChannelID == "la1.es")
        #expect(raw[0].categoryID == "10")
        #expect(raw[0].streamIconURL?.absoluteString == "https://img.example.com/la1.png")

        let baseURL = try #require(URL(string: "https://tv.example.com"))
        let channels = XtreamLiveClient.mapChannels(
            raw,
            serverID: serverID,
            serverName: "Salón",
            baseURL: baseURL,
            username: "lumen",
            password: "secret"
        )
        let channel = try #require(channels.first)

        #expect(channel.serverID == serverID)
        #expect(channel.serverName == "Salón")
        #expect(channel.hlsStreamURL?.absoluteString == "https://tv.example.com/live/lumen/secret/1024.m3u8")
        #expect(channel.tsStreamURL?.absoluteString == "https://tv.example.com/live/lumen/secret/1024.ts")

        #expect(
            XtreamLiveClient.streamURL(
                baseURL: baseURL,
                username: "lumen",
                password: "secret",
                streamID: 1024,
                format: .hls
            )?.absoluteString == "https://tv.example.com/live/lumen/secret/1024.m3u8"
        )
        #expect(
            XtreamLiveClient.streamURL(
                baseURL: baseURL,
                username: "lumen",
                password: "secret",
                streamID: 1024,
                format: .ts
            )?.absoluteString == "https://tv.example.com/live/lumen/secret/1024.ts"
        )
    }

    // MARK: - Short EPG

    @Test("Xtream short EPG decodes base64 titles and progress")
    func xtreamShortEPGDecoding() throws {
        let title = Data("Telediario".utf8).base64EncodedString()
        let description = Data("Las noticias del mediodía.".utf8).base64EncodedString()
        let json = """
        {
          "epg_listings": [
            {
              "id": "9001",
              "epg_id": "la1.es",
              "title": "\(title)",
              "lang": "es",
              "start": "2026-12-14 14:00:00",
              "end": "2026-12-14 15:00:00",
              "description": "\(description)",
              "channel_id": "la1.es",
              "start_timestamp": "1797256800",
              "stop_timestamp": "1797260400",
              "now_playing": 1,
              "has_archive": 0
            }
          ]
        }
        """

        let programs = try XtreamLiveClient.decodeShortEPG(from: Data(json.utf8))

        #expect(programs.count == 1)
        let program = try #require(programs.first)
        #expect(program.id == "9001")
        #expect(program.title == "Telediario")
        #expect(program.description == "Las noticias del mediodía.")
        #expect(program.channelID == "la1.es")
        #expect(program.isLiveNow)
        #expect(program.start == Date(timeIntervalSince1970: 1_797_256_800))
        #expect(program.end == Date(timeIntervalSince1970: 1_797_260_400))

        let midpoint = Date(timeIntervalSince1970: 1_797_258_600)
        #expect(abs(program.progress(at: midpoint) - 0.5) < 0.001)
        #expect(program.isLive(at: midpoint))
    }

    // MARK: - Disk cache

    @Test("Disk EPG cache round-trips programs")
    func diskCacheRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lumen-epg-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let cache = DiskEPGCache(directory: directory)
        let programs = [
            makeProgram(id: "p1", title: "Programa 1", start: 1_000, end: 2_000),
            makeProgram(id: "p2", title: "Programa 2", start: 2_000, end: 3_000)
        ]

        try await cache.store(programs, for: "server|channel")
        let loaded = await cache.programs(for: "server|channel")

        #expect(loaded?.count == 2)
        #expect(loaded?.first?.title == "Programa 1")
        #expect(loaded?.last?.title == "Programa 2")
    }

    @Test("Disk EPG cache expires entries after its TTL")
    func diskCacheExpires() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lumen-epg-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let clock = TestClock(Date(timeIntervalSince1970: 1_000))
        let cache = DiskEPGCache(directory: directory, ttl: 60, now: { clock.now })

        try await cache.store([makeProgram(id: "p1", title: "Ahora", start: 1_000, end: 2_000)], for: "key")
        #expect(await cache.programs(for: "key") != nil)

        clock.now = Date(timeIntervalSince1970: 1_100)
        #expect(await cache.programs(for: "key") == nil)
    }

    // MARK: - Preferences

    @Test("Favorites toggle and persist per server")
    @MainActor
    func preferencesFavorites() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = LiveTVPreferencesStore(defaults: defaults, keyPrefix: "test")
        #expect(!store.isFavorite(channelID: 7, serverID: serverID))

        store.toggleFavorite(channelID: 7, serverID: serverID)
        #expect(store.isFavorite(channelID: 7, serverID: serverID))

        let reloaded = LiveTVPreferencesStore(defaults: defaults, keyPrefix: "test")
        #expect(reloaded.isFavorite(channelID: 7, serverID: serverID))

        reloaded.toggleFavorite(channelID: 7, serverID: serverID)
        #expect(!reloaded.isFavorite(channelID: 7, serverID: serverID))
    }

    @Test("Recents keep the newest twenty channels")
    @MainActor
    func preferencesRecentsCap() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = LiveTVPreferencesStore(defaults: defaults, keyPrefix: "test")
        for channelID in 1...25 {
            store.recordRecent(channelID: channelID, serverID: serverID)
        }

        let recents = store.recentChannelIDs(for: serverID)
        #expect(recents.count == 20)
        #expect(recents.first == 25)
        #expect(recents.last == 6)

        store.recordRecent(channelID: 10, serverID: serverID)
        #expect(store.recentChannelIDs(for: serverID).first == 10)
        #expect(store.recentChannelIDs(for: serverID).count == 20)
    }

    @Test("Hidden categories persist per server")
    @MainActor
    func preferencesHiddenCategories() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = LiveTVPreferencesStore(defaults: defaults, keyPrefix: "test")
        #expect(!store.isCategoryHidden("sports", serverID: serverID))

        store.setCategoryHidden("sports", serverID: serverID, hidden: true)
        #expect(store.isCategoryHidden("sports", serverID: serverID))
        #expect(store.hiddenCategoryIDs(for: serverID) == ["sports"])

        let reloaded = LiveTVPreferencesStore(defaults: defaults, keyPrefix: "test")
        #expect(reloaded.isCategoryHidden("sports", serverID: serverID))

        reloaded.setCategoryHidden("sports", serverID: serverID, hidden: false)
        #expect(!reloaded.isCategoryHidden("sports", serverID: serverID))
    }

    @Test("TDTChannels parses Spain channels including web-only Mediaset and merges iptv-org mirrors")
    func tdtChannelsAndIPTVOrgMerge() throws {
        let tdtJSON = """
        {
          "countries": [
            {
              "name": "Spain",
              "ambits": [
                {
                  "name": "Generalistas",
                  "channels": [
                    {
                      "name": "La 1",
                      "web": "https://www.rtve.es/play/",
                      "logo": "https://img.example.com/la1.png",
                      "epg_id": "La1.es",
                      "options": [
                        { "format": "m3u8", "url": "https://stream.example.com/la1.m3u8" }
                      ]
                    },
                    {
                      "name": "Telecinco",
                      "web": "https://www.telecinco.es/endirecto/",
                      "logo": "https://img.example.com/t5.png",
                      "epg_id": "Telecinco.es",
                      "options": []
                    }
                  ]
                }
              ]
            }
          ]
        }
        """.data(using: .utf8)!

        let m3u = """
        #EXTM3U
        #EXTINF:-1 tvg-logo="https://img.example.com/la1_alt.png",La 1 (1080p)
        https://mirror.example.com/la1_hd.m3u8
        #EXTINF:-1,Real Madrid TV
        https://mirror.example.com/rmtv.m3u8
        """.data(using: .utf8)!

        let primary = try TDTChannelsClient.parseChannelList(data: tdtJSON, isRadio: false)
        let secondary = try TDTChannelsClient.parseIPTVOrgM3U(data: m3u)
        let merged = TDTChannelsClient.mergeChannels(primary: primary, secondary: secondary)

        #expect(merged.count == 3)
        let la1 = try #require(merged.first { $0.name == "La 1" })
        #expect(la1.streamURLs.count == 2)

        let telecinco = try #require(merged.first { $0.name == "Telecinco" })
        #expect(telecinco.isWebOnly)
        #expect(telecinco.webURL?.absoluteString == "https://www.telecinco.es/endirecto/")
    }

    // MARK: - Helpers

    private func makeProgram(id: String, title: String, start: TimeInterval, end: TimeInterval) -> XtreamEPGProgram {
        XtreamEPGProgram(
            id: id,
            title: title,
            description: "",
            start: Date(timeIntervalSince1970: start),
            end: Date(timeIntervalSince1970: end),
            channelID: "channel"
        )
    }

    private func makeDefaults() -> (UserDefaults, String) {
        let suite = "lumen.tests.livetv.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ date: Date) {
        self.value = date
    }

    var now: Date {
        get {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            value = newValue
        }
    }
}

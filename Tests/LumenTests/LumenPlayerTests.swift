import Foundation
import Testing
@testable import Lumen
@testable import LumenCore

@Suite("Lumen M3 — Unified player")
struct LumenPlayerTests {
    private let serverID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!

    // MARK: - Plex progress

    @Test("Plex timeline URL uses milliseconds and the requested state")
    func plexTimelineURL() throws {
        let baseURL = try #require(URL(string: "http://media.local:32400"))
        let url = try #require(PlaybackSyncClient.plexTimelineURL(
            baseURL: baseURL,
            token: "plex-secret",
            ratingKey: "42",
            key: "/library/metadata/42",
            state: .playing,
            time: 90.5,
            duration: 5_400
        ))

        #expect(url.path == "/:/timeline")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let query = Dictionary(
            uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") }
        )

        #expect(query["ratingKey"] == "42")
        #expect(query["key"] == "/library/metadata/42")
        #expect(query["state"] == "playing")
        #expect(query["time"] == "90500")
        #expect(query["duration"] == "5400000")
        #expect(query["X-Plex-Token"] == "plex-secret")
        #expect(PlaybackSyncClient.milliseconds(fromSeconds: 1.5) == 1_500)
    }

    @Test("Plex timeline reports paused and stopped states")
    func plexTimelineStates() throws {
        let baseURL = try #require(URL(string: "https://media.local/plex"))
        for state in [PlaybackReportState.paused, .stopped] {
            let url = try #require(PlaybackSyncClient.plexTimelineURL(
                baseURL: baseURL,
                token: "token",
                ratingKey: "7",
                key: "/library/metadata/7",
                state: state,
                time: 0,
                duration: 60
            ))
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let value = components.queryItems?.first(where: { $0.name == "state" })?.value
            #expect(value == state.rawValue)
            #expect(url.path == "/plex/:/timeline")
        }
    }

    // MARK: - Jellyfin progress

    @Test("Jellyfin progress payload converts seconds to 100-nanosecond ticks")
    func jellyfinProgressPayload() throws {
        let data = try #require(PlaybackSyncClient.jellyfinProgressPayload(
            itemID: "jf-1",
            mediaSourceID: "jf-source",
            positionSeconds: 12.345,
            isPaused: true
        ))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(object["ItemId"] as? String == "jf-1")
        #expect(object["MediaSourceId"] as? String == "jf-source")
        #expect((object["PositionTicks"] as? NSNumber)?.int64Value == 123_450_000)
        #expect(object["IsPaused"] as? Bool == true)
        #expect(PlaybackSyncClient.jellyfinTicks(fromSeconds: 1) == 10_000_000)
        #expect(PlaybackSyncClient.jellyfinTicks(fromSeconds: 0.5) == 5_000_000)
    }

    @Test("Jellyfin stopped payload marks the session as not failed")
    func jellyfinStoppedPayload() throws {
        let data = try #require(PlaybackSyncClient.jellyfinStoppedPayload(
            itemID: "jf-2",
            mediaSourceID: "jf-2",
            positionSeconds: 125
        ))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect((object["PositionTicks"] as? NSNumber)?.int64Value == 1_250_000_000)
        #expect(object["Failed"] as? Bool == false)
    }

    // MARK: - Requests

    @Test("VOD requests expose title, source and resume position")
    func vodRequestFormatting() {
        let source = makeSource(id: "plex-copy", serverName: "Salón", resolution: "4K")
        let item = UnifiedMediaItem(
            id: "plex-item-1",
            title: "Blade Runner 2049",
            kind: .movie,
            durationSeconds: 9_840,
            sources: [source]
        )

        let request = PlaybackRequest.vod(
            item: item,
            copy: source,
            startPositionSeconds: 42.5
        )

        #expect(request.id == "vod-plex-copy")
        #expect(!request.isLive)
        #expect(request.title == "Blade Runner 2049")
        #expect(request.subtitle == "Salón · 4K")
        #expect(request.source?.id == "plex-copy")
        #expect(request.startPositionSeconds == 42.5)
        #expect(request.allChannels.isEmpty)
    }

    @Test("Live requests keep the channel list for zapping")
    func liveRequestFormatting() {
        let channels = makeChannels()
        let program = XtreamEPGProgram(
            id: "epg-1",
            title: "Telediario",
            description: "",
            start: Date(timeIntervalSince1970: 1_000),
            end: Date(timeIntervalSince1970: 4_600)
        )
        let request = PlaybackRequest.liveChannel(
            channel: channels[1],
            allChannels: channels,
            nowProgram: program
        )

        #expect(request.id == "live-\(channels[1].cacheKey)")
        #expect(request.isLive)
        #expect(request.title == channels[1].name)
        #expect(request.allChannels.count == 3)
        #expect(request.nowProgram?.title == "Telediario")
        #expect(request.startPositionSeconds == 0)
    }

    // MARK: - Live zapping

    @MainActor
    @Test("Live zapping moves through channels and wraps around")
    func liveZappingWrapsAround() {
        let channels = makeChannels()
        let controller = LumenPlayerController(
            request: .liveChannel(channel: channels[0], allChannels: channels, nowProgram: nil)
        )

        #expect(controller.request.channel?.streamID == 1)

        controller.nextChannel()
        #expect(controller.request.channel?.streamID == 2)

        controller.nextChannel()
        #expect(controller.request.channel?.streamID == 3)

        controller.nextChannel()
        #expect(controller.request.channel?.streamID == 1)

        controller.previousChannel()
        #expect(controller.request.channel?.streamID == 3)

        controller.switchChannel(channels[1])
        #expect(controller.request.channel?.streamID == 2)
        #expect(controller.currentChannelIndex == 1)
    }

    // MARK: - Helpers

    private func makeChannels() -> [XtreamChannel] {
        [
            XtreamChannel(
                streamID: 1,
                name: "La 1",
                categoryID: "10",
                serverID: serverID,
                serverName: "Salón",
                hlsStreamURL: URL(string: "https://tv.local/live/1.m3u8"),
                tsStreamURL: URL(string: "https://tv.local/live/1.ts")
            ),
            XtreamChannel(
                streamID: 2,
                name: "La 2",
                categoryID: "10",
                serverID: serverID,
                serverName: "Salón",
                hlsStreamURL: URL(string: "https://tv.local/live/2.m3u8"),
                tsStreamURL: URL(string: "https://tv.local/live/2.ts")
            ),
            XtreamChannel(
                streamID: 3,
                name: "Antena 3",
                categoryID: "20",
                serverID: serverID,
                serverName: "Salón",
                hlsStreamURL: URL(string: "https://tv.local/live/3.m3u8"),
                tsStreamURL: URL(string: "https://tv.local/live/3.ts")
            )
        ]
    }

    private func makeSource(
        id: String,
        serverName: String,
        resolution: String
    ) -> MediaSourceCopy {
        MediaSourceCopy(
            id: id,
            serverID: serverID,
            serverName: serverName,
            serverKind: .plex,
            itemID: "42",
            streamURL: URL(string: "http://media.local:32400/library/parts/42/file.mkv?X-Plex-Token=secret"),
            resolutionLabel: resolution,
            audioCodecLabel: "TrueHD 7.1",
            videoCodecLabel: "HEVC",
            isHDR: true,
            durationSeconds: 9_840,
            playbackPositionSeconds: 42.5,
            serverBaseURL: URL(string: "http://media.local:32400"),
            accessToken: "secret"
        )
    }
}

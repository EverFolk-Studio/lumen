import Foundation
import LumenCore
import Observation

enum TDTMediaKind: String, CaseIterable, Identifiable {
    case tv
    case radio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tv: return "TV"
        case .radio: return "Radios"
        }
    }
}

/// Manages Spanish TDT channels (TDTChannels + iptv-org merged), Radios, and TDT EPG.
@MainActor
@Observable
final class TDTViewModel {
    private static let favoritesKey = "lumen.tdt.favorites"

    @ObservationIgnored private let client = TDTChannelsClient()

    var channels: [TDTChannel] = []
    var radioChannels: [TDTChannel] = []
    var epgByID: [String: [XtreamEPGProgram]] = [:]
    var favoriteIDs: Set<String> = []
    var mediaKind: TDTMediaKind = .tv
    var selectedAmbit: String?
    var showsFavoritesOnly = false
    var searchText = ""
    var isLoading = false
    var errorMessage: String?

    init() {
        let saved = UserDefaults.standard.stringArray(forKey: Self.favoritesKey) ?? []
        favoriteIDs = Set(saved)
    }

    private var activePool: [TDTChannel] {
        mediaKind == .tv ? channels : radioChannels
    }

    var ambits: [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for channel in activePool where !channel.ambit.isEmpty {
            if seen.insert(channel.ambit).inserted {
                result.append(channel.ambit)
            }
        }
        return result
    }

    var filteredChannels: [TDTChannel] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return activePool.filter { channel in
            if showsFavoritesOnly && !favoriteIDs.contains(channel.id) {
                return false
            }
            if let selectedAmbit, channel.ambit != selectedAmbit {
                return false
            }
            if !query.isEmpty {
                return channel.name.localizedCaseInsensitiveContains(query)
                    || channel.ambit.localizedCaseInsensitiveContains(query)
            }
            return true
        }
    }

    func load(forceRefresh: Bool = false) async {
        if isLoading && !forceRefresh { return }
        if !forceRefresh && !channels.isEmpty { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let payload = try await client.fetchAll(forceRefresh: forceRefresh)
            channels = payload.tvChannels
            radioChannels = payload.radioChannels
            epgByID = payload.epgByID
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleFavorite(_ channel: TDTChannel) {
        if favoriteIDs.contains(channel.id) {
            favoriteIDs.remove(channel.id)
        } else {
            favoriteIDs.insert(channel.id)
        }
        UserDefaults.standard.set(Array(favoriteIDs).sorted(), forKey: Self.favoritesKey)
    }

    func isFavorite(_ channel: TDTChannel) -> Bool {
        favoriteIDs.contains(channel.id)
    }

    func nowAndNext(for channel: TDTChannel, at date: Date = .now) -> (now: XtreamEPGProgram?, next: XtreamEPGProgram?) {
        guard let epgID = channel.epgID, let programs = epgByID[epgID] else {
            return (nil, nil)
        }
        let now = programs.first { $0.start <= date && date < $0.end }
        let next = programs.first { $0.start > date }
        return (now, next)
    }

    /// Bridges stream-backed TDT channels to `XtreamChannel` with all failover URLs preserved.
    func playbackRequest(for channel: TDTChannel) -> PlaybackRequest? {
        guard channel.primaryURL != nil else { return nil }
        let playable = channels.compactMap { Self.asXtreamChannel($0) }
        guard let mapped = Self.asXtreamChannel(channel) else { return nil }
        return .liveChannel(
            channel: mapped,
            allChannels: playable,
            nowProgram: nowAndNext(for: channel).now
        )
    }

    private static func asXtreamChannel(_ tdt: TDTChannel) -> XtreamChannel? {
        guard let primary = tdt.primaryURL else { return nil }
        let fallbacks = Array(tdt.streamURLs.dropFirst())
        return XtreamChannel(
            streamID: abs(tdt.id.hashValue),
            name: tdt.name,
            streamIconURL: tdt.logoURL,
            epgChannelID: tdt.epgID,
            categoryID: tdt.ambit,
            serverID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            serverName: "TDT España",
            hlsStreamURL: primary,
            tsStreamURL: fallbacks.first,
            fallbackStreamURLs: fallbacks
        )
    }
}

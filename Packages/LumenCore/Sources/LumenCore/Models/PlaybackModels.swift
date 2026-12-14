import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// One request to open the unified player, either for a VOD copy or a live channel.
public enum PlaybackRequest: Identifiable, Hashable, Sendable {
    case vod(item: UnifiedMediaItem, copy: MediaSourceCopy, startPositionSeconds: TimeInterval)
    case liveChannel(channel: XtreamChannel, allChannels: [XtreamChannel], nowProgram: XtreamEPGProgram?)

    public var id: String {
        switch self {
        case .vod(_, let copy, _):
            return "vod-\(copy.id)"
        case .liveChannel(let channel, _, _):
            return "live-\(channel.cacheKey)"
        }
    }

    public var isLive: Bool {
        if case .liveChannel = self { return true }
        return false
    }

    public var title: String {
        switch self {
        case .vod(let item, _, _):
            return item.title
        case .liveChannel(let channel, _, _):
            return channel.name
        }
    }

    public var subtitle: String? {
        switch self {
        case .vod(_, let copy, _):
            let parts = [copy.serverName, copy.resolutionLabel].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        case .liveChannel(let channel, _, _):
            return channel.serverName.isEmpty ? nil : channel.serverName
        }
    }

    public var item: UnifiedMediaItem? {
        if case .vod(let item, _, _) = self { return item }
        return nil
    }

    public var source: MediaSourceCopy? {
        if case .vod(_, let copy, _) = self { return copy }
        return nil
    }

    public var channel: XtreamChannel? {
        if case .liveChannel(let channel, _, _) = self { return channel }
        return nil
    }

    public var allChannels: [XtreamChannel] {
        if case .liveChannel(_, let channels, _) = self { return channels }
        return []
    }

    public var nowProgram: XtreamEPGProgram? {
        if case .liveChannel(_, _, let program) = self { return program }
        return nil
    }

    public var startPositionSeconds: TimeInterval {
        switch self {
        case .vod(_, _, let start):
            return max(0, start)
        case .liveChannel:
            return 0
        }
    }

    public func replacingChannel(
        _ channel: XtreamChannel,
        nowProgram: XtreamEPGProgram? = nil
    ) -> PlaybackRequest {
        guard case .liveChannel(_, let channels, _) = self else { return self }
        return .liveChannel(channel: channel, allChannels: channels, nowProgram: nowProgram)
    }

    public func replacingCopy(
        _ copy: MediaSourceCopy,
        startPositionSeconds: TimeInterval
    ) -> PlaybackRequest {
        guard case .vod(let item, _, _) = self else { return self }
        return .vod(item: item, copy: copy, startPositionSeconds: max(0, startPositionSeconds))
    }
}

// MARK: - Tracks

/// A player audio track exposed to the custom HUD.
public struct LumenAudioTrack: Identifiable, Hashable, Sendable {
    public let id: Int32
    public let name: String
    public let languageCode: String?
    public let isDefault: Bool

    public init(id: Int32, name: String, languageCode: String?, isDefault: Bool) {
        self.id = id
        self.name = name
        self.languageCode = languageCode
        self.isDefault = isDefault
    }

    public var displayName: String {
        let language = languageCode?.uppercased()
        let parts: [String] = [name, language].compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        return parts.isEmpty ? "Pista \(id)" : parts.joined(separator: " · ")
    }
}

/// A player subtitle track exposed to the custom HUD.
public struct LumenSubtitleTrack: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let languageCode: String?
    public let isImage: Bool

    public init(id: String, name: String, languageCode: String?, isImage: Bool) {
        self.id = id
        self.name = name
        self.languageCode = languageCode
        self.isImage = isImage
    }

    public var displayName: String {
        let language = languageCode?.uppercased()
        let parts: [String] = [name, language].compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        return parts.isEmpty ? "Subtítulo" : parts.joined(separator: " · ")
    }
}

// MARK: - Stats for Nerds

/// Snapshot rendered in the compact *Stats for Nerds* overlay.
public struct PlayerStatsSnapshot: Hashable, Sendable {
    public var videoCodec: String?
    public var audioCodec: String?
    public var width: Int
    public var height: Int
    public var fps: Double
    public var videoBitrate: Int
    public var audioBitrate: Int
    public var droppedFrames: Int
    public var networkSpeed: Double
    public var playerEngine: String
    public var serverName: String
    public var isLive: Bool

    public init(
        videoCodec: String?,
        audioCodec: String?,
        width: Int,
        height: Int,
        fps: Double,
        videoBitrate: Int,
        audioBitrate: Int,
        droppedFrames: Int,
        networkSpeed: Double,
        playerEngine: String,
        serverName: String,
        isLive: Bool
    ) {
        self.videoCodec = videoCodec
        self.audioCodec = audioCodec
        self.width = width
        self.height = height
        self.fps = fps
        self.videoBitrate = videoBitrate
        self.audioBitrate = audioBitrate
        self.droppedFrames = droppedFrames
        self.networkSpeed = networkSpeed
        self.playerEngine = playerEngine
        self.serverName = serverName
        self.isLive = isLive
    }

    public static let empty = PlayerStatsSnapshot(
        videoCodec: nil,
        audioCodec: nil,
        width: 0,
        height: 0,
        fps: 0,
        videoBitrate: 0,
        audioBitrate: 0,
        droppedFrames: 0,
        networkSpeed: 0,
        playerEngine: "KSPlayer",
        serverName: "",
        isLive: false
    )

    public var resolutionLabel: String? {
        guard width > 0, height > 0 else { return nil }
        return "\(width) × \(height)"
    }

    public var fpsLabel: String? {
        guard fps > 0, fps.isFinite else { return nil }
        return String(format: "%.2f fps", fps)
    }

    public var videoBitrateLabel: String? {
        Self.bitrateLabel(videoBitrate)
    }

    public var audioBitrateLabel: String? {
        Self.bitrateLabel(audioBitrate)
    }

    public var networkSpeedLabel: String? {
        guard networkSpeed > 0, networkSpeed.isFinite else { return nil }
        return String(format: "%.1f KB/s", networkSpeed)
    }

    private static func bitrateLabel(_ value: Int) -> String? {
        guard value > 0 else { return nil }
        let mbps = Double(value) / 1_000_000
        if mbps >= 1 {
            return String(format: "%.1f Mbps", mbps)
        }
        return String(format: "%.0f kbps", Double(value) / 1_000)
    }
}

// MARK: - Subtitle appearance

public enum SubtitleTextColor: String, CaseIterable, Identifiable, Sendable {
    case white
    case yellow
    case cyan
    case black

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .white: return "Blanco"
        case .yellow: return "Amarillo"
        case .cyan: return "Cian"
        case .black: return "Negro"
        }
    }

#if canImport(UIKit)
    public var uiColor: UIColor {
        switch self {
        case .white: return .white
        case .yellow: return UIColor(red: 0.98, green: 0.82, blue: 0.24, alpha: 1)
        case .cyan: return UIColor(red: 0.36, green: 0.92, blue: 0.98, alpha: 1)
        case .black: return .black
        }
    }
#endif
}

public struct SubtitleAppearance: Hashable, Sendable {
    public var fontSize: Double = 22
    public var textColor: SubtitleTextColor = .white
    public var outlineWidth: Double = 1.5
    public var backgroundOpacity: Double = 0.45
    public var isBold: Bool = false

    public static let `default` = SubtitleAppearance()
}

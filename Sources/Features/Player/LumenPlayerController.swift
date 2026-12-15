import LumenCore
import AVFoundation
import Foundation
import Observation
import SwiftUI
import UIKit
@preconcurrency import KSPlayer

/// Owns a single KSPlayer session and exposes everything the custom SwiftUI
/// HUD needs: transport, tracks, live zapping, stats and progress sync.
@MainActor
@Observable
final class LumenPlayerController {
    // MARK: - Public state

    private(set) var request: PlaybackRequest
    private(set) var isStarted = false

    var isPlaying = false
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var isBuffering = false
    var errorMessage: String?

    var audioTracks: [LumenAudioTrack] = []
    var subtitleTracks: [LumenSubtitleTrack] = []
    var selectedAudioTrackID: Int32?
    var selectedSubtitleTrackID: String?

    var statsSnapshot: PlayerStatsSnapshot = .empty
    var rate: Double = 1.0
    var isFilling = false
    var isPictureInPictureActive = false
    var liveStreamFormat: XtreamStreamFormat = .hls
    var subtitleAppearance: SubtitleAppearance = .default

    var currentChannel: XtreamChannel? { request.channel }

    var currentChannelIndex: Int? {
        guard let channel = request.channel else { return nil }
        let channels = request.allChannels
        return channels.firstIndex(where: { $0.id == channel.id })
    }

    var canZapChannels: Bool {
        !request.isLive || request.allChannels.count > 1
    }

    var isLive: Bool { request.isLive }

    var expectedDuration: TimeInterval {
        if let copy = request.source {
            return copy.durationSeconds ?? request.item?.durationSeconds ?? 0
        }
        return 0
    }

    // MARK: - Dependencies

    @ObservationIgnored private var syncClient: PlaybackSyncClient?
    @ObservationIgnored private var playerLayer: KSPlayerLayer?
    @ObservationIgnored private weak var containerView: UIView?
    @ObservationIgnored private var playerHostView: UIView?
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    @ObservationIgnored private var statsTask: Task<Void, Never>?
    @ObservationIgnored private var liveFallbackURLs: [(format: XtreamStreamFormat, url: URL)] = []
    @ObservationIgnored private var autoPlayOnReady = false
    @ObservationIgnored private var hasConfiguredPlayerTypes = false
    @ObservationIgnored private var lastReportedSecond: Int = -1
    @ObservationIgnored private var isApplyingRemoteSync = false

    // MARK: - Init

    init(
        request: PlaybackRequest,
        syncClient: PlaybackSyncClient? = nil,
        startImmediately: Bool = false
    ) {
        self.request = request
        self.syncClient = syncClient ?? request.source.flatMap { PlaybackSyncClient(source: $0) }
        self.duration = request.source?.durationSeconds ?? request.item?.durationSeconds ?? 0
        WatchPartySession.shared.onRemoteSync = { [weak self] event in
            self?.applyRemoteWatchPartySync(event)
        }
        if startImmediately {
            start()
        }
    }

    // MARK: - Lifecycle

    func start() {
        guard !isStarted else { return }
        isStarted = true
        configureAudioSession()
        configurePlayerTypes()
        applySubtitleAppearance(subtitleAppearance)
        loadRequest(request, resumeAt: request.startPositionSeconds)
        startProgressLoop()
        startStatsLoop()
    }

    func stop() {
        guard isStarted || playerLayer != nil else { return }
        isStarted = false
        syncProgress(.stopped)
        progressTask?.cancel()
        statsTask?.cancel()
        progressTask = nil
        statsTask = nil
        playerLayer?.pause()
        playerLayer?.stop()
        playerLayer = nil
        detachHostView()
        isPlaying = false
        isBuffering = false
        isPictureInPictureActive = false
        deactivateAudioSession()
    }

    // MARK: - Transport

    func playPause() {
        guard let layer = playerLayer else {
            retry()
            return
        }
        configureAudioSession()
        if layer.player.isPlaying {
            layer.pause()
            isPlaying = false
            syncProgress(.paused)
            if !isApplyingRemoteSync {
                WatchPartySession.shared.sendSync(action: .pause, positionSeconds: currentTime)
            }
        } else {
            layer.play()
            isPlaying = true
            syncProgress(.playing)
            if !isApplyingRemoteSync {
                WatchPartySession.shared.sendSync(action: .play, positionSeconds: currentTime)
            }
        }
    }

    func play() {
        guard let layer = playerLayer else { return }
        configureAudioSession()
        layer.play()
        isPlaying = true
        syncProgress(.playing)
        if !isApplyingRemoteSync {
            WatchPartySession.shared.sendSync(action: .play, positionSeconds: currentTime)
        }
    }

    func pause() {
        guard let layer = playerLayer else { return }
        layer.pause()
        isPlaying = false
        syncProgress(.paused)
        if !isApplyingRemoteSync {
            WatchPartySession.shared.sendSync(action: .pause, positionSeconds: currentTime)
        }
    }

    func seek(to time: TimeInterval) {
        guard let layer = playerLayer else { return }
        let upperBound = duration > 0 ? duration : expectedDuration
        let target = min(max(time, 0), upperBound > 0 ? upperBound : time)
        currentTime = target
        layer.seek(time: target, autoPlay: true) { _ in }
        syncProgress(.playing)
        if !isApplyingRemoteSync {
            WatchPartySession.shared.sendSync(action: .seek, positionSeconds: target)
        }
    }

    private func applyRemoteWatchPartySync(_ event: WatchPartySyncEvent) {
        guard let layer = playerLayer else { return }
        isApplyingRemoteSync = true
        defer { isApplyingRemoteSync = false }

        if abs(currentTime - event.positionSeconds) > 1.5 {
            currentTime = event.positionSeconds
            layer.seek(time: event.positionSeconds, autoPlay: event.isPlaying) { _ in }
        }
        if event.isPlaying, !isPlaying {
            configureAudioSession()
            layer.play()
            isPlaying = true
        } else if !event.isPlaying, isPlaying {
            layer.pause()
            isPlaying = false
        }
    }

    func skip(by interval: TimeInterval) {
        seek(to: currentTime + interval)
    }

    func setRate(_ newRate: Double) {
        let clamped = min(max(newRate, 0.5), 2.0)
        rate = clamped
        playerLayer?.player.playbackRate = Float(clamped)
    }

    func toggleAspectFill() {
        isFilling.toggle()
        applyAspectMode()
    }

    func togglePictureInPicture() {
        guard let pip = playerLayer?.player.pipController else { return }
        configureAudioSession()
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
            isPictureInPictureActive = false
        } else {
            pip.startPictureInPicture()
            isPictureInPictureActive = true
        }
    }

    func retry() {
        errorMessage = nil
        if request.isLive {
            loadLiveChannel()
        } else {
            loadRequest(request, resumeAt: currentTime)
        }
    }

    // MARK: - Tracks

    func selectAudioTrack(id: Int32) {
        guard let player = playerLayer?.player,
              let track = player.tracks(mediaType: .audio).first(where: { $0.trackID == id }) else {
            return
        }
        player.select(track: track)
        selectedAudioTrackID = id
    }

    func selectSubtitleTrack(id: String?) {
        guard let player = playerLayer?.player else { return }
        let tracks = player.tracks(mediaType: .subtitle)
        guard let id else {
            for track in tracks where track.isEnabled {
                track.isEnabled = false
            }
            selectedSubtitleTrackID = nil
            return
        }
        guard let track = tracks.first(where: { String($0.trackID) == id }) else {
            return
        }
        player.select(track: track)
        selectedSubtitleTrackID = id
    }

    func applySubtitleAppearance(_ appearance: SubtitleAppearance) {
        subtitleAppearance = appearance
        SubtitleModel.textFontSize = CGFloat(appearance.fontSize)
        SubtitleModel.textColor = Color(appearance.textColor.uiColor)
        SubtitleModel.textBackgroundColor = Color.black.opacity(appearance.backgroundOpacity)
        SubtitleModel.textBold = appearance.isBold
    }

    // MARK: - Live zapping

    func nextChannel() {
        guard let channel = request.channel else { return }
        let channels = request.allChannels
        guard !channels.isEmpty else { return }
        let index = channels.firstIndex(where: { $0.id == channel.id }) ?? 0
        let next = channels[(index + 1) % channels.count]
        switchChannel(next)
    }

    func previousChannel() {
        guard let channel = request.channel else { return }
        let channels = request.allChannels
        guard !channels.isEmpty else { return }
        let index = channels.firstIndex(where: { $0.id == channel.id }) ?? 0
        let previous = channels[(index - 1 + channels.count) % channels.count]
        switchChannel(previous)
    }

    func switchChannel(_ channel: XtreamChannel, nowProgram: XtreamEPGProgram? = nil) {
        guard request.isLive else { return }
        let updated = request.replacingChannel(channel, nowProgram: nowProgram)
        resetForNewRequest(updated)
        request = updated
        if isStarted {
            loadLiveChannel()
        }
    }

    func switchCopy(_ copy: MediaSourceCopy) {
        guard !request.isLive else { return }
        let resume = currentTime > 1 ? currentTime : (copy.playbackPositionSeconds ?? 0)
        syncProgress(.stopped)
        let updated = request.replacingCopy(copy, startPositionSeconds: resume)
        resetForNewRequest(updated)
        request = updated
        syncClient = PlaybackSyncClient(source: copy)
        if isStarted {
            loadRequest(updated, resumeAt: resume)
        }
    }

    // MARK: - Player view bridging

    func makePlayerView() -> UIView {
        if let containerView {
            return containerView
        }
        let container = UIView()
        container.backgroundColor = .black
        container.clipsToBounds = true
        containerView = container
        attachHostViewIfNeeded()
        return container
    }

    func updatePlayerView(_ view: UIView) {
        containerView = view
        attachHostViewIfNeeded()
        if let host = playerHostView {
            host.frame = view.bounds
        }
    }

    func dismantlePlayerView() {
        stop()
    }

    // MARK: - Loading

    private func configurePlayerTypes() {
        guard !hasConfiguredPlayerTypes else { return }
        hasConfiguredPlayerTypes = true
        KSOptions.firstPlayerType = KSAVPlayer.self
        KSOptions.secondPlayerType = KSMEPlayer.self
        KSOptions.isSecondOpen = true
    }

    private func loadRequest(_ target: PlaybackRequest, resumeAt: TimeInterval) {
        request = target
        syncClient = target.source.flatMap { PlaybackSyncClient(source: $0) }
        resetForNewRequest(target)

        switch target {
        case .vod(_, let copy, _):
            guard let url = copy.streamURL else {
                errorMessage = "Esta copia no tiene una URL de reproducción directa."
                return
            }
            installPlayer(url: url, isLive: false, resumeAt: resumeAt)
        case .liveChannel:
            loadLiveChannel()
        }
    }

    private func loadLiveChannel() {
        guard let channel = request.channel else { return }
        resetForNewRequest(request)

        var candidates: [(format: XtreamStreamFormat, url: URL)] = []
        if let hls = channel.hlsStreamURL {
            candidates.append((.hls, hls))
        }
        if let ts = channel.tsStreamURL {
            candidates.append((.ts, ts))
        }
        for extra in channel.fallbackStreamURLs where !candidates.contains(where: { $0.url == extra }) {
            let fmt: XtreamStreamFormat = extra.pathExtension.lowercased() == "ts" ? .ts : .hls
            candidates.append((fmt, extra))
        }
        guard let first = candidates.first else {
            errorMessage = "Este canal no tiene una señal HLS o TS disponible."
            return
        }

        liveFallbackURLs = Array(candidates.dropFirst())
        liveStreamFormat = first.format
        installPlayer(url: first.url, isLive: true, resumeAt: 0)
    }

    private func installPlayer(url: URL, isLive: Bool, resumeAt: TimeInterval) {
        playerLayer?.pause()
        playerLayer?.stop()
        detachHostView()
        playerLayer = nil

        let isTS = isLive && url.pathExtension.lowercased() == "ts"
        KSOptions.firstPlayerType = isTS ? KSMEPlayer.self : KSAVPlayer.self
        let options = makeOptions(isLive: isLive, resumeAt: resumeAt)
        let layer = KSPlayerLayer(url: url, options: options, delegate: self)
        playerLayer = layer
        autoPlayOnReady = true
        isBuffering = true
        isPlaying = false
        errorMessage = nil
        layer.prepareToPlay()
        attachHostViewIfNeeded()
        applyAspectMode()
    }

    private func makeOptions(isLive: Bool, resumeAt: TimeInterval) -> KSOptions {
        let options = KSOptions()
        options.isSecondOpen = true
        options.hardwareDecode = true
        options.startPlayTime = resumeAt
        options.startPlayRate = Float(rate)
        options.preferredForwardBufferDuration = isLive ? 1.0 : 20
        options.maxBufferDuration = isLive ? 4.0 : 60
        options.isAccurateSeek = !isLive
        options.registerRemoteControll = true
        options.canStartPictureInPictureAutomaticallyFromInline = true
        options.autoSelectEmbedSubtitle = false
        return options
    }

    private func resetForNewRequest(_ target: PlaybackRequest) {
        currentTime = 0
        duration = target.source?.durationSeconds ?? target.item?.durationSeconds ?? 0
        isBuffering = target.source?.streamURL != nil || target.channel != nil
        isPlaying = false
        isPictureInPictureActive = false
        errorMessage = nil
        audioTracks = []
        subtitleTracks = []
        selectedAudioTrackID = nil
        selectedSubtitleTrackID = nil
        statsSnapshot = .empty
        statsSnapshot.serverName = target.source?.serverName ?? target.channel?.serverName ?? ""
        statsSnapshot.isLive = target.isLive
        lastReportedSecond = -1
    }

    private func attemptLiveFallback() -> Bool {
        guard request.isLive, let fallback = liveFallbackURLs.first else { return false }
        liveFallbackURLs.removeFirst()
        liveStreamFormat = fallback.format
        installPlayer(url: fallback.url, isLive: true, resumeAt: 0)
        return true
    }

    private func handlePlaybackFailure(_ error: Error?) {
        if attemptLiveFallback() {
            return
        }
        errorMessage = error?.localizedDescription
            ?? "No se pudo reproducir este contenido."
        isBuffering = false
        isPlaying = false
    }

    // MARK: - Host view

    private func attachHostViewIfNeeded() {
        guard let container = containerView, let layer = playerLayer else { return }
        if let host = playerHostView, host.superview === container {
            return
        }

        playerHostView?.removeFromSuperview()
        guard let host = layer.player.view else { return }
        host.translatesAutoresizingMaskIntoConstraints = false
        host.backgroundColor = UIColor.black
        container.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            host.topAnchor.constraint(equalTo: container.topAnchor),
            host.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        playerHostView = host
    }

    private func detachHostView() {
        playerHostView?.removeFromSuperview()
        playerHostView = nil
    }

    private func applyAspectMode() {
        playerLayer?.player.contentMode = isFilling ? .scaleAspectFill : .scaleAspectFit
    }

    // MARK: - Tracks & stats

    private func refreshTracks() {
        guard let player = playerLayer?.player else { return }

        let audio = player.tracks(mediaType: .audio)
        audioTracks = audio.enumerated().map { index, track in
            LumenAudioTrack(
                id: track.trackID,
                name: track.name,
                languageCode: track.languageCode,
                isDefault: track.isEnabled || index == 0
            )
        }
        if selectedAudioTrackID == nil {
            selectedAudioTrackID = audio.first(where: { $0.isEnabled })?.trackID ?? audio.first?.trackID
        }

        let subtitles = player.tracks(mediaType: .subtitle)
        subtitleTracks = subtitles.map { track in
            LumenSubtitleTrack(
                id: String(track.trackID),
                name: track.name,
                languageCode: track.languageCode,
                isImage: track.isImageSubtitle
            )
        }
        selectedSubtitleTrackID = subtitles.first(where: { $0.isEnabled }).map { String($0.trackID) }
    }

    private func refreshStats() {
        guard let layer = playerLayer else { return }
        let player = layer.player
        let info = player.dynamicInfo
        let size = player.naturalSize
        let fps = Double(player.nominalFrameRate) > 0 ? Double(player.nominalFrameRate) : Double(info?.displayFPS ?? 0)
        let videoCodec = player.tracks(mediaType: .video).first(where: { $0.isEnabled })?.name
        let audioCodec = player.tracks(mediaType: .audio).first(where: { $0.isEnabled })?.name

        statsSnapshot = PlayerStatsSnapshot(
            videoCodec: videoCodec,
            audioCodec: audioCodec,
            width: Int(size.width.rounded()),
            height: Int(size.height.rounded()),
            fps: fps,
            videoBitrate: info?.videoBitrate ?? 0,
            audioBitrate: info?.audioBitrate ?? 0,
            droppedFrames: Int(info?.droppedVideoFrameCount ?? 0),
            networkSpeed: 0,
            playerEngine: String(describing: type(of: player)),
            serverName: request.source?.serverName ?? request.channel?.serverName ?? "",
            isLive: request.isLive
        )
        isPictureInPictureActive = player.pipController?.isPictureInPictureActive ?? false
        if isBuffering, player.isReadyToPlay {
            isBuffering = false
        }
    }

    // MARK: - Loops

    private func startStatsLoop() {
        statsTask?.cancel()
        statsTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled else { return }
                self.refreshStats()
                if self.audioTracks.isEmpty {
                    self.refreshTracks()
                }
            }
        }
    }

    private func startProgressLoop() {
        progressTask?.cancel()
        guard !request.isLive else { return }
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard let self, !Task.isCancelled else { return }
                guard self.isPlaying else { continue }
                self.syncProgress(.playing)
            }
        }
    }

    private func syncProgress(_ state: PlaybackReportState) {
        guard case .vod(let item, let copy, _) = request,
              let client = syncClient else {
            return
        }
        let position = max(0, currentTime)
        let total = duration > 0 ? duration : (copy.durationSeconds ?? item.durationSeconds ?? 0)
        let rounded = Int(position.rounded())
        if state == .playing {
            guard rounded != lastReportedSecond else { return }
            lastReportedSecond = rounded
        }

        Task {
            switch copy.serverKind {
            case .plex:
                await client.reportPlexProgress(
                    ratingKey: copy.itemID,
                    key: "/library/metadata/\(copy.itemID)",
                    state: state,
                    time: position,
                    duration: total
                )
            case .jellyfin:
                if state == .stopped {
                    await client.reportJellyfinStopped(
                        itemID: copy.itemID,
                        mediaSourceID: nil,
                        positionSeconds: position
                    )
                } else {
                    await client.reportJellyfinProgress(
                        itemID: copy.itemID,
                        mediaSourceID: nil,
                        positionSeconds: position,
                        isPaused: state == .paused
                    )
                }
            case .audiobookshelf, .xtream, .seerr:
                break
            }
        }
    }

    // MARK: - Audio session

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(
            .playback,
            mode: .moviePlayback,
            options: [.allowAirPlay, .allowBluetoothA2DP]
        )
        try? session.setActive(true)
    }

    private func deactivateAudioSession() {
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }
}

// MARK: - KSPlayerLayerDelegate

extension LumenPlayerController: KSPlayerLayerDelegate {
    func player(layer: KSPlayerLayer, state: KSPlayerState) {
        switch state {
        case .readyToPlay:
            isBuffering = false
            errorMessage = nil
            duration = layer.player.duration > 0 ? layer.player.duration : expectedDuration
            refreshTracks()
            refreshStats()
            if autoPlayOnReady {
                autoPlayOnReady = false
                layer.play()
                isPlaying = true
                syncProgress(.playing)
            }
        case .preparing, .buffering:
            isBuffering = true
        case .bufferFinished:
            isBuffering = false
            isPlaying = layer.player.isPlaying
        case .paused:
            isBuffering = false
            isPlaying = false
            syncProgress(.paused)
        case .playedToTheEnd:
            isBuffering = false
            isPlaying = false
            currentTime = duration
            syncProgress(.stopped)
        case .error:
            handlePlaybackFailure(nil)
        case .initialized:
            break
        @unknown default:
            break
        }
    }

    func player(layer: KSPlayerLayer, currentTime: TimeInterval, totalTime: TimeInterval) {
        guard layer === playerLayer else { return }
        self.currentTime = currentTime
        if totalTime > 0 {
            duration = totalTime
        }
        isPlaying = layer.player.isPlaying
        if layer.player.loadState == .loading {
            isBuffering = true
        }
    }

    func player(layer: KSPlayerLayer, finish error: (any Error)?) {
        guard layer === playerLayer else { return }
        if let error {
            handlePlaybackFailure(error)
        } else {
            isPlaying = false
            syncProgress(.stopped)
        }
    }

    func player(layer: KSPlayerLayer, bufferedCount: Int, consumeTime: TimeInterval) {
        guard layer === playerLayer else { return }
        if bufferedCount > 0 {
            isBuffering = false
        }
    }
}

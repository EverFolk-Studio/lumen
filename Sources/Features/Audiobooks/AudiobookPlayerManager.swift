import LumenCore
import Foundation
import AVFoundation
import MediaPlayer
import Combine

/// Observable manager for audiobook playback using AVPlayer with background audio support,
/// remote commands, now playing info, chapters, bookmarks, and sleep timer.
@MainActor
@Observable
final class AudiobookPlayerManager: Sendable {
    // MARK: - Public State

    private(set) var currentAudiobook: AudiobookItem?
    private(set) var session: AudiobookPlaybackSession?
    private(set) var isPlaying = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    private(set) var playbackRate: Float = 1.0
    private(set) var chapters: [AudiobookChapter] = []
    private(set) var currentChapter: AudiobookChapter?
    private(set) var bookmarks: [AudiobookBookmark] = []
    private(set) var sleepTimerRemainingSeconds: Int?
    var isPresentedFullScreen = false
    private(set) var errorMessage: String?

    // Available playback rates
    let availablePlaybackRates: [Float] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    // MARK: - Private Properties

    private var player: AVPlayer?
    private var timeObserverToken: Any?
    private var progressSyncTimer: Timer?
    private var sleepTimer: Timer?
    private var fadeOutTimer: Timer?
    private var lastSyncedTime: Double = 0
    private var currentTrackIndex: Int = 0
    private var serverBaseURL: URL?
    private var serverToken: String?
    private var sessionID: String?
    private var cachedArtwork: (url: URL, image: UIImage)?
    private let playbackClient: AudiobookshelfPlaybackClient
    private let deviceId: String

    // MARK: - Initialization

    init() {
        self.deviceId = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        self.playbackClient = AudiobookshelfPlaybackClient(
            baseURL: URL(string: "about:blank")!,
            token: "",
            deviceId: deviceId
        )
        configureAudioSession()
        configureRemoteCommands()
    }

    // MARK: - Public API

    /// Starts playback of an audiobook from an Audiobookshelf server.
    /// - Parameters:
    ///   - audiobook: The audiobook to play.
    ///   - serverBaseURL: Server base URL (e.g., "https://abs.example.com").
    ///   - token: Bearer token for authentication.
    ///   - startTime: Optional start time in seconds (for resuming).
    func play(
        audiobook: AudiobookItem,
        serverBaseURL: URL,
        token: String,
        startTime: Double? = nil
    ) async {
        do {
            self.serverBaseURL = serverBaseURL
            self.serverToken = token
            self.currentAudiobook = audiobook

            // Create a new playback client with correct server details
            let client = AudiobookshelfPlaybackClient(
                baseURL: serverBaseURL,
                token: token,
                deviceId: deviceId
            )

            // Start playback session (fall back to expanded item details if /play fails)
            var playbackSession: AudiobookPlaybackSession
            if let started = try? await client.startPlaybackSession(itemID: audiobook.id) {
                playbackSession = started
                if playbackSession.resolvedChapters.isEmpty,
                   let detailed = try? await client.fetchItemDetails(itemID: audiobook.id),
                   !detailed.resolvedChapters.isEmpty {
                    playbackSession = AudiobookPlaybackSession(
                        id: started.id,
                        libraryItemID: started.libraryItemID,
                        audioTracks: started.audioTracks.isEmpty ? detailed.audioTracks : started.audioTracks,
                        chapters: detailed.resolvedChapters,
                        currentTimeSeconds: started.currentTimeSeconds,
                        durationSeconds: started.durationSeconds,
                        bookmarks: started.bookmarks.isEmpty ? detailed.bookmarks : started.bookmarks,
                        mediaProgress: started.mediaProgress ?? detailed.mediaProgress,
                        mediaMetadata: started.mediaMetadata ?? detailed.mediaMetadata
                    )
                }
            } else {
                playbackSession = try await client.fetchItemDetails(itemID: audiobook.id)
            }
            self.session = playbackSession
            self.sessionID = playbackSession.id
            self.chapters = playbackSession.resolvedChapters
            self.bookmarks = playbackSession.bookmarks
            self.duration = playbackSession.totalDuration

            configureAudioSession()

            // Configure player with target track
            await configurePlayer(with: playbackSession, startTime: startTime ?? playbackSession.currentTimeSeconds)

            // Update now playing info
            updateNowPlayingInfo()

            // Start progress sync timer
            startProgressSyncTimer()

            errorMessage = nil
        } catch {
            if self.player == nil {
                self.currentAudiobook = nil
            }
            errorMessage = "No se pudo iniciar la reproducción: \(error.localizedDescription)"
        }
    }

    /// Toggles play/pause state.
    func togglePlayPause() {
        guard player != nil else { return }
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    /// Resumes playback.
    func play() {
        configureAudioSession()
        player?.play()
        player?.rate = playbackRate
        isPlaying = true
        updateNowPlayingInfo()
        MPNowPlayingInfoCenter.default().playbackState = .playing
    }

    private func makePlayerItem(url: URL, token: String) -> AVPlayerItem {
        let headers = ["Authorization": "Bearer \(token)"]
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        return AVPlayerItem(asset: asset)
    }

    /// Pauses playback.
    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlayingInfo()
        MPNowPlayingInfoCenter.default().playbackState = .paused
        Task { await syncProgressNow() }
    }

    /// Stops playback completely and clears state.
    func stop() {
        pause()
        invalidateTimers()
        player?.replaceCurrentItem(with: nil)
        player = nil
        currentAudiobook = nil
        session = nil
        sessionID = nil
        serverBaseURL = nil
        serverToken = nil
        currentTime = 0
        duration = 0
        chapters = []
        currentChapter = nil
        bookmarks = []
        cancelSleepTimer()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    /// Seeks to a specific global time (seconds from start of book).
    func seek(to globalTime: Double) {
        guard let session = session else { return }
        let clampedTime = max(0, min(globalTime, session.totalDuration))

        // Find track and local time
        if let mapping = session.mapGlobalTimeToTrack(clampedTime) {
            seekToTrack(index: mapping.trackIndex, localTime: mapping.localTime)
        }

        currentTime = clampedTime
        updateCurrentChapter(for: clampedTime)
        updateNowPlayingInfo()
    }

    /// Skips forward by 30 seconds.
    func skipForward(_ seconds: Double = 30) {
        seek(to: currentTime + seconds)
    }

    /// Skips backward by 15 seconds.
    func skipBackward(_ seconds: Double = 15) {
        seek(to: currentTime - seconds)
    }

    /// Selects a specific chapter to play.
    func selectChapter(_ chapter: AudiobookChapter) {
        seek(to: chapter.startSeconds)
    }

    /// Sets the playback rate.
    func setPlaybackRate(_ rate: Float) {
        guard availablePlaybackRates.contains(rate) else { return }
        playbackRate = rate
        player?.rate = isPlaying ? rate : 0
        updateNowPlayingInfo()
    }

    /// Sets a sleep timer that will pause playback after the specified minutes.
    /// Includes a smooth volume fade-out in the last 10 seconds.
    func setSleepTimer(minutes: Int) {
        cancelSleepTimer()

        let totalSeconds = minutes * 60
        sleepTimerRemainingSeconds = totalSeconds

        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.sleepTimerRemainingSeconds = max(0, (self.sleepTimerRemainingSeconds ?? 0) - 1)

                // Start fade-out 10 seconds before end
                if self.sleepTimerRemainingSeconds == 10 {
                    self.startFadeOut()
                }

                if self.sleepTimerRemainingSeconds == 0 {
                    self.pause()
                    self.cancelSleepTimer()
                }
            }
        }
    }

    /// Cancels any active sleep timer.
    func cancelSleepTimer() {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepTimerRemainingSeconds = nil
        fadeOutTimer?.invalidate()
        fadeOutTimer = nil
        // Restore volume if faded
        if player?.volume != 1.0 {
            player?.volume = 1.0
        }
    }

    /// Adds a bookmark at the current playback position.
    func addBookmark(title: String? = nil) async {
        guard let session = session,
              sessionID != nil,
              let token = serverToken,
              let baseURL = serverBaseURL else { return }

        let client = AudiobookshelfPlaybackClient(baseURL: baseURL, token: token, deviceId: deviceId)
        do {
            let bookmark = try await client.createBookmark(
                itemID: session.libraryItemID,
                time: currentTime,
                title: title
            )
            bookmarks.append(bookmark)
        } catch {
            errorMessage = "No se pudo crear el marcador: \(error.localizedDescription)"
        }
    }

    /// Deletes a bookmark.
    func deleteBookmark(_ bookmark: AudiobookBookmark) async {
        guard let session = session,
              let token = serverToken,
              let baseURL = serverBaseURL else { return }

        let client = AudiobookshelfPlaybackClient(baseURL: baseURL, token: token, deviceId: deviceId)
        do {
            try await client.deleteBookmark(itemID: session.libraryItemID, time: bookmark.timeSeconds)
            bookmarks.removeAll { $0.id == bookmark.id }
        } catch {
            errorMessage = "No se pudo eliminar el marcador: \(error.localizedDescription)"
        }
    }

    // MARK: - Private: Player Configuration

    private func configurePlayer(with session: AudiobookPlaybackSession, startTime: Double) async {
        guard let baseURL = serverBaseURL,
              let token = serverToken,
              !session.audioTracks.isEmpty else {
            errorMessage = "Este audiolibro no tiene pistas de audio disponibles."
            return
        }

        let mapping = startTime > 0 ? session.mapGlobalTimeToTrack(startTime) : nil
        let targetIndex = mapping?.trackIndex ?? 0
        guard session.audioTracks.indices.contains(targetIndex) else { return }
        currentTrackIndex = targetIndex
        let targetTrack = session.audioTracks[targetIndex]

        // Build authenticated stream URL
        let client = AudiobookshelfPlaybackClient(baseURL: baseURL, token: token, deviceId: deviceId)
        guard let streamURL = client.authenticatedStreamURL(for: targetTrack.contentUrl) else {
            errorMessage = "No se pudo construir la URL de reproducción"
            return
        }

        let playerItem = makePlayerItem(url: streamURL, token: token)
        let newPlayer = AVPlayer(playerItem: playerItem)
        newPlayer.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        newPlayer.automaticallyWaitsToMinimizeStalling = true

        // Observe track ending for multi-track support
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.advanceToNextTrack()
            }
        }

        // Remove old observer
        if let token = timeObserverToken {
            player?.removeTimeObserver(token)
        }

        // Add periodic time observer
        let interval = CMTime(seconds: 0.5, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserverToken = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                self?.updatePlaybackTime(time.seconds)
            }
        }

        if let localTime = mapping?.localTime, localTime > 0 {
            await newPlayer.seek(to: CMTime(seconds: localTime, preferredTimescale: CMTimeScale(NSEC_PER_SEC)))
        }

        player = newPlayer
        isPlaying = true
        play()
    }

    private func advanceToNextTrack() {
        guard let session = session else { return }
        let nextIndex = currentTrackIndex + 1
        guard nextIndex < session.audioTracks.count else {
            // End of book
            pause()
            return
        }

        currentTrackIndex = nextIndex
        let track = session.audioTracks[nextIndex]

        guard let baseURL = serverBaseURL,
              let token = serverToken else { return }

        let client = AudiobookshelfPlaybackClient(baseURL: baseURL, token: token, deviceId: deviceId)
        guard let streamURL = client.authenticatedStreamURL(for: track.contentUrl) else { return }

        let playerItem = makePlayerItem(url: streamURL, token: token)

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.advanceToNextTrack()
            }
        }

        player?.replaceCurrentItem(with: playerItem)
        if isPlaying {
            player?.play()
        }
    }

    private func seekToTrack(index: Int, localTime: Double) {
        guard let session = session,
              index < session.audioTracks.count,
              let baseURL = serverBaseURL,
              let token = serverToken else { return }

        currentTrackIndex = index
        let track = session.audioTracks[index]

        let client = AudiobookshelfPlaybackClient(baseURL: baseURL, token: token, deviceId: deviceId)
        guard let streamURL = client.authenticatedStreamURL(for: track.contentUrl) else { return }

        let playerItem = makePlayerItem(url: streamURL, token: token)

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.advanceToNextTrack()
            }
        }

        player?.replaceCurrentItem(with: playerItem)
        Task {
            await player?.seek(to: CMTime(seconds: localTime, preferredTimescale: CMTimeScale(NSEC_PER_SEC)))
        }
        if isPlaying {
            player?.play()
        }
    }

    private func updatePlaybackTime(_ localTrackTime: Double) {
        guard let session = session else { return }

        let globalTime = session.mapTrackToGlobalTime(trackIndex: currentTrackIndex, localTime: localTrackTime)
        currentTime = globalTime
        updateCurrentChapter(for: globalTime)
        updateNowPlayingInfo()

        // Periodic sync is handled by timer, but also sync on significant changes
    }

    private func updateCurrentChapter(for globalTime: Double) {
        currentChapter = session?.chapter(at: globalTime)
    }

    // MARK: - Progress Sync

    private func startProgressSyncTimer() {
        progressSyncTimer?.invalidate()
        progressSyncTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.syncProgressNow()
            }
        }
    }

    private func syncProgressNow() async {
        guard let session = session,
              let sessionID = sessionID,
              let token = serverToken,
              let baseURL = serverBaseURL else { return }

        // Throttle: only sync if position changed significantly
        guard abs(currentTime - lastSyncedTime) >= 5 else { return }

        let client = AudiobookshelfPlaybackClient(baseURL: baseURL, token: token, deviceId: deviceId)
        do {
            try await client.syncProgress(
                sessionID: sessionID,
                itemID: session.libraryItemID,
                currentTime: currentTime,
                duration: duration,
                timeListened: currentTime,
                isFinished: currentTime >= duration * 0.98
            )
            lastSyncedTime = currentTime
        } catch {
            // Silently fail sync; will retry on next interval
        }
    }

    // MARK: - Sleep Timer Fade Out

    private func startFadeOut() {
        guard let player = player else { return }
        let initialVolume = player.volume
        let steps = 20 // 10 seconds / 0.5s intervals
        let stepDecrement = initialVolume / Float(steps)

        fadeOutTimer?.invalidate()
        fadeOutTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, let player = self.player else { return }
                let nextVolume = max(0, player.volume - stepDecrement)
                player.volume = nextVolume
                if nextVolume <= 0 {
                    self.fadeOutTimer?.invalidate()
                    self.fadeOutTimer = nil
                }
            }
        }
    }

    // MARK: - Audio Session & Remote Commands

    private func configureAudioSession() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .spokenAudio)
            try audioSession.setActive(true)
        } catch {
            errorMessage = "Error configurando sesión de audio: \(error.localizedDescription)"
        }
    }

    private func configureRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.play()
            }
            return .success
        }

        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pause()
            }
            return .success
        }

        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.togglePlayPause()
            }
            return .success
        }

        commandCenter.skipForwardCommand.isEnabled = true
        commandCenter.skipForwardCommand.preferredIntervals = [30]
        commandCenter.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.skipForward(30)
            }
            return .success
        }

        commandCenter.skipBackwardCommand.isEnabled = true
        commandCenter.skipBackwardCommand.preferredIntervals = [15]
        commandCenter.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.skipBackward(15)
            }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let positionTime = event.positionTime
            Task { @MainActor [weak self] in
                self?.seek(to: positionTime)
            }
            return .success
        }

        commandCenter.changePlaybackRateCommand.isEnabled = true
        commandCenter.changePlaybackRateCommand.supportedPlaybackRates = availablePlaybackRates as [NSNumber]
        commandCenter.changePlaybackRateCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackRateCommandEvent else {
                return .commandFailed
            }
            let rate = event.playbackRate
            Task { @MainActor [weak self] in
                self?.setPlaybackRate(rate)
            }
            return .success
        }
    }

    // MARK: - Now Playing Info

    private func updateNowPlayingInfo() {
        guard let audiobook = currentAudiobook,
              session != nil else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var nowPlayingInfo: [String: Any] = [
            MPMediaItemPropertyTitle: audiobook.title,
            MPMediaItemPropertyArtist: audiobook.author ?? audiobook.narrator ?? "Desconocido",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackRate : 0,
            MPMediaItemPropertyMediaType: MPMediaType.audioBook.rawValue
        ]

        if let coverURL = audiobook.coverURL {
            if let cached = cachedArtwork, cached.url == coverURL {
                nowPlayingInfo[MPMediaItemPropertyArtwork] = Self.makeArtwork(from: cached.image)
            } else {
                loadArtworkIfNeeded(for: coverURL)
            }
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
    }

    nonisolated private static func makeArtwork(from image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func loadArtworkIfNeeded(for url: URL) {
        if let cached = cachedArtwork, cached.url == url { return }
        Task.detached { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else { return }
            await MainActor.run { [weak self] in
                self?.cachedArtwork = (url, image)
                self?.updateNowPlayingInfo()
            }
        }
    }

    // MARK: - Cleanup

    private func invalidateTimers() {
        progressSyncTimer?.invalidate()
        progressSyncTimer = nil
        sleepTimer?.invalidate()
        sleepTimer = nil
        fadeOutTimer?.invalidate()
        fadeOutTimer = nil

        if let token = timeObserverToken {
            player?.removeTimeObserver(token)
            timeObserverToken = nil
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
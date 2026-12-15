import AVFoundation
import Foundation
import LumenCore
import MediaPlayer
import Observation
import SwiftUI
import UIKit

/// Background audio player for Spanish TDT Radio stations with Lock Screen controls.
@MainActor
@Observable
final class RadioPlayerManager {
    private(set) var currentStation: TDTChannel?
    private(set) var isPlaying = false
    private(set) var errorMessage: String?

    @ObservationIgnored private var player: AVPlayer?
    @ObservationIgnored private var cachedArtwork: (url: URL, artwork: MPMediaItemArtwork)?
    @ObservationIgnored private var hasConfiguredRemoteCommands = false

    func play(_ station: TDTChannel) {
        guard let url = station.primaryURL else {
            errorMessage = "Esta emisora no tiene un stream de audio válido."
            return
        }

        if currentStation?.id == station.id, player != nil {
            togglePlayPause()
            return
        }

        configureAudioSession()
        configureRemoteCommandsIfNeeded()

        player?.pause()
        let item = AVPlayerItem(url: url)
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        player = avPlayer
        currentStation = station
        errorMessage = nil
        avPlayer.play()
        isPlaying = true

        updateNowPlayingInfo()
        if let logoURL = station.logoURL {
            loadArtworkDetached(from: logoURL)
        }
    }

    func togglePlayPause() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            configureAudioSession()
            player.play()
            isPlaying = true
        }
        updateNowPlayingInfo()
    }

    func stop() {
        player?.pause()
        player = nil
        currentStation = nil
        isPlaying = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Audio Session & Lock Screen (Swift 6 Safe)

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func configureRemoteCommandsIfNeeded() {
        guard !hasConfiguredRemoteCommands else { return }
        hasConfiguredRemoteCommands = true

        let center = MPRemoteCommandCenter.shared()
        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.togglePlayPause()
            }
            return .success
        }
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isPlaying else { return }
                self.togglePlayPause()
            }
            return .success
        }
        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isPlaying else { return }
                self.togglePlayPause()
            }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard let station = currentStation else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: station.name,
            MPMediaItemPropertyArtist: "TDT Radio · \(station.ambit)",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]

        if let cached = cachedArtwork, cached.url == station.logoURL {
            info[MPMediaItemPropertyArtwork] = cached.artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadArtworkDetached(from url: URL) {
        if let cached = cachedArtwork, cached.url == url { return }
        Task.detached(priority: .utility) { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else {
                return
            }
            let artwork = Self.buildArtwork(from: image)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.cachedArtwork = (url, artwork)
                if self.currentStation?.logoURL == url {
                    self.updateNowPlayingInfo()
                }
            }
        }
    }

    /// Built outside `@MainActor` so MediaPlayer's background closure never trips Swift 6 isolation.
    nonisolated static func buildArtwork(from image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}

/// Compact floating bar shown when a TDT Radio station is active.
struct RadioMiniPlayerBar: View {
    @Environment(RadioPlayerManager.self) private var radioPlayer

    var body: some View {
        if let station = radioPlayer.currentStation {
            HStack(spacing: LumenTheme.Spacing.sm) {
                AsyncImage(url: station.logoURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                    default:
                        Image(systemName: "radio")
                            .foregroundStyle(LumenTheme.Colors.accent)
                    }
                }
                .frame(width: 40, height: 40)
                .padding(4)
                .background(LumenTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 2) {
                    Text(station.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(LumenTheme.Colors.live)
                            .frame(width: 6, height: 6)
                        Text("RADIO · EN VIVO")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                    }
                }

                Spacer()

                Button {
                    radioPlayer.togglePlayPause()
                } label: {
                    Image(systemName: radioPlayer.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .foregroundStyle(LumenTheme.Colors.accent)
                        .frame(width: 38, height: 38)
                }
                .accessibilityLabel(radioPlayer.isPlaying ? "Pausar radio" : "Reproducir radio")

                Button {
                    radioPlayer.stop()
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Cerrar radio")
            }
            .padding(.horizontal, LumenTheme.Spacing.md)
            .padding(.vertical, LumenTheme.Spacing.xs)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                    .stroke(LumenTheme.Colors.separator, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
            .padding(.horizontal, LumenTheme.Spacing.md)
        }
    }
}

import LumenCore
import SwiftUI

/// Compact translucent diagnostics panel used by *Stats for Nerds*.
struct StatsForNerdsOverlay: View {
    let stats: PlayerStatsSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(LumenTheme.Colors.accent)
                Text("Stats for Nerds")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                Spacer(minLength: 8)
                if stats.isLive {
                    LiveBadge()
                } else {
                    Text("DIRECT PLAY")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(LumenTheme.Colors.accent)
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            row("Vídeo", videoLine)
            if let resolution = stats.resolutionLabel {
                row("Resolución", resolution)
            }
            if let fps = stats.fpsLabel {
                row("FPS", fps)
            }
            if let bitrate = stats.videoBitrateLabel {
                row("Bitrate", bitrate)
            }
            if let audio = stats.audioCodec {
                row("Audio", audio)
            }
            if let audioBitrate = stats.audioBitrateLabel {
                row("Audio bitrate", audioBitrate)
            }
            row("Frames perdidos", "\(stats.droppedFrames)")
            if let network = stats.networkSpeedLabel {
                row("Red", network)
            }
            if !stats.serverName.isEmpty {
                row("Fuente", stats.serverName)
            }
            row("Motor", stats.playerEngine)
        }
        .padding(12)
        .frame(width: 236, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Estadísticas de reproducción")
    }

    private var videoLine: String {
        let parts = [stats.videoCodec, stats.resolutionLabel].compactMap { $0 }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(LumenTheme.Colors.secondaryText)
            Spacer(minLength: 0)
            Text(value)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

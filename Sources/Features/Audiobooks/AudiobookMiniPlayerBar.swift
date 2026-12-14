import LumenCore
import SwiftUI

/// Compact floating mini-player bar shown above the tab bar when an audiobook is playing.
struct AudiobookMiniPlayerBar: View {
    @Environment(AudiobookPlayerManager.self) private var playerManager
    @State private var isExpanded = false

    var body: some View {
        if playerManager.currentAudiobook != nil {
            VStack(spacing: 0) {
                // Divider line
                Rectangle()
                    .fill(LumenTheme.Colors.separator.opacity(0.5))
                    .frame(height: 0.5)

                // Mini player content
                HStack(spacing: LumenTheme.Spacing.md) {
                    // Cover thumbnail
                    coverThumbnail
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous))

                    // Title + chapter/time info
                    infoSection

                    Spacer(minLength: LumenTheme.Spacing.md)

                    // Play/Pause button
                    playPauseButton
                }
                .padding(.horizontal, LumenTheme.Spacing.md)
                .padding(.vertical, LumenTheme.Spacing.sm)
                .background {
                    // Ultra thin material background
                    Rectangle()
                        .fill(.ultraThinMaterial)
                }
            }
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
            .onTapGesture {
                isExpanded = true
            }
            .fullScreenCover(isPresented: $isExpanded) {
                AudiobookPlayerView()
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: playerManager.currentAudiobook != nil)
        }
    }

    private var coverThumbnail: some View {
        ZStack {
            if let coverURL = playerManager.currentAudiobook?.coverURL {
                AsyncImage(url: coverURL) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFill()
                    } else {
                        placeholderCover
                    }
                }
            } else {
                placeholderCover
            }
        }
    }

    private var placeholderCover: some View {
        ZStack {
            LumenTheme.Colors.elevatedSurface
            Image(systemName: "headphones")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(LumenTheme.Colors.secondaryText.opacity(0.5))
        }
    }

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(playerManager.currentAudiobook?.title ?? "")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)

            if let chapter = playerManager.currentChapter {
                Text("\(chapter.title) · \(formatTime(playerManager.currentTime - chapter.startSeconds)) / \(formatTime(chapter.duration))")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .lineLimit(1)
            } else {
                Text("\(formatTime(playerManager.currentTime)) / \(formatTime(playerManager.duration))")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .layoutPriority(1)
    }

    private var playPauseButton: some View {
        Button {
            playerManager.togglePlayPause()
        } label: {
            Image(systemName: playerManager.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(LumenTheme.Colors.onAccent)
                .frame(width: 40, height: 40)
                .background(Circle().fill(LumenTheme.Colors.accent))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact, trigger: playerManager.isPlaying)
        .accessibilityLabel(playerManager.isPlaying ? "Pausar" : "Reproducir")
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = Int(max(0, seconds.rounded()))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

// MARK: - Mini Player Container Modifier

/// A view modifier that conditionally adds the mini-player bar above the bottom safe area.
struct MiniPlayerContainer: ViewModifier {
    @Environment(AudiobookPlayerManager.self) private var playerManager

    func body(content: Content) -> some View {
        ZStack(alignment: .bottom) {
            content
                .safeAreaInset(edge: .bottom) {
                    if playerManager.currentAudiobook != nil {
                        // Add space for mini player
                        Color.clear.frame(height: 84)
                    }
                }

            if playerManager.currentAudiobook != nil {
                VStack {
                    Spacer()
                    AudiobookMiniPlayerBar()
                }
                .ignoresSafeArea(edges: .bottom)
                .zIndex(100)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: playerManager.currentAudiobook != nil)
    }
}

extension View {
    /// Adds the audiobook mini-player bar above the tab bar when an audiobook is playing.
    func withMiniPlayer() -> some View {
        modifier(MiniPlayerContainer())
    }
}
import LumenCore
import SwiftUI

/// AsyncImage wrapper with a consistent OLED placeholder.
struct RemoteArtwork: View {
    let url: URL?
    var symbol: String = "film"

    var body: some View {
        ZStack {
            LumenTheme.Colors.elevatedSurface
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(LumenTheme.Colors.secondaryText.opacity(0.5))
                .accessibilityHidden(true)

            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .scaledToFill()
                }
            }
        }
        .clipped()
    }
}

/// Small badge showing which server a copy comes from.
struct SourceBadge: View {
    let kind: ServerKind
    var extraCount: Int = 0

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: kind.symbolName)
                .font(.caption2.weight(.bold))
            if extraCount > 0 {
                Text("+\(extraCount)")
                    .font(.caption2.weight(.bold))
            }
        }
        .foregroundStyle(LumenTheme.Colors.primaryText)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1)
        }
        .accessibilityLabel(
            extraCount > 0
                ? "\(kind.displayName) y \(extraCount) servidor más"
                : kind.displayName
        )
    }
}

/// Thin amber progress bar used on posters and audiobook covers.
struct LumenProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                Capsule()
                    .fill(LumenTheme.Colors.accent)
                    .frame(width: max(0, min(1, value)) * proxy.size.width)
            }
        }
        .frame(height: 3)
    }
}

/// Metadata pill (year, duration, rating, 4K, HDR…).
struct MediaPill: View {
    let text: String
    var symbol: String?
    var emphasised: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption2.weight(.bold))
            }
            Text(text)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(emphasised ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background {
            if emphasised {
                Capsule().fill(LumenTheme.Colors.accent)
            } else {
                Capsule().fill(LumenTheme.Colors.elevatedSurface)
            }
        }
        .overlay {
            if !emphasised {
                Capsule().stroke(LumenTheme.Colors.separator, lineWidth: 1)
            }
        }
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)
            Spacer(minLength: LumenTheme.Spacing.xs)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// 2:3 poster card used on every shelf and in the library grid.
struct MediaPosterCard: View {
    let item: UnifiedMediaItem
    var onPlay: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            ZStack(alignment: .topTrailing) {
                Color.clear
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .overlay {
                        RemoteArtwork(url: item.posterURL, symbol: item.kind.symbolName)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                            .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                    }

                HStack(alignment: .top, spacing: 4) {
                    if let studio = item.studio?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !studio.isEmpty {
                        Text(studio.uppercased())
                            .font(.system(size: 8.5, weight: .heavy))
                            .tracking(0.3)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .stroke(Color.white.opacity(0.16), lineWidth: 0.75)
                            }
                            .frame(maxWidth: 76, alignment: .leading)
                    }

                    Spacer(minLength: 4)

                    if let resolution = item.bestResolutionLabel {
                        Text(item.hasHDR ? "\(resolution) HDR" : resolution)
                            .font(.system(size: 8.5, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                            }
                    } else if let kind = item.serverKinds.first {
                        SourceBadge(kind: kind, extraCount: max(item.serverKinds.count - 1, 0))
                    }
                }
                .padding(6)

                VStack {
                    Spacer()
                    HStack(alignment: .bottom) {
                        Spacer()
                        if let onPlay {
                            Button(action: onPlay) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(LumenTheme.Colors.onAccent)
                                    .frame(width: 34, height: 34)
                                    .background(LumenTheme.Colors.accent, in: Circle())
                                    .overlay {
                                        Circle().stroke(Color.black.opacity(0.2), lineWidth: 1)
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Reproducir \(item.title)")
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, item.progressFraction != nil ? 4 : 8)

                    if let progress = item.progressFraction {
                        LumenProgressBar(value: progress)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 7)
                    }
                }
            }

            Text(item.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            HStack(spacing: 5) {
                if let year = item.yearLabel {
                    Text(year)
                }
                if let duration = item.durationLabel {
                    Text("·")
                    Text(duration)
                } else if let rating = item.ratingLabel {
                    Text("·")
                    Label(rating, systemImage: "star.fill")
                        .labelStyle(.titleAndIcon)
                }
            }
            .font(.caption)
            .foregroundStyle(LumenTheme.Colors.secondaryText)
            .lineLimit(1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isButton)
    }

    private var accessibilityLabel: String {
        var parts = [item.title]
        if let year = item.yearLabel { parts.append(year) }
        parts.append(item.kind.displayName)
        if item.sourceCount > 1 { parts.append("\(item.sourceCount) versiones") }
        return parts.joined(separator: ", ")
    }
}

/// Square Audiobookshelf cover with progress.
struct AudiobookCoverCard: View {
    let item: AudiobookItem

    var body: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            ZStack(alignment: .bottom) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        RemoteArtwork(url: item.coverURL, symbol: "headphones")
                    }
                    .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                            .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                    }

                if let progress = item.progressFraction {
                    LumenProgressBar(value: progress)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 7)
                }
            }

            Text(item.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .lineLimit(2)

            if let author = item.authorOrNarratorLabel {
                Text(author)
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .lineLimit(1)
            }

            if let progress = item.progressPercentLabel,
               let remaining = item.remainingLabel {
                Text("\(progress) · quedan \(remaining)")
                    .font(.caption2)
                    .foregroundStyle(LumenTheme.Colors.accent)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [item.title, item.author ?? "", item.progressPercentLabel ?? ""]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        )
        .accessibilityAddTraits(.isButton)
    }
}

/// Wide backdrop with the OLED gradient used by the hero and detail headers.
struct CinematicBackdrop: View {
    let url: URL?
    var symbol: String = "film"
    var height: CGFloat = 380
    var fadeToBackground: Bool = true

    var body: some View {
        Color.clear
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay {
                RemoteArtwork(url: url, symbol: symbol)
            }
            .overlay {
                LinearGradient(
                    colors: [
                        .black.opacity(0.05),
                        .black.opacity(0.25),
                        LumenTheme.Colors.background.opacity(0.65),
                        LumenTheme.Colors.background
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .bottom) {
                if fadeToBackground {
                    LinearGradient(
                        colors: [.clear, LumenTheme.Colors.background],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 120)
                }
            }
            .clipped()
    }
}

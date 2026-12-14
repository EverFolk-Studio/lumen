import LumenCore
import SwiftUI

/// Card for the currently playing audiobook shown in the "Escuchando" shelf.
private struct AudiobookPlayingCard: View {
    let item: AudiobookItem
    @Environment(AudiobookPlayerManager.self) private var player

    var body: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            ZStack(alignment: .bottom) {
                RemoteArtwork(url: item.coverURL, symbol: "headphones")
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                            .stroke(LumenTheme.Colors.accent, lineWidth: 2)
                    }

                // Playing indicator
                HStack {
                    Spacer()
                    VStack {
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(0..<3) { index in
                                PlayingBar(index: index)
                            }
                        }
                        .padding(8)
                    }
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

            HStack(spacing: 6) {
                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LumenTheme.Colors.accent)
                Text(player.isPlaying ? "Reproduciendo" : "En pausa")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(LumenTheme.Colors.accent)
                if let chapter = player.currentChapter {
                    Text("·")
                        .foregroundStyle(LumenTheme.Colors.separator)
                    Text(chapter.title)
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .lineLimit(1)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // Expand full player - handled by mini-player tap
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(item.authorOrNarratorLabel ?? ""), \(player.isPlaying ? "reproduciendo" : "en pausa")")
        .accessibilityAddTraits(.isButton)
    }
}

private struct PlayingBar: View {
    let index: Int
    @State private var animate = false

    var body: some View {
        RoundedRectangle(cornerRadius: 1.5)
            .fill(LumenTheme.Colors.accent)
            .frame(width: 3, height: animate ? 16 : 4)
            .animation(
                .easeInOut(duration: 0.5)
                .repeatForever()
                .delay(Double(index) * 0.15),
                value: animate
            )
            .onAppear { animate = true }
    }
}

struct HomeView: View {
    let catalog: CatalogViewModel
    let servers: [ServerConnectionSnapshot]
    let onConnect: () -> Void

    @Environment(AudiobookPlayerManager.self) private var audiobookPlayer
    @State private var playbackRequest: PlaybackRequest?

    var body: some View {
        NavigationStack {
            content
                .lumenScreenBackground()
                .navigationTitle("Inicio")
                .navigationDestination(for: UnifiedMediaItem.self) { item in
                    MediaDetailView(item: item)
                }
                .navigationDestination(for: AudiobookItem.self) { item in
                    AudiobookDetailView(item: item)
                }
                .navigationDestination(for: MediaLibrary.self) { library in
                    LibraryCollectionView(library: library, catalog: catalog, servers: servers)
                }
                .refreshable {
                    await catalog.reload(servers: servers)
                }
                .task {
                    if !catalog.hasLoaded {
                        await catalog.load(servers: servers)
                    }
                }
                .fullScreenCover(item: $playbackRequest) { request in
                    VideoPlayerView(request: request)
                }
        }
        .tint(LumenTheme.Colors.accent)
    }

    @ViewBuilder
    private var content: some View {
        if servers.isEmpty {
            onboarding
        } else if catalog.isLoading && !catalog.hasLoaded {
            loadingState
        } else {
            shelves
        }
    }

    // MARK: - Onboarding

    private var onboarding: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenTheme.Spacing.xl) {
                VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(LumenTheme.Colors.accent)
                        .accessibilityHidden(true)
                    Text("Lumen")
                        .font(LumenTheme.Typography.hero)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                    Text("Tu cine y tus audiolibros, en casa y sin ruido.")
                        .font(.title3)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }
                .padding(LumenTheme.Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                        .fill(LumenTheme.Colors.surface)
                        .overlay(alignment: .topTrailing) {
                            RadialGradient(
                                colors: [LumenTheme.Colors.accent.opacity(0.35), .clear],
                                center: .topTrailing,
                                startRadius: 0,
                                endRadius: 280
                            )
                            .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous))
                        }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                        .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                }

                VStack(alignment: .leading, spacing: LumenTheme.Spacing.md) {
                    Label("Conecta tu primer servidor", systemImage: "server.rack")
                        .font(LumenTheme.Typography.title)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                    Text("Añade Plex, Jellyfin o Audiobookshelf para ver tu colección unificada. Tus credenciales se guardan solo en el Keychain de este dispositivo.")
                        .font(LumenTheme.Typography.body)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                    Button(action: onConnect) {
                        Label("Añadir servidor", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LumenTheme.Colors.accent)
                    .foregroundStyle(LumenTheme.Colors.onAccent)
                    .controlSize(.large)
                }
                .padding(LumenTheme.Spacing.lg)
                .background(
                    LumenTheme.Colors.surface,
                    in: RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                        .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                }
            }
            .padding(LumenTheme.Spacing.lg)
        }
    }

    // MARK: - Loading

    private var loadingState: some View {
        VStack(spacing: LumenTheme.Spacing.md) {
            ProgressView()
                .controlSize(.large)
                .tint(LumenTheme.Colors.accent)
            Text("Unificando tu colección…")
                .font(LumenTheme.Typography.body)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
            Text("Consultando \(servers.count) \(servers.count == 1 ? "servidor" : "servidores")")
                .font(.caption)
                .foregroundStyle(LumenTheme.Colors.secondaryText.opacity(0.8))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Shelves

    private var shelves: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: LumenTheme.Spacing.xl) {
                if !catalog.issues.isEmpty {
                    issueBanner
                }

                if let featured = catalog.featuredItem {
                    hero(for: featured)
                } else if !catalog.isLoading {
                    emptyState
                }

                if !catalog.continueWatching.isEmpty {
                    videoShelf(
                        title: "Seguir viendo",
                        subtitle: "\(catalog.continueWatching.count) títulos",
                        items: catalog.continueWatching,
                        showsPlayButton: true
                    )
                }

                if !catalog.audiobooksInProgress.isEmpty {
                    audiobookShelf
                }

                if !catalog.recentlyAdded.isEmpty {
                    videoShelf(
                        title: "Añadidos recientemente",
                        subtitle: nil,
                        items: catalog.recentlyAdded
                    )
                }

                if !catalog.libraries.isEmpty {
                    librarySummary
                }
            }
            .padding(.vertical, LumenTheme.Spacing.md)
        }
    }

    private func hero(for item: UnifiedMediaItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            NavigationLink(value: item) {
                CinematicBackdrop(
                    url: item.backdropURL ?? item.posterURL,
                    symbol: item.kind.symbolName,
                    height: 430
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Destacado: \(item.title)")
            .accessibilityHint("Abre la ficha de la película")

            VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                    Text(item.kind.displayName.uppercased())
                        .font(.caption.weight(.bold))
                        .tracking(1.8)
                        .foregroundStyle(LumenTheme.Colors.accent)

                    Text(item.title)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                        .lineLimit(3)
                        .minimumScaleFactor(0.7)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            if let year = item.yearLabel {
                                MediaPill(text: year)
                            }
                            if let rating = item.ratingLabel {
                                MediaPill(text: rating, symbol: "star.fill")
                            }
                            if let duration = item.durationLabel {
                                MediaPill(text: duration)
                            }
                            if let resolution = item.bestResolutionLabel {
                                MediaPill(text: resolution, emphasised: true)
                            }
                            if item.hasHDR {
                                MediaPill(text: "HDR")
                            }
                        }
                    }

                    if let overview = item.overview, !overview.isEmpty {
                        Text(overview)
                            .font(.subheadline)
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                            .lineLimit(3)
                    }
                }
                .allowsHitTesting(false)

                HStack(spacing: LumenTheme.Spacing.sm) {
                    Button {
                        play(item)
                    } label: {
                        Label(
                            item.isInProgress ? "Continuar" : "Reproducir",
                            systemImage: "play.fill"
                        )
                        .font(.headline)
                        .foregroundStyle(LumenTheme.Colors.onAccent)
                        .padding(.horizontal, LumenTheme.Spacing.lg)
                        .padding(.vertical, LumenTheme.Spacing.sm)
                        .background(LumenTheme.Colors.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.isInProgress ? "Continuar \(item.title)" : "Reproducir \(item.title)")

                    NavigationLink(value: item) {
                        Label("Detalles", systemImage: "info.circle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                            .padding(.horizontal, LumenTheme.Spacing.md)
                            .padding(.vertical, LumenTheme.Spacing.sm)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(LumenTheme.Spacing.lg)
            .padding(.bottom, LumenTheme.Spacing.sm)
        }
    }

    private func play(_ item: UnifiedMediaItem) {
        guard let source = item.sources.first else { return }
        let position = resumePosition(for: item, source: source)
        playbackRequest = .vod(item: item, copy: source, startPositionSeconds: position)
    }

    private func resumePosition(for item: UnifiedMediaItem, source: MediaSourceCopy) -> TimeInterval {
        let position = source.playbackPositionSeconds ?? item.playbackPositionSeconds ?? 0
        guard position > 0 else { return 0 }
        let duration = source.durationSeconds ?? item.durationSeconds ?? 0
        if duration > 0, position / duration >= 0.98 {
            return 0
        }
        return position
    }

    private func videoShelf(
        title: String,
        subtitle: String?,
        items: [UnifiedMediaItem],
        showsPlayButton: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            SectionHeader(title: title, subtitle: subtitle)
                .padding(.horizontal, LumenTheme.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: LumenTheme.Spacing.sm) {
                    ForEach(items) { item in
                        if showsPlayButton {
                            ZStack(alignment: .bottomTrailing) {
                                NavigationLink(value: item) {
                                    MediaPosterCard(item: item)
                                        .frame(width: 132)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    play(item)
                                } label: {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(LumenTheme.Colors.onAccent)
                                        .frame(width: 36, height: 36)
                                        .background(LumenTheme.Colors.accent, in: Circle())
                                        .overlay {
                                            Circle().stroke(Color.black.opacity(0.15), lineWidth: 1)
                                        }
                                }
                                .buttonStyle(.plain)
                                .padding(8)
                                .accessibilityLabel("Reproducir \(item.title)")
                            }
                            .frame(width: 132)
                        } else {
                            NavigationLink(value: item) {
                                MediaPosterCard(item: item)
                                    .frame(width: 132)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)
                .padding(.vertical, LumenTheme.Spacing.xxs)
            }
        }
    }

    private var audiobookShelf: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            SectionHeader(
                title: "Escuchando",
                subtitle: "Audiobookshelf"
            )
            .padding(.horizontal, LumenTheme.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: LumenTheme.Spacing.sm) {
                    if let current = audiobookPlayer.currentAudiobook {
                        AudiobookPlayingCard(item: current)
                            .frame(width: 180)
                    }

                    ForEach(catalog.audiobooksInProgress) { item in
                        if audiobookPlayer.currentAudiobook?.id != item.id {
                            NavigationLink(value: item) {
                                AudiobookCoverCard(item: item)
                                    .frame(width: 152)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)
                .padding(.vertical, LumenTheme.Spacing.xxs)
            }
        }
    }

    private var librarySummary: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            SectionHeader(title: "Tus bibliotecas")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: LumenTheme.Spacing.sm) {
                    ForEach(catalog.libraries) { library in
                        NavigationLink(value: library) {
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: library.kind.symbolName)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(LumenTheme.Colors.accent)
                                Text(library.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(LumenTheme.Colors.primaryText)
                                    .lineLimit(1)
                                Text(library.serverName)
                                    .font(.caption2)
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                                    .lineLimit(1)
                            }
                            .frame(width: 148, alignment: .leading)
                            .padding(LumenTheme.Spacing.md)
                            .background(
                                LumenTheme.Colors.surface,
                                in: RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                                    .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(library.title), \(library.serverName)")
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)
                .padding(.vertical, LumenTheme.Spacing.xxs)
            }
        }
    }

    // MARK: - States

    private var issueBanner: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            Label(
                catalog.isOffline ? "Sin conexión con algunos servidores" : "Algunos servidores no responden",
                systemImage: catalog.isOffline ? "wifi.slash" : "exclamationmark.triangle"
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(LumenTheme.Colors.primaryText)

            ForEach(catalog.issues.prefix(2)) { issue in
                Text("\(issue.serverName): \(issue.message)")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .lineLimit(2)
            }

            Button("Reintentar") {
                Task { await catalog.load(servers: servers, force: true) }
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(LumenTheme.Colors.accent)
        }
        .padding(LumenTheme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LumenTheme.Colors.surface,
            in: RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                .stroke(LumenTheme.Colors.separator, lineWidth: 1)
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var emptyState: some View {
        VStack(spacing: LumenTheme.Spacing.md) {
            Image(systemName: "rectangle.stack.badge.play")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(LumenTheme.Colors.accent)
                .accessibilityHidden(true)
            Text("Tu colección está vacía")
                .font(LumenTheme.Typography.title)
                .foregroundStyle(LumenTheme.Colors.primaryText)
            Text("Los servidores están conectados, pero aún no hay títulos visibles. Añade contenido o vuelve a intentarlo.")
                .font(.subheadline)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
                .multilineTextAlignment(.center)
            Button("Volver a cargar") {
                Task { await catalog.load(servers: servers, force: true) }
            }
            .buttonStyle(.borderedProminent)
            .tint(LumenTheme.Colors.accent)
            .foregroundStyle(LumenTheme.Colors.onAccent)
        }
        .padding(LumenTheme.Spacing.lg)
        .frame(maxWidth: .infinity)
        .background(
            LumenTheme.Colors.surface,
            in: RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                .stroke(LumenTheme.Colors.separator, lineWidth: 1)
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }
}

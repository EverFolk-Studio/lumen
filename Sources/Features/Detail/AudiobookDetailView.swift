import LumenCore
import SwiftData
import SwiftUI

struct AudiobookDetailView: View {
    let item: AudiobookItem

    @Environment(\.modelContext) private var modelContext
    @Environment(AudiobookPlayerManager.self) private var audiobookPlayer
    @State private var isPlayingThisBook = false
    @State private var showChaptersPreview = false
    @State private var previewChapters: [AudiobookChapter] = []

    private var isCurrentBook: Bool {
        audiobookPlayer.currentAudiobook?.id == item.id
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenTheme.Spacing.lg) {
                coverHeader
                titleBlock
                progressBlock
                playbackControls
                if let overview = item.overview, !overview.isEmpty {
                    synopsis(overview)
                }
                chaptersPreview
                serverCard
            }
            .padding(.bottom, LumenTheme.Spacing.xxl)
        }
        .lumenScreenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: audiobookPlayer.currentAudiobook?.id) { _, newID in
            isPlayingThisBook = (newID == item.id && audiobookPlayer.isPlaying)
        }
        .onAppear {
            isPlayingThisBook = isCurrentBook && audiobookPlayer.isPlaying
        }
        .task(id: item.id) {
            await loadPreviewChapters()
        }
    }

    private var coverHeader: some View {
        ZStack {
            RemoteArtwork(url: item.coverURL, symbol: "headphones")
                .frame(width: 220, height: 220)
                .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                        .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                }
                .shadow(color: LumenTheme.Colors.accent.opacity(0.25), radius: 30, y: 18)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, LumenTheme.Spacing.xl)
        .padding(.bottom, LumenTheme.Spacing.sm)
        .background {
            RadialGradient(
                colors: [LumenTheme.Colors.accent.opacity(0.18), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 320
            )
            .ignoresSafeArea(edges: .top)
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xxs) {
            Text("AUDIOLIBRO")
                .font(.caption.weight(.bold))
                .tracking(1.8)
                .foregroundStyle(LumenTheme.Colors.accent)

            Text(item.title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let author = item.author, !author.isEmpty {
                Text(author)
                    .font(.headline)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
            }

            if let narrator = item.narrator, !narrator.isEmpty {
                Text("Narrado por \(narrator)")
                    .font(.subheadline)
                    .foregroundStyle(LumenTheme.Colors.secondaryText.opacity(0.85))
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var progressBlock: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            HStack {
                if let duration = item.durationLabel {
                    Text(duration)
                }
                Spacer()
                if let progress = item.progressPercentLabel {
                    Text(progress)
                        .foregroundStyle(LumenTheme.Colors.accent)
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(LumenTheme.Colors.secondaryText)

            if let progress = item.progressFraction {
                LumenProgressBar(value: progress)
                if let remaining = item.remainingLabel {
                    Text("Quedan \(remaining)")
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var playbackControls: some View {
        VStack(spacing: LumenTheme.Spacing.md) {
            // Main play/continue button
            Button {
                Task { await playAudiobook() }
            } label: {
                Label(
                    buttonTitle,
                    systemImage: buttonIcon
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, LumenTheme.Spacing.sm)
            }
            .buttonStyle(.borderedProminent)
            .tint(LumenTheme.Colors.accent)
            .foregroundStyle(LumenTheme.Colors.onAccent)
            .controlSize(.large)

            if let errorMessage = audiobookPlayer.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // If another book is playing, show a hint
            if let current = audiobookPlayer.currentAudiobook, !isCurrentBook {
                Text("Reproduciendo \"\(current.title)\" — detén la reproducción para iniciar este audiolibro")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .padding(.horizontal, LumenTheme.Spacing.lg)
            }

            // Quick actions when this book is current
            if isCurrentBook {
                HStack(spacing: LumenTheme.Spacing.md) {
                    Button {
                        audiobookPlayer.skipBackward(15)
                    } label: {
                        Image(systemName: "gobackward.15")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(LumenTheme.Colors.elevatedSurface))
                            .overlay(Circle().stroke(LumenTheme.Colors.separator, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        audiobookPlayer.togglePlayPause()
                    } label: {
                        Image(systemName: audiobookPlayer.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title.weight(.bold))
                            .foregroundStyle(LumenTheme.Colors.onAccent)
                            .frame(width: 64, height: 64)
                            .background(Circle().fill(LumenTheme.Colors.accent))
                    }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.impact, trigger: audiobookPlayer.isPlaying)

                    Button {
                        audiobookPlayer.skipForward(30)
                    } label: {
                        Image(systemName: "goforward.30")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(LumenTheme.Colors.elevatedSurface))
                            .overlay(Circle().stroke(LumenTheme.Colors.separator, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)

                // Progress preview
                if let progress = audiobookPlayer.currentTime / max(audiobookPlayer.duration, 1) as Double? {
                    VStack(spacing: LumenTheme.Spacing.xs) {
                        LumenProgressBar(value: progress)
                        HStack {
                            Text(formatTime(audiobookPlayer.currentTime))
                            Spacer()
                            if let chapter = audiobookPlayer.currentChapter {
                                Text(chapter.title)
                                    .foregroundStyle(LumenTheme.Colors.accent)
                            }
                            Spacer()
                            Text("-\(formatTime(max(audiobookPlayer.duration - audiobookPlayer.currentTime, 0)))")
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                    }
                    .padding(.horizontal, LumenTheme.Spacing.lg)
                }
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var buttonTitle: String {
        if isCurrentBook {
            return audiobookPlayer.isPlaying ? "Pausar" : "Continuar"
        } else if item.currentTimeSeconds > 0 {
            return "Continuar escuchando"
        } else {
            return "Reproducir"
        }
    }

    private var buttonIcon: String {
        if isCurrentBook {
            return audiobookPlayer.isPlaying ? "pause.fill" : "play.fill"
        }
        return "play.fill"
    }

    private func synopsis(_ overview: String) -> some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            Text("Sinopsis")
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)
            Text(overview)
                .font(LumenTheme.Typography.body)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var serverCard: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            Image(systemName: ServerKind.audiobookshelf.symbolName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(LumenTheme.Colors.accent)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
                        .fill(LumenTheme.Colors.elevatedSurface)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(item.serverName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .lineLimit(1)
                Text("Audiobookshelf · Biblioteca \(item.libraryID.isEmpty ? "principal" : item.libraryID)")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: LumenTheme.Spacing.xs)
        }
        .padding(LumenTheme.Spacing.md)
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

    private var displayedChapters: [AudiobookChapter] {
        if isCurrentBook && !audiobookPlayer.chapters.isEmpty {
            return audiobookPlayer.chapters
        }
        return previewChapters
    }

    private var chaptersPreview: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            Button {
                showChaptersPreview = true
            } label: {
                HStack {
                    Text("Capítulos")
                        .font(LumenTheme.Typography.sectionTitle)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                    Spacer()
                    if displayedChapters.isEmpty {
                        Text("\(item.durationLabel ?? "—")")
                            .font(.caption)
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                    } else {
                        Text("\(displayedChapters.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.accent)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, LumenTheme.Spacing.lg)

            if !displayedChapters.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: LumenTheme.Spacing.sm) {
                        ForEach(displayedChapters.prefix(6)) { chapter in
                            ChapterPill(
                                chapter: chapter,
                                isCurrent: isCurrentBook && audiobookPlayer.currentChapter?.id == chapter.id,
                                onTap: {
                                    if isCurrentBook {
                                        audiobookPlayer.selectChapter(chapter)
                                    } else {
                                        Task {
                                            await playAudiobook()
                                            audiobookPlayer.selectChapter(chapter)
                                        }
                                    }
                                }
                            )
                        }
                        if displayedChapters.count > 6 {
                            Text("+\(displayedChapters.count - 6) más")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                                .padding(.horizontal, LumenTheme.Spacing.md)
                                .padding(.vertical, LumenTheme.Spacing.xs)
                                .background(
                                    Capsule().fill(LumenTheme.Colors.elevatedSurface)
                                )
                        }
                    }
                    .padding(.horizontal, LumenTheme.Spacing.lg)
                }
            }
        }
        .sheet(isPresented: $showChaptersPreview) {
            NavigationStack {
                List {
                    if !displayedChapters.isEmpty {
                        ForEach(displayedChapters) { chapter in
                            Button {
                                if isCurrentBook {
                                    audiobookPlayer.selectChapter(chapter)
                                } else {
                                    Task {
                                        await playAudiobook()
                                        audiobookPlayer.selectChapter(chapter)
                                    }
                                }
                                showChaptersPreview = false
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(chapter.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(LumenTheme.Colors.primaryText)
                                        Text("\(formatTime(chapter.startSeconds)) – \(formatTime(chapter.endSeconds))")
                                            .font(.caption)
                                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                                    }
                                    Spacer()
                                    if isCurrentBook && audiobookPlayer.currentChapter?.id == chapter.id {
                                        Image(systemName: "play.fill")
                                            .foregroundStyle(LumenTheme.Colors.accent)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(LumenTheme.Colors.surface)
                        }
                    } else {
                        ContentUnavailableView(
                            "Capítulos no disponibles",
                            systemImage: "list.bullet",
                            description: Text("Este audiolibro no tiene capítulos registrados en el servidor")
                        )
                        .listRowBackground(LumenTheme.Colors.surface)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(LumenTheme.Colors.background)
                .navigationTitle("Capítulos")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Cerrar") { showChaptersPreview = false }
                            .foregroundStyle(LumenTheme.Colors.accent)
                    }
                }
            }
            .presentationBackground(LumenTheme.Colors.background)
        }
    }

    private struct ChapterPill: View {
        let chapter: AudiobookChapter
        let isCurrent: Bool
        let onTap: () -> Void

        var body: some View {
            Button(action: onTap) {
                Text(chapter.title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isCurrent ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
                    .padding(.horizontal, LumenTheme.Spacing.md)
                    .padding(.vertical, LumenTheme.Spacing.xs)
                    .background {
                        if isCurrent {
                            Capsule().fill(LumenTheme.Colors.accent)
                        } else {
                            Capsule().fill(LumenTheme.Colors.elevatedSurface)
                        }
                    }
                    .overlay {
                        if !isCurrent {
                            Capsule().stroke(LumenTheme.Colors.separator, lineWidth: 1)
                        }
                    }
            }
            .buttonStyle(.plain)
        }
    }

    private func loadPreviewChapters() async {
        let serverID = item.serverID
        let kindRaw = ServerKind.audiobookshelf.rawValue
        let descriptor = FetchDescriptor<ServerConnection>(
            predicate: #Predicate { conn in
                conn.id == serverID && conn.kindRaw == kindRaw && conn.isActive
            }
        )
        guard let conn = try? modelContext.fetch(descriptor).first,
              let credentials = try? ServerSessionStore().credentials(for: conn.snapshot) else { return }

        let client = AudiobookshelfPlaybackClient(
            baseURL: credentials.baseURL,
            token: credentials.token,
            deviceId: DeviceIdentity.clientIdentifier
        )
        if let details = try? await client.fetchItemDetails(itemID: item.id) {
            previewChapters = details.resolvedChapters
        }
    }

    private func playAudiobook() async {
        let serverID = item.serverID
        let kindRaw = ServerKind.audiobookshelf.rawValue
        let descriptor = FetchDescriptor<ServerConnection>(
            predicate: #Predicate { conn in
                conn.id == serverID && conn.kindRaw == kindRaw && conn.isActive
            }
        )
        guard let conn = try? modelContext.fetch(descriptor).first,
              let credentials = try? ServerSessionStore().credentials(for: conn.snapshot) else { return }

        await audiobookPlayer.play(
            audiobook: item,
            serverBaseURL: credentials.baseURL,
            token: credentials.token,
            startTime: isCurrentBook ? nil : item.currentTimeSeconds
        )
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = Int(max(0, seconds.rounded()))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

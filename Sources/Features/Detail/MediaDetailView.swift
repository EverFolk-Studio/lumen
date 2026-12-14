import LumenCore
import SwiftUI

struct MediaDetailView: View {
    let item: UnifiedMediaItem

    @State private var selectedSourceID: String?
    @State private var isShowingSourcePicker = false
    @State private var playbackRequest: PlaybackRequest?

    init(item: UnifiedMediaItem) {
        self.item = item
        _selectedSourceID = State(initialValue: item.sources.first?.id)
    }

    private var selectedSource: MediaSourceCopy? {
        if let selectedSourceID,
           let match = item.sources.first(where: { $0.id == selectedSourceID }) {
            return match
        }
        return item.sources.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenTheme.Spacing.lg) {
                header
                actionRow
                metadataPills

                if item.sources.count > 1 {
                    sourceSelector
                }

                if let source = selectedSource, source.codecSummary != nil || source.progressFraction != nil {
                    selectedSourceDetails(source)
                }

                if let overview = item.overview, !overview.isEmpty {
                    overviewSection(overview)
                }

                if !item.genres.isEmpty {
                    genresSection
                }

                if item.sources.count > 1 {
                    allSourcesSection
                }
            }
            .padding(.bottom, LumenTheme.Spacing.xxl)
        }
        .ignoresSafeArea(edges: .top)
        .lumenScreenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .sheet(isPresented: $isShowingSourcePicker) {
            SourcePickerSheet(
                sources: item.sources,
                selectedSourceID: $selectedSourceID
            ) { source in
                selectedSourceID = source.id
                startPlayback(source)
            }
        }
        .fullScreenCover(item: $playbackRequest) { request in
            VideoPlayerView(request: request)
        }
        .sensoryFeedback(.selection, trigger: selectedSourceID)
    }

    // MARK: - Header

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            CinematicBackdrop(
                url: item.backdropURL ?? item.posterURL,
                symbol: item.kind.symbolName,
                height: 380
            )

            VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
                Text(item.kind.displayName.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(1.8)
                    .foregroundStyle(LumenTheme.Colors.accent)

                Text(item.title)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)

                if let original = item.originalTitle,
                   !original.isEmpty,
                   original.caseInsensitiveCompare(item.title) != .orderedSame {
                    Text(original)
                        .font(.subheadline)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(LumenTheme.Spacing.lg)
        }
    }

    private var actionRow: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            Button {
                startPlayback(selectedSource)
            } label: {
                Label(playButtonTitle, systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, LumenTheme.Spacing.sm)
            }
            .buttonStyle(.borderedProminent)
            .tint(LumenTheme.Colors.accent)
            .foregroundStyle(LumenTheme.Colors.onAccent)
            .controlSize(.large)

            if item.sources.count > 1 {
                Button {
                    isShowingSourcePicker = true
                } label: {
                    Label("Versiones", systemImage: "rectangle.stack")
                        .font(.subheadline.weight(.semibold))
                        .padding(.vertical, LumenTheme.Spacing.sm)
                }
                .buttonStyle(.bordered)
                .tint(LumenTheme.Colors.accent)
                .controlSize(.large)
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var playButtonTitle: String {
        guard let progress = item.progressFraction, progress > 0.01, progress < 0.98 else {
            return "Reproducir"
        }
        return "Continuar"
    }

    private func startPlayback(_ source: MediaSourceCopy?) {
        guard let copy = source ?? item.sources.first else { return }
        let position = resumePosition(for: copy)
        playbackRequest = .vod(item: item, copy: copy, startPositionSeconds: position)
    }

    private func resumePosition(for source: MediaSourceCopy) -> TimeInterval {
        let position = source.playbackPositionSeconds ?? item.playbackPositionSeconds ?? 0
        guard position > 0 else { return 0 }
        let duration = source.durationSeconds ?? item.durationSeconds ?? 0
        if duration > 0, position / duration >= 0.98 {
            return 0
        }
        return position
    }

    // MARK: - Metadata

    private var metadataPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if let year = item.yearLabel {
                    MediaPill(text: year)
                }
                if let rating = item.ratingLabel {
                    MediaPill(text: rating, symbol: "star.fill")
                }
                if let duration = item.durationLabel {
                    MediaPill(text: duration, symbol: "clock")
                }
                if let resolution = selectedSource?.resolutionLabel ?? item.bestResolutionLabel {
                    MediaPill(text: resolution, emphasised: true)
                }
                if selectedSource?.isHDR == true || item.hasHDR {
                    MediaPill(text: "HDR")
                }
                if item.sources.count > 1 {
                    MediaPill(text: "\(item.sources.count) versiones", symbol: "rectangle.stack")
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
        }
    }

    // MARK: - Sources

    private var sourceSelector: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            SectionHeader(
                title: "Fuente",
                subtitle: selectedSource?.serverName
            )
            .padding(.horizontal, LumenTheme.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: LumenTheme.Spacing.xs) {
                    ForEach(item.sources) { source in
                        sourceChip(source)
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)
            }
        }
    }

    private func sourceChip(_ source: MediaSourceCopy) -> some View {
        let isSelected = source.id == selectedSource?.id
        return Button {
            selectedSourceID = source.id
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: source.serverKind.symbolName)
                        .font(.caption.weight(.bold))
                    Text(source.serverName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                HStack(spacing: 5) {
                    if let resolution = source.resolutionLabel {
                        Text(resolution)
                    }
                    if source.isHDR {
                        Text("HDR")
                    }
                    if let audio = source.audioCodecLabel {
                        Text(audio)
                    }
                }
                .font(.caption2)
                .foregroundStyle(isSelected ? LumenTheme.Colors.onAccent.opacity(0.8) : LumenTheme.Colors.secondaryText)
                .lineLimit(1)
            }
            .foregroundStyle(isSelected ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
            .padding(.horizontal, LumenTheme.Spacing.sm)
            .padding(.vertical, LumenTheme.Spacing.xs)
            .background(
                isSelected ? LumenTheme.Colors.accent : LumenTheme.Colors.elevatedSurface,
                in: RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                    .stroke(isSelected ? Color.clear : LumenTheme.Colors.separator, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(source.serverName), \(source.resolutionLabel ?? "calidad desconocida")")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func selectedSourceDetails(_ source: MediaSourceCopy) -> some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            if let codecs = source.codecSummary {
                Label(codecs, systemImage: "waveform")
                    .font(.subheadline)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
            }
            if let progress = source.progressFraction {
                VStack(alignment: .leading, spacing: 4) {
                    LumenProgressBar(value: progress)
                    Text("Progreso guardado en \(source.serverName)")
                        .font(.caption2)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var allSourcesSection: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            SectionHeader(title: "Copias disponibles", subtitle: "\(item.sources.count)")
                .padding(.horizontal, LumenTheme.Spacing.lg)

            VStack(spacing: LumenTheme.Spacing.xs) {
                ForEach(item.sources) { source in
                    HStack(spacing: LumenTheme.Spacing.sm) {
                        Image(systemName: source.serverKind.symbolName)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.accent)
                            .frame(width: 28)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.serverName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(LumenTheme.Colors.primaryText)
                                .lineLimit(1)
                            Text(details(for: source))
                                .font(.caption)
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                                .lineLimit(1)
                        }
                        Spacer(minLength: LumenTheme.Spacing.xs)
                        if source.id == selectedSource?.id {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(LumenTheme.Colors.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(LumenTheme.Spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LumenTheme.Colors.surface,
                        in: RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                    )
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
        }
    }

    private func details(for source: MediaSourceCopy) -> String {
        let parts = [
            source.serverKind.displayName,
            source.resolutionLabel,
            source.videoCodecLabel,
            source.audioCodecLabel,
            source.isHDR ? "HDR" : nil
        ].compactMap { $0 }
        return parts.joined(separator: " · ")
    }

    // MARK: - Overview

    private func overviewSection(_ overview: String) -> some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            if let tagline = item.tagline, !tagline.isEmpty {
                Text(tagline)
                    .font(.subheadline.italic())
                    .foregroundStyle(LumenTheme.Colors.accent)
            }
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

    private var genresSection: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            Text("Géneros")
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(item.genres, id: \.self) { genre in
                        Text(genre)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                LumenTheme.Colors.elevatedSurface,
                                in: Capsule()
                            )
                            .overlay {
                                Capsule().stroke(LumenTheme.Colors.separator, lineWidth: 1)
                            }
                    }
                }
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }
}

// MARK: - Source picker

private struct SourcePickerSheet: View {
    let sources: [MediaSourceCopy]
    @Binding var selectedSourceID: String?
    let onSelect: (MediaSourceCopy) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(sources) { source in
                        Button {
                            selectedSourceID = source.id
                            onSelect(source)
                            dismiss()
                        } label: {
                            SourceRow(
                                source: source,
                                isSelected: source.id == selectedSourceID
                            )
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("Elige desde qué servidor quieres reproducir. Todas las copias comparten ficha y progreso unificado.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .navigationTitle("Versiones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .tint(LumenTheme.Colors.accent)
    }
}

private struct SourceRow: View {
    let source: MediaSourceCopy
    let isSelected: Bool

    var body: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            Image(systemName: source.serverKind.symbolName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(isSelected ? LumenTheme.Colors.onAccent : LumenTheme.Colors.accent)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
                        .fill(isSelected ? LumenTheme.Colors.accent : LumenTheme.Colors.elevatedSurface)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(source.serverName)
                    .font(LumenTheme.Typography.sectionTitle)
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: LumenTheme.Spacing.xs)

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(LumenTheme.Colors.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, LumenTheme.Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(source.serverName), \(subtitle)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var subtitle: String {
        let parts = [
            source.serverKind.displayName,
            source.resolutionLabel,
            source.audioCodecLabel,
            source.videoCodecLabel,
            source.isHDR ? "HDR" : nil
        ].compactMap { $0 }
        return parts.joined(separator: " · ")
    }
}

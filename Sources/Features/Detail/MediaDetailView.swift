import LumenCore
import SwiftUI

struct MediaDetailView: View {
    let item: UnifiedMediaItem

    @State private var selectedSourceID: String?
    @State private var isShowingSourcePicker = false
    @State private var playbackRequest: PlaybackRequest?
    @State private var detailMetadata: MediaDetailMetadata?
    @State private var isOverviewExpanded = false
    @State private var isShowingTechDetails = false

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
                titleAndGenresSection
                actionRow
                videoTechSection

                if item.sources.count > 1 {
                    sourceSelector
                }

                if let source = selectedSource, source.progressFraction != nil {
                    selectedSourceDetails(source)
                }

                if let overview = resolvedOverview, !overview.isEmpty {
                    overviewSection(overview)
                }

                if let people = detailMetadata?.people, !people.isEmpty {
                    castSection(people)
                }

                if item.sources.count > 1 {
                    allSourcesSection
                }
            }
            .containerRelativeFrame(.horizontal)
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
        .task(id: selectedSource?.id) {
            await loadDetailMetadata()
        }
        .sensoryFeedback(.selection, trigger: selectedSourceID)
    }

    // MARK: - Header

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            CinematicBackdrop(
                url: item.backdropURL ?? item.posterURL,
                symbol: item.kind.symbolName,
                height: 360
            )

            HStack(spacing: 8) {
                if let official = detailMetadata?.officialRating, !official.isEmpty {
                    MediaPill(text: official)
                }
                if let rating = detailMetadata?.communityRating ?? item.rating, rating > 0 {
                    MediaPill(text: String(format: "%.1f", rating), symbol: "star.fill", emphasised: true)
                }
                if let critic = detailMetadata?.criticRating, critic > 0 {
                    MediaPill(text: "\(Int(critic.rounded()))%", symbol: "flame.fill")
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
            .padding(.bottom, LumenTheme.Spacing.sm)
        }
    }

    private var titleAndGenresSection: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            Text(item.title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .lineLimit(3)
                .minimumScaleFactor(0.75)

            HStack(spacing: 8) {
                if let year = item.yearLabel {
                    Text(year)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }
                if let original = item.originalTitle,
                   !original.isEmpty,
                   original.caseInsensitiveCompare(item.title) != .orderedSame {
                    Text("· \(original)")
                        .font(.subheadline)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .lineLimit(1)
                }
            }

            if !item.genres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(item.genres, id: \.self) { genre in
                            Text(genre)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(LumenTheme.Colors.primaryText)
                                .padding(.horizontal, 12)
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
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var actionRow: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            Button {
                startPlayback(selectedSource)
            } label: {
                HStack(spacing: 8) {
                    Text(playButtonTitle)
                    Image(systemName: "play.circle.fill")
                }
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
                    Image(systemName: "list.bullet")
                        .font(.headline)
                        .padding(.vertical, LumenTheme.Spacing.sm)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.bordered)
                .tint(LumenTheme.Colors.accent)
                .controlSize(.large)
                .accessibilityLabel("Versiones")
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var playButtonTitle: String {
        let durationText = item.durationLabel
        if let progress = item.progressFraction, progress > 0.01, progress < 0.98 {
            return durationText.map { "Continuar · \($0)" } ?? "Continuar"
        }
        return durationText ?? "Reproducir"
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

    // MARK: - Video Tech & Detail Loading

    private var resolvedOverview: String? {
        if let detailed = detailMetadata?.overview, !detailed.isEmpty {
            return detailed
        }
        return item.overview
    }

    private var videoTechBadges: [(symbol: String, text: String)] {
        var badges: [(String, String)] = []
        if let bytes = detailMetadata?.fileSizeBytes, bytes > 0 {
            let formatted = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            badges.append(("film", formatted))
        }
        if let dims = detailMetadata?.dimensionsLabel ?? selectedSource?.resolutionLabel ?? item.bestResolutionLabel {
            badges.append(("rectangle.inset.filled", dims))
        }
        if let dr = detailMetadata?.dynamicRangeLabel {
            badges.append(("paintpalette", dr))
        } else if selectedSource?.isHDR == true || item.hasHDR {
            badges.append(("paintpalette", "HDR"))
        }
        if let codec = detailMetadata?.videoCodec ?? selectedSource?.videoCodecLabel {
            badges.append(("chevron.left.forwardslash.chevron.right", codec))
        }
        if let bitrate = detailMetadata?.bitrateMbps, bitrate > 0 {
            badges.append(("speedometer", String(format: "%.2f Mbps", bitrate)))
        }
        if let fps = detailMetadata?.frameRate, fps > 0 {
            let fpsText = fps.rounded() == fps ? "\(Int(fps)) fps" : String(format: "%.2f fps", fps)
            badges.append(("play.rectangle", fpsText))
        }
        return badges
    }

    @ViewBuilder
    private var videoTechSection: some View {
        let badges = videoTechBadges
        let hasExtra = !(detailMetadata?.audioTracks.isEmpty ?? true) || !(detailMetadata?.subtitleTracks.isEmpty ?? true) || selectedSource != nil
        if !badges.isEmpty || hasExtra {
            VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                Text("Vídeo")
                    .font(LumenTheme.Typography.sectionTitle)
                    .foregroundStyle(LumenTheme.Colors.primaryText)

                if !badges.isEmpty {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 108, maximum: 180), spacing: 8)],
                        alignment: .leading,
                        spacing: 8
                    ) {
                        ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                            MediaPill(text: badge.text, symbol: badge.symbol)
                        }
                    }
                }

                if hasExtra {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isShowingTechDetails.toggle()
                        }
                    } label: {
                        Text(isShowingTechDetails ? "Menos detalles" : "Más detalles")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(LumenTheme.Colors.accent)
                    }
                    .buttonStyle(.plain)

                    if isShowingTechDetails {
                        VStack(alignment: .leading, spacing: 6) {
                            if let source = selectedSource {
                                Label("Servidor: \(source.serverName) (\(source.serverKind.displayName))", systemImage: source.serverKind.symbolName)
                                    .font(.caption)
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                            }
                            if let audio = detailMetadata?.audioTracks, !audio.isEmpty {
                                Label("Audio: \(audio.joined(separator: " · "))", systemImage: "speaker.wave.2")
                                    .font(.caption)
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                            }
                            if let subs = detailMetadata?.subtitleTracks, !subs.isEmpty {
                                Label("Subtítulos: \(subs.joined(separator: " · "))", systemImage: "captions.bubble")
                                    .font(.caption)
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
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
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
        }
    }

    private func loadDetailMetadata() async {
        guard let source = selectedSource,
              let baseURL = source.serverBaseURL,
              let token = source.accessToken else {
            return
        }
        do {
            switch source.serverKind {
            case .plex:
                let client = PlexMediaClient(
                    baseURL: baseURL,
                    token: token,
                    serverID: source.serverID,
                    serverName: source.serverName
                )
                detailMetadata = try await client.fetchItemDetail(ratingKey: source.itemID)
            case .jellyfin:
                let client = JellyfinMediaClient(
                    baseURL: baseURL,
                    token: token,
                    serverID: source.serverID,
                    serverName: source.serverName
                )
                let userID = try await client.resolveUserID(preferredUsername: nil)
                detailMetadata = try await client.fetchItemDetail(
                    baseURL: baseURL,
                    token: token,
                    userID: userID,
                    itemID: source.itemID
                )
            case .audiobookshelf, .xtream:
                break
            }
        } catch {
            // Keep basic metadata from UnifiedMediaItem on transient errors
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

    // MARK: - Overview & Cast

    private func overviewSection(_ overview: String) -> some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            if let tagline = item.tagline, !tagline.isEmpty {
                Text(tagline)
                    .font(.subheadline.italic())
                    .foregroundStyle(LumenTheme.Colors.accent)
            }
            Text("Resumen")
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)
            Text(overview)
                .font(LumenTheme.Typography.body)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
                .lineLimit(isOverviewExpanded ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)

            if overview.count > 140 {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isOverviewExpanded.toggle()
                    }
                } label: {
                    Text(isOverviewExpanded ? "Mostrar menos" : "Leer más")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(LumenTheme.Colors.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private func castSection(_ people: [MediaPerson]) -> some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            Text("Reparto y equipo")
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .padding(.horizontal, LumenTheme.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: LumenTheme.Spacing.sm) {
                    ForEach(people.prefix(20)) { person in
                        ZStack(alignment: .bottomLeading) {
                            RemoteArtwork(url: person.imageURL, symbol: "person.fill")
                                .frame(width: 108, height: 146)
                                .clipped()

                            LinearGradient(
                                colors: [.clear, .black.opacity(0.85)],
                                startPoint: .center,
                                endPoint: .bottom
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(person.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                if let role = person.role, !role.isEmpty {
                                    Text(role)
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.75))
                                        .lineLimit(1)
                                }
                            }
                            .padding(8)
                        }
                        .frame(width: 108, height: 146)
                        .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                                .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                        }
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)
            }
        }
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

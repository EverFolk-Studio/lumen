import LumenCore
import SwiftData
import SwiftUI

private enum ActorRelatedEntry: Identifiable, Hashable {
    case local(UnifiedMediaItem)
    case seerr(SeerrCreditItem)

    var id: String {
        switch self {
        case .local(let item): return "local-\(item.id)"
        case .seerr(let credit): return "seerr-\(credit.id)"
        }
    }
}

struct MediaDetailView: View {
    let item: UnifiedMediaItem

    @Query(sort: \ServerConnection.createdAt) private var serverRecords: [ServerConnection]

    @State private var selectedSourceID: String?
    @State private var isShowingSourcePicker = false
    @State private var playbackRequest: PlaybackRequest?
    @State private var detailMetadata: MediaDetailMetadata?
    @State private var moreWithActors: [(person: MediaPerson, entries: [ActorRelatedEntry])] = []
    @State private var requestedCreditIDs: Set<String> = []
    @State private var requestingCreditIDs: Set<String> = []
    @State private var isOverviewExpanded = false
    @State private var isShowingTechDetails = false
    @State private var isShowingWatchParty = false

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

                Button {
                isShowingWatchParty = true
            } label: {
                Image(systemName: "person.2.fill")
                    .font(.headline)
                    .padding(.vertical, LumenTheme.Spacing.sm)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.bordered)
            .tint(LumenTheme.Colors.accent)
            .controlSize(.large)
            .accessibilityLabel("Watch Party")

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

                ForEach(moreWithActors, id: \.person.id) { entry in
                    actorWorksSection(person: entry.person, entries: entry.entries)
                }

                Button {
                isShowingWatchParty = true
            } label: {
                Image(systemName: "person.2.fill")
                    .font(.headline)
                    .padding(.vertical, LumenTheme.Spacing.sm)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.bordered)
            .tint(LumenTheme.Colors.accent)
            .controlSize(.large)
            .accessibilityLabel("Watch Party")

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
        .sheet(isPresented: $isShowingTechDetails) {
            TechnicalDetailsSheet(
                videoBadges: videoTechBadges,
                audioStreams: detailMetadata?.audioStreams ?? [],
                subtitleStreams: detailMetadata?.subtitleStreams ?? [],
                source: selectedSource
            )
        }
        .sheet(isPresented: $isShowingWatchParty) {
            WatchPartySheet(
                mediaTitle: item.title,
                mediaKey: item.id
            ) {
                startPlayback(selectedSource)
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

            Button {
                isShowingWatchParty = true
            } label: {
                Image(systemName: "person.2.fill")
                    .font(.headline)
                    .padding(.vertical, LumenTheme.Spacing.sm)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.bordered)
            .tint(LumenTheme.Colors.accent)
            .controlSize(.large)
            .accessibilityLabel("Watch Party")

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
                        isShowingTechDetails = true
                    } label: {
                        Text("Más detalles")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(LumenTheme.Colors.accent)
                    }
                    .buttonStyle(.plain)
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
                await loadMoreWithActors(
                    people: detailMetadata?.people ?? [],
                    fetch: { person in
                        try await client.fetchItemsByPerson(personID: person.id, excludingRatingKey: source.itemID)
                    }
                )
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
                await loadMoreWithActors(
                    people: detailMetadata?.people ?? [],
                    fetch: { person in
                        try await client.fetchItemsByPerson(
                            userID: userID,
                            personID: person.id,
                            excludingItemID: source.itemID
                        )
                    }
                )
            case .audiobookshelf, .xtream, .seerr:
                break
            }
        } catch {
            // Keep basic metadata from UnifiedMediaItem on transient errors
        }
    }

    private var seerrClient: SeerrClient? {
        guard let record = serverRecords.first(where: { $0.kind == .seerr && $0.isActive }),
              let url = URL(string: record.baseURLString),
              let apiKey = try? KeychainService.shared.token(for: record.id.uuidString),
              !apiKey.isEmpty else {
            return nil
        }
        return SeerrClient(baseURL: url, apiKey: apiKey)
    }

    private func loadMoreWithActors(
        people: [MediaPerson],
        fetch: @escaping @Sendable (MediaPerson) async throws -> [UnifiedMediaItem]
    ) async {
        let topActors = Array(people.prefix(3))
        guard !topActors.isEmpty else {
            moreWithActors = []
            return
        }

        let activeSeerr = seerrClient
        let cachedLibrary = DiskCatalogCache.load()?.libraryItems ?? []
        let currentTitleNorm = item.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let currentTMDB = item.externalIDs.tmdbID

        let fetched = await withTaskGroup(of: (Int, MediaPerson, [ActorRelatedEntry]).self) { group in
            for (index, person) in topActors.enumerated() {
                group.addTask {
                    let localItems = ((try? await fetch(person)) ?? [])
                        .filter { $0.kind == .movie || $0.kind == .series }
                    var localByTMDB: [String: UnifiedMediaItem] = [:]
                    var localByTitleYear: [String: UnifiedMediaItem] = [:]
                    for local in localItems + cachedLibrary {
                        if let tmdb = local.externalIDs.tmdbID {
                            localByTMDB[tmdb] = local
                        }
                        let norm = local.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        if let y = local.year {
                            localByTitleYear["\(norm)|\(y)"] = local
                        }
                    }

                    var entries: [ActorRelatedEntry] = localItems.map { .local($0) }
                    var seenLocalIDs = Set(localItems.map(\.id))

                    if let activeSeerr,
                       let tmdbPersonID = try? await activeSeerr.searchPersonID(name: person.name),
                       let credits = try? await activeSeerr.fetchPersonCredits(tmdbPersonID: tmdbPersonID) {
                        for credit in credits.prefix(15) {
                            let creditTitleNorm = credit.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                            if let currentTMDB, String(credit.tmdbID) == currentTMDB { continue }
                            if creditTitleNorm == currentTitleNorm, credit.year == item.year { continue }

                            if let match = localByTMDB[String(credit.tmdbID)]
                                ?? credit.year.flatMap({ localByTitleYear["\(creditTitleNorm)|\($0)"] }) {
                                if seenLocalIDs.insert(match.id).inserted {
                                    entries.append(.local(match))
                                }
                            } else {
                                entries.append(.seerr(credit))
                            }
                        }
                    }

                    return (index, person, entries)
                }
            }
            var collected: [(Int, MediaPerson, [ActorRelatedEntry])] = []
            for await entry in group {
                collected.append(entry)
            }
            return collected.sorted { $0.0 < $1.0 }
        }
        moreWithActors = fetched.compactMap { _, person, entries in
            entries.isEmpty ? nil : (person: person, entries: entries)
        }
    }

    private func actorWorksSection(person: MediaPerson, entries: [ActorRelatedEntry]) -> some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            Text("Más con \(person.name)")
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .padding(.horizontal, LumenTheme.Spacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: LumenTheme.Spacing.sm) {
                    ForEach(entries) { entry in
                        switch entry {
                        case .local(let related):
                            NavigationLink(value: related) {
                                MediaPosterCard(item: related)
                                    .frame(width: 122)
                            }
                            .buttonStyle(.plain)
                        case .seerr(let credit):
                            seerrCreditCard(credit)
                        }
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)
            }
        }
    }

    private func seerrCreditCard(_ credit: SeerrCreditItem) -> some View {
        let isRequested = credit.isRequested || requestedCreditIDs.contains(credit.id)
        let isRequesting = requestingCreditIDs.contains(credit.id)

        return VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            ZStack(alignment: .bottom) {
                Color.clear
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .overlay {
                        RemoteArtwork(
                            url: credit.posterURL,
                            symbol: credit.mediaType == "tv" ? "tv" : "film"
                        )
                    }
                    .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                            .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                    }

                Button {
                    Task { await requestCredit(credit) }
                } label: {
                    Group {
                        if isRequesting {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white)
                        } else if credit.isAvailable {
                            Label("Disponible", systemImage: "checkmark")
                        } else if isRequested {
                            Label("Solicitado", systemImage: "checkmark")
                        } else {
                            Label("Solicitar", systemImage: "plus")
                        }
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isRequested || credit.isAvailable ? .white : LumenTheme.Colors.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(
                        isRequested || credit.isAvailable
                            ? Color.black.opacity(0.75)
                            : LumenTheme.Colors.accent,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .disabled(isRequested || isRequesting || credit.isAvailable)
                .padding(6)
            }

            Text(credit.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            if let year = credit.year {
                Text(String(year))
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .lineLimit(1)
            }
        }
        .frame(width: 122)
    }

    private func requestCredit(_ credit: SeerrCreditItem) async {
        guard let client = seerrClient,
              !requestedCreditIDs.contains(credit.id),
              !requestingCreditIDs.contains(credit.id) else {
            return
        }
        requestingCreditIDs.insert(credit.id)
        defer { requestingCreditIDs.remove(credit.id) }
        do {
            try await client.requestMedia(tmdbID: credit.tmdbID, mediaType: credit.mediaType)
            requestedCreditIDs.insert(credit.id)
        } catch {
            // Keep state unrequested on network error so user can retry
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

// MARK: - Technical Details Sheet

private struct TechnicalDetailsSheet: View {
    let videoBadges: [(symbol: String, text: String)]
    let audioStreams: [MediaStreamInfo]
    let subtitleStreams: [MediaStreamInfo]
    let source: MediaSourceCopy?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenTheme.Spacing.lg) {
                    if !videoBadges.isEmpty {
                        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                            Text("Vídeo")
                                .font(LumenTheme.Typography.sectionTitle)
                                .foregroundStyle(LumenTheme.Colors.primaryText)

                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 108, maximum: 180), spacing: 8)],
                                alignment: .leading,
                                spacing: 8
                            ) {
                                ForEach(Array(videoBadges.enumerated()), id: \.offset) { _, badge in
                                    MediaPill(text: badge.text, symbol: badge.symbol)
                                }
                            }
                        }
                    }

                    if !audioStreams.isEmpty {
                        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                            Text("Audio")
                                .font(LumenTheme.Typography.sectionTitle)
                                .foregroundStyle(LumenTheme.Colors.primaryText)

                            ForEach(audioStreams) { stream in
                                streamBlock(stream: stream, isAudio: true)
                            }
                        }
                    }

                    if !subtitleStreams.isEmpty {
                        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                            Text("Subtítulo")
                                .font(LumenTheme.Typography.sectionTitle)
                                .foregroundStyle(LumenTheme.Colors.primaryText)

                            ForEach(subtitleStreams) { stream in
                                streamBlock(stream: stream, isAudio: false)
                            }
                        }
                    }

                    if let source {
                        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
                            Text("Servidor")
                                .font(LumenTheme.Typography.sectionTitle)
                                .foregroundStyle(LumenTheme.Colors.primaryText)
                            MediaPill(
                                text: "\(source.serverName) (\(source.serverKind.displayName))",
                                symbol: source.serverKind.symbolName
                            )
                        }
                    }
                }
                .padding(LumenTheme.Spacing.lg)
            }
            .background(LumenTheme.Colors.background)
            .navigationTitle("Detalles del archivo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(LumenTheme.Colors.accent)
    }

    private func streamBlock(stream: MediaStreamInfo, isAudio: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(stream.title)
                .font(.subheadline)
                .foregroundStyle(LumenTheme.Colors.secondaryText)

            HStack(spacing: 6) {
                if let lang = stream.language, !lang.isEmpty {
                    MediaPill(text: lang, symbol: "character.bubble")
                }
                if let codec = stream.codec, !codec.isEmpty {
                    MediaPill(text: codec, symbol: isAudio ? "music.note" : "square.stack.3d.up")
                }
                if isAudio, let channels = stream.channelsLabel, !channels.isEmpty {
                    MediaPill(text: channels, symbol: "mic")
                }
                if isAudio, let kbps = stream.bitrateKbps, kbps > 0 {
                    MediaPill(text: "\(kbps) Kbps", symbol: "speedometer")
                }
            }
        }
    }
}

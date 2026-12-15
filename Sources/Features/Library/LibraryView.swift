import LumenCore
import SwiftUI

struct LibraryView: View {
    let catalog: CatalogViewModel
    let servers: [ServerConnectionSnapshot]
    let onConnect: () -> Void

    @State private var filter: LibraryFilter = .all
    @State private var sort: LibrarySort = .title
    @State private var serverFilter: UUID?
    @State private var selectedLibrary: MediaLibrary?
    @State private var selectedGenre: String?
    @State private var searchText = ""
    @State private var layout: LibraryLayout = .grid

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !servers.isEmpty {
                    Picker("Tipo", selection: $filter) {
                        ForEach(LibraryFilter.allCases) { option in
                            Text(option.shortTitle).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, LumenTheme.Spacing.lg)
                    .padding(.vertical, LumenTheme.Spacing.xs)
                }
                
                content
                    .lumenScreenBackground()
            }
            .navigationTitle("Biblioteca")
            .searchable(text: $searchText, prompt: "Buscar películas, series, audiolibros…")
            .toolbar { toolbarContent }
            .navigationDestination(for: LibraryEntry.self) { entry in
                switch entry {
                case .video(let item):
                    MediaDetailView(item: item)
                case .audiobook(let item):
                    AudiobookDetailView(item: item)
                }
            }
            .refreshable {
                await catalog.reload(servers: servers)
                await catalog.loadLibrary(servers: servers, force: true)
            }
            .task(id: serverSignature) {
                await catalog.loadLibrary(servers: servers)
            }
            .onChange(of: filter) { _, newFilter in
                if let lib = selectedLibrary {
                    let matches: Bool
                    switch newFilter {
                    case .all: matches = true
                    case .movies: matches = lib.kind == .movie
                    case .series: matches = lib.kind == .series || lib.kind == .episode
                    case .audiobooks: matches = lib.kind == .audiobook || lib.kind == .podcast
                    }
                    if !matches {
                        selectedLibrary = nil
                    }
                }
                if let genre = selectedGenre, !availableGenres.contains(genre) {
                    selectedGenre = nil
                }
            }
        }
        .tint(LumenTheme.Colors.accent)
    }

    private var serverSignature: String {
        servers.map { "\($0.id.uuidString)|\($0.baseURLString)" }.joined(separator: ",")
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if servers.isEmpty {
            emptyServers
        } else if catalog.isLoadingLibrary && catalog.libraryItems.isEmpty && catalog.allAudiobooks.isEmpty {
            ProgressView("Cargando bibliotecas…")
                .tint(LumenTheme.Colors.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if entries.isEmpty {
            emptyFilter
        } else {
            libraryScroll
        }
    }

    private var libraryScroll: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: LumenTheme.Spacing.md) {
                if !catalog.issues.isEmpty {
                    issueBanner
                }

                if !visibleLibraries.isEmpty {
                    libraryChipsBar
                }

                if !availableGenres.isEmpty {
                    genreChipsBar
                }

                HStack(spacing: 6) {
                    Text(countHeadline)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                    Text("· \(summaryContext)")
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .lineLimit(1)
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)

                switch layout {
                case .grid:
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 132, maximum: 180), spacing: LumenTheme.Spacing.sm, alignment: .top)],
                        alignment: .leading,
                        spacing: LumenTheme.Spacing.lg
                    ) {
                        ForEach(entries) { entry in
                            NavigationLink(value: entry) {
                                switch entry {
                                case .video(let item):
                                    MediaPosterCard(item: item)
                                case .audiobook(let item):
                                    AudiobookCoverCard(item: item)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, LumenTheme.Spacing.lg)

                case .list:
                    LazyVStack(spacing: LumenTheme.Spacing.xs) {
                        ForEach(entries) { entry in
                            NavigationLink(value: entry) {
                                LibraryListRow(entry: entry)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, LumenTheme.Spacing.lg)
                }
            }
            .padding(.vertical, LumenTheme.Spacing.md)
        }
    }

    private var emptyServers: some View {
        ContentUnavailableView {
            Label("Conecta un servidor para continuar", systemImage: "rectangle.stack")
        } description: {
            Text("Añade Plex, Jellyfin o Audiobookshelf desde la pestaña Servidores.")
        } actions: {
            Button("Ir a Servidores", action: onConnect)
                .buttonStyle(.borderedProminent)
                .tint(LumenTheme.Colors.accent)
                .foregroundStyle(LumenTheme.Colors.onAccent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var visibleLibraries: [MediaLibrary] {
        catalog.libraries.filter { library in
            switch filter {
            case .all:
                return true
            case .movies:
                return library.kind == .movie
            case .series:
                return library.kind == .series || library.kind == .episode
            case .audiobooks:
                return library.kind == .audiobook || library.kind == .podcast
            }
        }
    }

    private var libraryChipsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenTheme.Spacing.xs) {
                Button {
                    selectedLibrary = nil
                } label: {
                    Label("Todas las bibliotecas", systemImage: "rectangle.stack")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            selectedLibrary == nil ? LumenTheme.Colors.accent : LumenTheme.Colors.surface,
                            in: Capsule()
                        )
                        .foregroundStyle(selectedLibrary == nil ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
                }
                .buttonStyle(.plain)

                ForEach(visibleLibraries) { library in
                    let isSelected = selectedLibrary?.id == library.id && selectedLibrary?.serverID == library.serverID
                    Button {
                        selectedLibrary = isSelected ? nil : library
                        if !isSelected {
                            switch library.kind {
                            case .movie: filter = .movies
                            case .series, .episode: filter = .series
                            case .audiobook, .podcast: filter = .audiobooks
                            }
                        }
                    } label: {
                        Label(library.title, systemImage: library.kind.symbolName)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? LumenTheme.Colors.accent : LumenTheme.Colors.surface,
                                in: Capsule()
                            )
                            .foregroundStyle(isSelected ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
                            .overlay {
                                if !isSelected {
                                    Capsule().stroke(LumenTheme.Colors.separator, lineWidth: 1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
        }
    }

    private var availableGenres: [String] {
        var counts: [String: Int] = [:]
        for item in videosWithoutGenreFilter {
            for genre in item.genres where !genre.isEmpty {
                counts[genre, default: 0] += 1
            }
        }
        return counts
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .prefix(12)
            .map(\.key)
    }

    private var genreChipsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenTheme.Spacing.xs) {
                Button {
                    selectedGenre = nil
                } label: {
                    Text("Todos")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            selectedGenre == nil ? LumenTheme.Colors.accent : LumenTheme.Colors.elevatedSurface,
                            in: Capsule()
                        )
                        .foregroundStyle(selectedGenre == nil ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
                        .overlay {
                            if selectedGenre != nil {
                                Capsule().stroke(LumenTheme.Colors.separator, lineWidth: 1)
                            }
                        }
                }
                .buttonStyle(.plain)

                ForEach(availableGenres, id: \.self) { genre in
                    let isSelected = selectedGenre == genre
                    Button {
                        selectedGenre = isSelected ? nil : genre
                    } label: {
                        Text(genre)
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                isSelected ? LumenTheme.Colors.accent.opacity(0.2) : LumenTheme.Colors.surface,
                                in: Capsule()
                            )
                            .foregroundStyle(isSelected ? LumenTheme.Colors.accent : LumenTheme.Colors.secondaryText)
                            .overlay {
                                Capsule().stroke(
                                    isSelected ? LumenTheme.Colors.accent : LumenTheme.Colors.separator,
                                    lineWidth: 1
                                )
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
        }
    }

    private var emptyFilter: some View {
        ContentUnavailableView {
            Label("Sin resultados", systemImage: filter.symbolName)
        } description: {
            Text("No hay títulos que coincidan con los filtros actuales.")
        } actions: {
            if filter != .all || selectedLibrary != nil || selectedGenre != nil || !searchText.isEmpty {
                Button("Quitar filtros") {
                    filter = .all
                    selectedLibrary = nil
                    selectedGenre = nil
                    searchText = ""
                }
                .buttonStyle(.bordered)
                .tint(LumenTheme.Colors.accent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Section("Ordenar por") {
                    ForEach(LibrarySort.allCases) { option in
                        Button {
                            sort = option
                        } label: {
                            Label(
                                option.title,
                                systemImage: sort == option ? "checkmark" : option.symbolName
                            )
                        }
                    }
                }

                Section("Servidor") {
                    Button {
                        serverFilter = nil
                    } label: {
                        Label("Todos", systemImage: serverFilter == nil ? "checkmark" : "server.rack")
                    }
                    ForEach(servers) { server in
                        Button {
                            serverFilter = server.id
                        } label: {
                            Label(
                                server.name,
                                systemImage: serverFilter == server.id ? "checkmark" : server.kind.symbolName
                            )
                        }
                    }
                }

                Section("Vista") {
                    Button {
                        layout = layout == .grid ? .list : .grid
                    } label: {
                        Label(
                            layout == .grid ? "Ver como lista" : "Ver como cuadrícula",
                            systemImage: layout == .grid ? "list.bullet" : "square.grid.2x2"
                        )
                    }
                }
            } label: {
                Label("Opciones", systemImage: "line.3.horizontal.decrease.circle")
            }
        }
    }

    private var issueBanner: some View {
        Label(
            catalog.isOffline
                ? "Sin conexión con algunos servidores. Mostrando lo que ya está cargado."
                : "Algunos servidores no respondieron al cargar sus bibliotecas.",
            systemImage: catalog.isOffline ? "wifi.slash" : "exclamationmark.triangle"
        )
        .font(.caption)
        .foregroundStyle(LumenTheme.Colors.secondaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(LumenTheme.Spacing.sm)
        .background(
            LumenTheme.Colors.surface,
            in: RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
        )
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    // MARK: - Entries

    private var videosWithoutGenreFilter: [UnifiedMediaItem] {
        let source = catalog.libraryItems.isEmpty ? catalog.recentlyAdded : catalog.libraryItems
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return source.filter { item in
            guard item.kind.isVideo else { return false }
            switch filter {
            case .all: break
            case .movies: if item.kind != .movie { return false }
            case .series: if item.kind != .series { return false }
            case .audiobooks: return false
            }
            if let serverFilter, !item.sources.contains(where: { $0.serverID == serverFilter }) {
                return false
            }
            if let selectedLibrary {
                guard item.sources.contains(where: { $0.serverID == selectedLibrary.serverID }) else { return false }
                if selectedLibrary.kind.isVideo && item.kind != selectedLibrary.kind {
                    return false
                }
            }
            if !query.isEmpty, !item.title.localizedCaseInsensitiveContains(query) {
                return false
            }
            return true
        }
    }

    private var videos: [UnifiedMediaItem] {
        guard let selectedGenre else { return videosWithoutGenreFilter }
        return videosWithoutGenreFilter.filter { $0.genres.contains(selectedGenre) }
    }

    private var audiobooks: [AudiobookItem] {
        let source = catalog.allAudiobooks.isEmpty
            ? catalog.audiobooksInProgress
            : catalog.allAudiobooks
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return source.filter { item in
            if let serverFilter, item.serverID != serverFilter {
                return false
            }
            if let selectedLibrary, selectedLibrary.kind == .audiobook, item.serverID != selectedLibrary.serverID {
                return false
            }
            if !query.isEmpty {
                let matchesTitle = item.title.localizedCaseInsensitiveContains(query)
                let matchesAuthor = item.author?.localizedCaseInsensitiveContains(query) ?? false
                if !matchesTitle && !matchesAuthor { return false }
            }
            return true
        }
    }

    private var entries: [LibraryEntry] {
        var values: [LibraryEntry] = []
        switch filter {
        case .all:
            values = videos.map(LibraryEntry.video) + audiobooks.map(LibraryEntry.audiobook)
        case .movies:
            values = videos.filter { $0.kind == .movie }.map(LibraryEntry.video)
        case .series:
            values = videos.filter { $0.kind == .series }.map(LibraryEntry.video)
        case .audiobooks:
            values = audiobooks.map(LibraryEntry.audiobook)
        }

        switch sort {
        case .recent:
            return values.sorted { lhs, rhs in
                let left = lhs.addedAt ?? .distantPast
                let right = rhs.addedAt ?? .distantPast
                if left != right { return left > right }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        case .title:
            return values.sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        case .rating:
            return values.sorted { lhs, rhs in
                let left = lhs.rating ?? -1
                let right = rhs.rating ?? -1
                if left != right { return left > right }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        case .year:
            return values.sorted { lhs, rhs in
                let left = lhs.year ?? 0
                let right = rhs.year ?? 0
                if left != right { return left > right }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
    }

    private var countHeadline: String {
        let count = entries.count
        let noun: String
        switch filter {
        case .all:
            noun = count == 1 ? "título" : "títulos"
        case .movies:
            noun = count == 1 ? "película" : "películas"
        case .series:
            noun = count == 1 ? "serie" : "series"
        case .audiobooks:
            noun = count == 1 ? "audiolibro" : "audiolibros"
        }
        let formattedCount = count.formatted()
        if let selectedGenre {
            return "\(formattedCount) \(noun) de \(selectedGenre)"
        }
        return "\(formattedCount) \(noun)"
    }

    private var summaryContext: String {
        let scopeLabel = selectedLibrary?.title
            ?? serverFilter.flatMap { id in servers.first(where: { $0.id == id })?.name }
            ?? "Todas las bibliotecas"
        return "\(scopeLabel) · \(sort.title)"
    }
}

// MARK: - Models

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all
    case movies
    case series
    case audiobooks

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "Todo"
        case .movies: return "Películas"
        case .series: return "Series"
        case .audiobooks: return "Audiolibros"
        }
    }

    var shortTitle: String { title }

    var symbolName: String {
        switch self {
        case .all: return "rectangle.stack"
        case .movies: return "film"
        case .series: return "tv"
        case .audiobooks: return "headphones"
        }
    }
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case recent
    case title
    case rating
    case year

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recent: return "Recientes"
        case .title: return "Título"
        case .rating: return "Valoración"
        case .year: return "Año"
        }
    }

    var symbolName: String {
        switch self {
        case .recent: return "clock"
        case .title: return "textformat"
        case .rating: return "star"
        case .year: return "calendar"
        }
    }
}

enum LibraryLayout {
    case grid
    case list
}

enum LibraryEntry: Identifiable, Hashable {
    case video(UnifiedMediaItem)
    case audiobook(AudiobookItem)

    var id: String {
        switch self {
        case .video(let item): return "video-\(item.id)"
        case .audiobook(let item): return "audio-\(item.serverID.uuidString)-\(item.id)"
        }
    }

    var title: String {
        switch self {
        case .video(let item): return item.title
        case .audiobook(let item): return item.title
        }
    }

    var addedAt: Date? {
        switch self {
        case .video(let item): return item.addedAt
        case .audiobook(let item): return item.lastUpdatedAt
        }
    }

    var rating: Double? {
        switch self {
        case .video(let item): return item.rating
        case .audiobook: return nil
        }
    }

    var year: Int? {
        switch self {
        case .video(let item): return item.year
        case .audiobook: return nil
        }
    }

    var audiobookItem: AudiobookItem? {
        if case .audiobook(let item) = self { return item }
        return nil
    }
}

// MARK: - List row

struct LibraryListRow: View {
    let entry: LibraryEntry

    var body: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            artwork
                .frame(width: 58, height: entryHeight)
                .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
                        .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .lineLimit(2)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .lineLimit(1)

                if let tertiary {
                    Text(tertiary)
                        .font(.caption2)
                        .foregroundStyle(LumenTheme.Colors.accent)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: LumenTheme.Spacing.xs)

            trailingBadge
        }
        .padding(.vertical, LumenTheme.Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var artwork: some View {
        switch entry {
        case .video(let item):
            RemoteArtwork(url: item.posterURL, symbol: item.kind.symbolName)
        case .audiobook(let item):
            RemoteArtwork(url: item.coverURL, symbol: "headphones")
        }
    }

    @ViewBuilder
    private var trailingBadge: some View {
        switch entry {
        case .video(let item):
            if let kind = item.serverKinds.first {
                SourceBadge(kind: kind, extraCount: max(item.serverKinds.count - 1, 0))
            }
        case .audiobook:
            SourceBadge(kind: .audiobookshelf)
        }
    }

    private var entryHeight: CGFloat {
        switch entry {
        case .video: return 84
        case .audiobook: return 58
        }
    }

    private var subtitle: String {
        switch entry {
        case .video(let item):
            let parts = [item.yearLabel, item.kind.pluralName, item.ratingLabel.map { "★ \($0)" }]
                .compactMap { $0 }
            return parts.joined(separator: " · ")
        case .audiobook(let item):
            let parts = [item.author, item.durationLabel]
                .compactMap { $0 }
            return parts.joined(separator: " · ")
        }
    }

    private var tertiary: String? {
        switch entry {
        case .video(let item):
            return item.sources.first?.resolutionLabel
        case .audiobook(let item):
            return item.progressPercentLabel.map { "Escuchado \($0)" }
        }
    }
}

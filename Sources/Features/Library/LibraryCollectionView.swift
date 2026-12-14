import LumenCore
import SwiftUI

/// Dedicated browser pushed when tapping a library card from Inicio (e.g. Series, Películas, Animación).
struct LibraryCollectionView: View {
    let library: MediaLibrary
    let catalog: CatalogViewModel
    let servers: [ServerConnectionSnapshot]

    @State private var searchText = ""
    @State private var selectedGenre: String?
    @State private var sort: LibrarySort = .title

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: LumenTheme.Spacing.md) {
                if !availableGenres.isEmpty {
                    genreChipsBar
                }

                Text("\(itemsCountLabel) · \(library.serverName)")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .padding(.horizontal, LumenTheme.Spacing.lg)

                if library.kind == .audiobook {
                    if filteredAudiobooks.isEmpty {
                        emptyView
                    } else {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 140, maximum: 185), spacing: LumenTheme.Spacing.sm)],
                            spacing: LumenTheme.Spacing.lg
                        ) {
                            ForEach(filteredAudiobooks) { book in
                                NavigationLink(value: book) {
                                    AudiobookCoverCard(item: book)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, LumenTheme.Spacing.lg)
                    }
                } else {
                    if filteredVideos.isEmpty {
                        emptyView
                    } else {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 132, maximum: 180), spacing: LumenTheme.Spacing.sm)],
                            spacing: LumenTheme.Spacing.lg
                        ) {
                            ForEach(filteredVideos) { item in
                                NavigationLink(value: item) {
                                    MediaPosterCard(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, LumenTheme.Spacing.lg)
                    }
                }
            }
            .padding(.vertical, LumenTheme.Spacing.md)
        }
        .lumenScreenBackground()
        .navigationTitle(library.title)
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $searchText, prompt: "Buscar en \(library.title)…")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(LibrarySort.allCases) { option in
                        Button {
                            sort = option
                        } label: {
                            Label(option.title, systemImage: sort == option ? "checkmark" : option.symbolName)
                        }
                    }
                } label: {
                    Label("Ordenar", systemImage: "arrow.up.arrow.down.circle")
                }
            }
        }
        .task {
            if catalog.libraryItems.isEmpty && catalog.allAudiobooks.isEmpty {
                await catalog.loadLibrary(servers: servers)
            }
        }
        .refreshable {
            await catalog.loadLibrary(servers: servers, force: true)
        }
    }

    private var baseVideos: [UnifiedMediaItem] {
        let source = catalog.libraryItems.isEmpty ? catalog.recentlyAdded : catalog.libraryItems
        return source.filter { item in
            guard item.sources.contains(where: { $0.serverID == library.serverID }) else { return false }
            if library.kind.isVideo {
                return item.kind == library.kind
            }
            return true
        }
    }

    private var availableGenres: [String] {
        var counts: [String: Int] = [:]
        for item in baseVideos {
            for genre in item.genres where !genre.isEmpty {
                counts[genre, default: 0] += 1
            }
        }
        return counts.sorted { $0.value > $1.value }.prefix(12).map(\.key)
    }

    private var filteredVideos: [UnifiedMediaItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = baseVideos.filter { item in
            if let selectedGenre, !item.genres.contains(selectedGenre) { return false }
            if !query.isEmpty, !item.title.localizedCaseInsensitiveContains(query) { return false }
            return true
        }

        switch sort {
        case .recent:
            return filtered.sorted { ($0.addedAt ?? .distantPast) > ($1.addedAt ?? .distantPast) }
        case .title:
            return filtered.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .rating:
            return filtered.sorted { ($0.rating ?? -1) > ($1.rating ?? -1) }
        case .year:
            return filtered.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
        }
    }

    private var filteredAudiobooks: [AudiobookItem] {
        let source = catalog.allAudiobooks.isEmpty ? catalog.audiobooksInProgress : catalog.allAudiobooks
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = source.filter { item in
            guard item.serverID == library.serverID else { return false }
            if !query.isEmpty {
                let matchesTitle = item.title.localizedCaseInsensitiveContains(query)
                let matchesAuthor = item.author?.localizedCaseInsensitiveContains(query) ?? false
                return matchesTitle || matchesAuthor
            }
            return true
        }
        return filtered.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private var itemsCountLabel: String {
        let count = library.kind == .audiobook ? filteredAudiobooks.count : filteredVideos.count
        return "\(count) títulos"
    }

    private var genreChipsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenTheme.Spacing.xs) {
                if selectedGenre != nil {
                    Button {
                        selectedGenre = nil
                    } label: {
                        Label("Todos", systemImage: "xmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(LumenTheme.Colors.elevatedSurface, in: Capsule())
                            .foregroundStyle(LumenTheme.Colors.accent)
                    }
                    .buttonStyle(.plain)
                }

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

    private var emptyView: some View {
        ContentUnavailableView(
            "Sin títulos",
            systemImage: library.kind.symbolName,
            description: Text("No se encontraron elementos en \(library.title) con los filtros actuales.")
        )
        .frame(maxWidth: .infinity)
        .padding(.top, LumenTheme.Spacing.xl)
    }
}

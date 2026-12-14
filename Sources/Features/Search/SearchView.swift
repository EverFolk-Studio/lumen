import LumenCore
import SwiftUI

struct SearchView: View {
    let catalog: CatalogViewModel
    let servers: [ServerConnectionSnapshot]
    let onConnect: () -> Void

    @State private var query = ""

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            content
                .lumenScreenBackground()
                .navigationTitle("Buscar")
                .searchable(
                    text: $query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Buscar en todos tus servidores"
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .task(id: query) {
                    await catalog.search(query, servers: servers)
                }
                .navigationDestination(for: UnifiedMediaItem.self) { item in
                    MediaDetailView(item: item)
                }
                .navigationDestination(for: AudiobookItem.self) { item in
                    AudiobookDetailView(item: item)
                }
        }
        .tint(LumenTheme.Colors.accent)
    }

    @ViewBuilder
    private var content: some View {
        if servers.isEmpty {
            emptyServers
        } else if trimmedQuery.count < 2 {
            idleState
        } else if catalog.isSearching && catalog.searchItems.isEmpty && catalog.searchAudiobooks.isEmpty {
            ProgressView("Buscando en \(servers.count) servidores…")
                .tint(LumenTheme.Colors.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if catalog.searchItems.isEmpty && catalog.searchAudiobooks.isEmpty {
            noResults
        } else {
            results
        }
    }

    // MARK: - Results

    private var results: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: LumenTheme.Spacing.lg) {
                if !catalog.searchIssues.isEmpty {
                    Label(
                        "Algunos servidores no respondieron a la búsqueda.",
                        systemImage: "wifi.slash"
                    )
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .padding(.horizontal, LumenTheme.Spacing.lg)
                }

                HStack(spacing: 6) {
                    Text("\(catalog.searchItems.count + catalog.searchAudiobooks.count) resultados")
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                    if catalog.isSearching {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)

                let movies = catalog.searchItems.filter { $0.kind == .movie }
                let series = catalog.searchItems.filter { $0.kind == .series }
                let episodes = catalog.searchItems.filter { $0.kind == .episode }

                if !movies.isEmpty {
                    resultGroup(title: "Películas", items: movies)
                }
                if !series.isEmpty {
                    resultGroup(title: "Series", items: series)
                }
                if !episodes.isEmpty {
                    resultGroup(title: "Episodios", items: episodes)
                }
                if !catalog.searchAudiobooks.isEmpty {
                    audiobookGroup
                }

                if catalog.isSearching {
                    Text("Actualizando resultados…")
                        .font(.caption2)
                        .foregroundStyle(LumenTheme.Colors.secondaryText.opacity(0.7))
                        .padding(.horizontal, LumenTheme.Spacing.lg)
                }
            }
            .padding(.vertical, LumenTheme.Spacing.md)
        }
    }

    private func resultGroup(title: String, items: [UnifiedMediaItem]) -> some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            SectionHeader(title: title, subtitle: "\(items.count)")
                .padding(.horizontal, LumenTheme.Spacing.lg)

            LazyVStack(spacing: LumenTheme.Spacing.xs) {
                ForEach(items) { item in
                    NavigationLink(value: item) {
                        LibraryListRow(entry: .video(item))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
        }
    }

    private var audiobookGroup: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            SectionHeader(title: "Audiolibros", subtitle: "\(catalog.searchAudiobooks.count)")
                .padding(.horizontal, LumenTheme.Spacing.lg)

            LazyVStack(spacing: LumenTheme.Spacing.xs) {
                ForEach(catalog.searchAudiobooks) { item in
                    NavigationLink(value: item) {
                        LibraryListRow(entry: .audiobook(item))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
        }
    }

    // MARK: - States

    private var idleState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenTheme.Spacing.lg) {
                VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(LumenTheme.Colors.accent)
                        .accessibilityHidden(true)
                    Text("Búsqueda global")
                        .font(LumenTheme.Typography.title)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                    Text("Escribe al menos dos letras para buscar películas, series y audiolibros en todos tus servidores a la vez. Los duplicados se agrupan en una sola ficha.")
                        .font(LumenTheme.Typography.body)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }
                .padding(LumenTheme.Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LumenTheme.Colors.surface,
                    in: RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                        .stroke(LumenTheme.Colors.separator, lineWidth: 1)
                }

                VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
                    Text("Servidores conectados")
                        .font(LumenTheme.Typography.sectionTitle)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                    ForEach(servers) { server in
                        HStack(spacing: LumenTheme.Spacing.xs) {
                            Image(systemName: server.kind.symbolName)
                                .foregroundStyle(LumenTheme.Colors.accent)
                                .frame(width: 24)
                            Text(server.name)
                                .font(.subheadline)
                                .foregroundStyle(LumenTheme.Colors.primaryText)
                                .lineLimit(1)
                            Spacer(minLength: LumenTheme.Spacing.xs)
                            Text(server.kind.displayName)
                                .font(.caption)
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                        }
                    }
                }
                .padding(LumenTheme.Spacing.lg)
                .background(
                    LumenTheme.Colors.surface,
                    in: RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                )
            }
            .padding(LumenTheme.Spacing.lg)
        }
    }

    private var emptyServers: some View {
        ContentUnavailableView {
            Label("Conecta un servidor para buscar", systemImage: "magnifyingglass")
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

    private var noResults: some View {
        ContentUnavailableView {
            Label("Sin resultados", systemImage: "magnifyingglass")
        } description: {
            Text("No encontramos «\(trimmedQuery)» en tus servidores. Prueba con el título original o revisa que las bibliotecas estén conectadas.")
        }
    }
}

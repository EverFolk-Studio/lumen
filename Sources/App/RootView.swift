import LumenCore
import SwiftData
import SwiftUI

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case home
    case liveTV
    case library
    case search
    case servers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Inicio"
        case .liveTV: return "En Directo"
        case .library: return "Biblioteca"
        case .search: return "Buscar"
        case .servers: return "Servidores"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .liveTV: return "antenna.radiowaves.left.and.right"
        case .library: return "rectangle.stack"
        case .search: return "magnifyingglass"
        case .servers: return "server.rack"
        }
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(TDTWebPlaybackCoordinator.self) private var webCoordinator
    @Query(sort: \ServerConnection.createdAt, order: .forward) private var connections: [ServerConnection]

    @State private var selection: AppTab = .home
    @State private var catalog: CatalogViewModel

    init() {
        _catalog = State(initialValue: CatalogViewModel())
    }

    private var servers: [ServerConnectionSnapshot] {
        connections.map(\.snapshot)
    }

    private var refreshToken: String {
        servers
            .map { "\($0.id.uuidString)|\($0.baseURLString)|\($0.kind.rawValue)" }
            .joined(separator: ",")
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if horizontalSizeClass == .regular {
                    padLayout
                } else {
                    phoneLayout
                }
            }
            .tint(LumenTheme.Colors.accent)
            .task(id: refreshToken) {
                await catalog.load(servers: servers)
            }
            .withMiniPlayer()

            RadioMiniPlayerBar()
                .padding(.bottom, horizontalSizeClass == .regular ? 18 : 64)

            if let activeWebChannel = webCoordinator.activeChannel {
                InAppWebPlayerOverlay(channel: activeWebChannel)
            }
        }
    }

    // MARK: - iPhone

    private var phoneLayout: some View {
        TabView(selection: $selection) {
            HomeView(catalog: catalog, servers: servers) {
                selection = .servers
            }
            .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.symbol) }
            .tag(AppTab.home)

            LiveTVView(servers: servers) {
                selection = .servers
            }
            .tabItem { Label(AppTab.liveTV.title, systemImage: AppTab.liveTV.symbol) }
            .tag(AppTab.liveTV)

            LibraryView(catalog: catalog, servers: servers) {
                selection = .servers
            }
            .tabItem { Label(AppTab.library.title, systemImage: AppTab.library.symbol) }
            .tag(AppTab.library)

            SearchView(catalog: catalog, servers: servers) {
                selection = .servers
            }
            .tabItem { Label(AppTab.search.title, systemImage: AppTab.search.symbol) }
            .tag(AppTab.search)

            ServersView(modelContext: modelContext)
                .tabItem { Label(AppTab.servers.title, systemImage: AppTab.servers.symbol) }
                .tag(AppTab.servers)
        }
    }

    // MARK: - iPad

    private var padLayout: some View {
        NavigationSplitView {
            List {
                Section("Lumen") {
                    ForEach(AppTab.allCases) { tab in
                        Button {
                            selection = tab
                        } label: {
                            HStack {
                                Label(tab.title, systemImage: tab.symbol)
                                Spacer(minLength: LumenTheme.Spacing.xs)
                                if selection == tab {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(LumenTheme.Colors.accent)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
                    }
                }

                if !servers.isEmpty {
                    Section("Conectados") {
                        ForEach(servers) { server in
                            HStack(spacing: LumenTheme.Spacing.xs) {
                                Image(systemName: server.kind.symbolName)
                                    .foregroundStyle(LumenTheme.Colors.accent)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(server.name)
                                        .lineLimit(1)
                                    Text(server.kind.displayName)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .navigationTitle("Lumen")
            .listStyle(.sidebar)
        } detail: {
            content(for: selection)
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder
    private func content(for tab: AppTab) -> some View {
        switch tab {
        case .home:
            HomeView(catalog: catalog, servers: servers) {
                selection = .servers
            }
        case .liveTV:
            LiveTVView(servers: servers) {
                selection = .servers
            }
        case .library:
            LibraryView(catalog: catalog, servers: servers) {
                selection = .servers
            }
        case .search:
            SearchView(catalog: catalog, servers: servers) {
                selection = .servers
            }
        case .servers:
            ServersView(modelContext: modelContext)
        }
    }
}

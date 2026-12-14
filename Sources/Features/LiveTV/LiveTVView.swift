import LumenCore
import SwiftUI

enum LiveTVSource: String, CaseIterable, Identifiable {
    case xtream
    case tdt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .xtream: return "Xtream Codes"
        case .tdt: return "TDT España"
        }
    }
}

enum LiveTVMode: String, CaseIterable, Identifiable {
    case channels
    case guide

    var id: String { rawValue }

    var title: String {
        switch self {
        case .channels: return "Canales"
        case .guide: return "Guía"
        }
    }

    var symbol: String {
        switch self {
        case .channels: return "tv"
        case .guide: return "calendar"
        }
    }
}

struct LiveTVView: View {
    let servers: [ServerConnectionSnapshot]
    let onConnect: () -> Void

    @State private var viewModel: LiveTVViewModel
    @State private var tdtViewModel = TDTViewModel()
    @State private var source: LiveTVSource
    @State private var mode: LiveTVMode = .channels
    @State private var isPresentingCategories = false
    @State private var previewChannel: XtreamChannel?
    @State private var playbackRequest: PlaybackRequest?
    @State private var webPlayerChannel: TDTChannel?

    init(servers: [ServerConnectionSnapshot], onConnect: @escaping () -> Void) {
        self.servers = servers
        self.onConnect = onConnect
        _viewModel = State(initialValue: LiveTVViewModel())
        let hasXtream = servers.contains { $0.kind == .xtream }
        _source = State(initialValue: hasXtream ? .xtream : .tdt)
    }

    private var serverSignature: String {
        servers
            .filter { $0.kind == .xtream }
            .map { "\($0.id.uuidString)|\($0.baseURLString)|\($0.username ?? "")" }
            .joined(separator: ",")
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            content
                .lumenScreenBackground()
                .navigationTitle("En Directo")
                .toolbar { toolbar }
                .searchable(
                    text: searchTextBinding,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Buscar canales o programas"
                )
                .task(id: serverSignature) {
                    await viewModel.load(servers: servers)
                }
                .refreshable {
                    if source == .tdt {
                        await tdtViewModel.load(forceRefresh: true)
                    } else {
                        await viewModel.load(servers: servers, force: true)
                    }
                }
                .sheet(isPresented: $isPresentingCategories) {
                    LiveTVCategorySheet(viewModel: viewModel)
                }
                .sheet(item: $previewChannel) { channel in
                    LiveChannelPreviewSheet(channel: channel, viewModel: viewModel) { selected in
                        startPlayback(selected)
                    }
                }
                .fullScreenCover(item: $playbackRequest) { request in
                    VideoPlayerView(request: request)
                }
                .fullScreenCover(item: $webPlayerChannel) { channel in
                    TDTWebPlayerSheet(
                        channel: channel,
                        webChannels: tdtViewModel.channels.filter(\.isWebOnly)
                    )
                }
        }
        .tint(LumenTheme.Colors.accent)
    }

    private var searchTextBinding: Binding<String> {
        Binding(
            get: { source == .tdt ? tdtViewModel.searchText : viewModel.searchText },
            set: { newValue in
                viewModel.searchText = newValue
                tdtViewModel.searchText = newValue
            }
        )
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        VStack(spacing: 0) {
            Picker("Fuente de TV", selection: $source) {
                ForEach(LiveTVSource.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, LumenTheme.Spacing.lg)
            .padding(.top, LumenTheme.Spacing.xs)
            .padding(.bottom, LumenTheme.Spacing.xs)

            if source == .tdt {
                TDTChannelsContent(
                    viewModel: tdtViewModel,
                    onPlayStream: { request in
                        playbackRequest = request
                    },
                    onPlayWeb: { channel in
                        webPlayerChannel = channel
                    }
                )
            } else if viewModel.servers.isEmpty {
                onboarding
            } else if viewModel.isLoading && !viewModel.hasLoaded {
                loadingState
            } else {
                header
                modePicker
                if mode == .channels {
                    channelsContent
                } else {
                    EPGGuideView(viewModel: viewModel) { channel in
                        startPlayback(channel)
                    }
                }
            }
        }
    }

    private var onboarding: some View {
        ContentUnavailableView {
            Label("Sin TV en directo", systemImage: "antenna.radiowaves.left.and.right")
        } description: {
            Text("Añade un servidor Xtream Codes desde Servidores para ver canales y la guía EPG.")
        } actions: {
            Button("Añadir Xtream Codes", action: onConnect)
                .buttonStyle(.borderedProminent)
                .tint(LumenTheme.Colors.accent)
                .foregroundStyle(LumenTheme.Colors.onAccent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var loadingState: some View {
        VStack(spacing: LumenTheme.Spacing.md) {
            ProgressView()
                .controlSize(.large)
                .tint(LumenTheme.Colors.accent)
            Text("Cargando canales y guía…")
                .font(LumenTheme.Typography.body)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            HStack(alignment: .center, spacing: LumenTheme.Spacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(LumenTheme.Typography.sectionTitle)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                        .lineLimit(1)
                    Text(viewModel.statusSubtitle)
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if viewModel.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Actualizando canales")
                }
            }

            if viewModel.servers.count > 1 {
                serverChips
            }
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
        .padding(.top, LumenTheme.Spacing.sm)
        .padding(.bottom, LumenTheme.Spacing.xs)
    }

    private var statusTitle: String {
        if let selectedServerID = viewModel.selectedServerID,
           let server = viewModel.servers.first(where: { $0.id == selectedServerID }) {
            return server.name
        }
        if viewModel.servers.count == 1, let server = viewModel.servers.first {
            return server.name
        }
        return "Todos los servidores"
    }

    private var serverChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenTheme.Spacing.xs) {
                chip(title: "Todos", isSelected: viewModel.selectedServerID == nil) {
                    viewModel.selectServer(nil)
                }
                ForEach(viewModel.servers) { server in
                    chip(
                        title: server.name,
                        isSelected: viewModel.selectedServerID == server.id
                    ) {
                        viewModel.selectServer(server.id)
                    }
                }
            }
        }
    }

    private var modePicker: some View {
        Picker("Vista", selection: $mode) {
            ForEach(LiveTVMode.allCases) { item in
                Label(item.title, systemImage: item.symbol).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, LumenTheme.Spacing.lg)
        .padding(.bottom, LumenTheme.Spacing.sm)
        .accessibilityLabel("Vista de TV en directo")
    }

    // MARK: - Channels

    private var channelsContent: some View {
        VStack(spacing: 0) {
            categoryChips
            TimelineView(.periodic(from: .now, by: 20)) { context in
                channelList(at: context.date)
            }
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenTheme.Spacing.xs) {
                ForEach(LiveTVViewModel.Filter.allCases) { filter in
                    filterChip(filter)
                }

                if !viewModel.visibleCategories.isEmpty {
                    Divider().frame(height: 22)
                }

                ForEach(viewModel.visibleCategories) { entry in
                    chip(
                        title: entry.category.categoryName,
                        isSelected: viewModel.selectedCategory == entry
                    ) {
                        viewModel.selectCategory(entry)
                    }
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
        }
        .padding(.bottom, LumenTheme.Spacing.sm)
    }

    private func filterChip(_ filter: LiveTVViewModel.Filter) -> some View {
        let isSelected = viewModel.filter == filter
        return Button {
            viewModel.filter = filter
        } label: {
            Label(filter.title, systemImage: filter.symbol)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
                .background(
                    isSelected ? LumenTheme.Colors.accent : LumenTheme.Colors.elevatedSurface,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func chip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
                .background(
                    isSelected ? LumenTheme.Colors.accent : LumenTheme.Colors.elevatedSurface,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func channelList(at date: Date) -> some View {
        let channels = viewModel.filteredChannels
        if channels.isEmpty {
            emptyChannels
        } else {
            ScrollView {
                LazyVStack(spacing: LumenTheme.Spacing.sm) {
                    if !viewModel.issues.isEmpty {
                        issuesBanner
                    }

                    ForEach(channels) { channel in
                        let pair = viewModel.nowAndNext(for: channel, at: date)
                        ChannelCard(
                            channel: channel,
                            now: pair.current,
                            next: pair.next,
                            date: date,
                            isFavorite: viewModel.isFavorite(channel),
                            onToggleFavorite: {
                                viewModel.toggleFavorite(channel)
                            },
                            onSelect: {
                                startPlayback(channel)
                            }
                        )
                        .contextMenu {
                            Button {
                                startPlayback(channel)
                            } label: {
                                Label("Reproducir", systemImage: "play.fill")
                            }

                            Button {
                                previewChannel = channel
                            } label: {
                                Label("Ver información", systemImage: "info.circle")
                            }

                            Button {
                                viewModel.toggleFavorite(channel)
                            } label: {
                                Label(
                                    viewModel.isFavorite(channel) ? "Quitar de favoritos" : "Añadir a favoritos",
                                    systemImage: viewModel.isFavorite(channel) ? "star.slash" : "star"
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)
                .padding(.vertical, LumenTheme.Spacing.md)
            }
            .task(id: viewModel.epgRequestKey) {
                await viewModel.ensureEPG(for: channels)
            }
        }
    }

    private var emptyChannels: some View {
        ContentUnavailableView {
            Label("No hay canales", systemImage: "antenna.radiowaves.left.and.right.slash")
        } description: {
            if viewModel.searchText.isEmpty {
                Text("Prueba con otra categoría o vuelve a mostrar las categorías ocultas.")
            } else {
                Text("Ningún canal coincide con «\(viewModel.searchText)».")
            }
        } actions: {
            Button("Gestionar categorías") {
                isPresentingCategories = true
            }
            .buttonStyle(.borderedProminent)
            .tint(LumenTheme.Colors.accent)
            .foregroundStyle(LumenTheme.Colors.onAccent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var issuesBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(viewModel.issues) { issue in
                Label("\(issue.serverName): \(issue.message)", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.danger)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(LumenTheme.Spacing.sm)
        .background(
            LumenTheme.Colors.surface,
            in: RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
                .stroke(LumenTheme.Colors.danger.opacity(0.4), lineWidth: 1)
        }
    }

    // MARK: - Playback

    private func startPlayback(_ channel: XtreamChannel) {
        viewModel.recordRecent(channel)
        let pair = viewModel.nowAndNext(for: channel)
        var channels = viewModel.filteredChannels
        if !channels.contains(where: { $0.id == channel.id }) {
            channels.insert(channel, at: 0)
        }
        if channels.isEmpty {
            channels = [channel]
        }
        playbackRequest = .liveChannel(
            channel: channel,
            allChannels: channels,
            nowProgram: pair.current
        )
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                isPresentingCategories = true
            } label: {
                Label("Ocultar categorías", systemImage: "eye.slash")
            }
            .disabled(viewModel.manageableCategories.isEmpty)
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button {
                Task {
                    await viewModel.load(servers: servers, force: true)
                }
            } label: {
                Label("Actualizar", systemImage: "arrow.clockwise")
            }
            .disabled(viewModel.isLoading)
        }
    }
}

// MARK: - Channel card

struct ChannelLogo: View {
    let url: URL?
    var size: CGFloat = 52

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(LumenTheme.Colors.elevatedSurface)

            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: size * 0.38, weight: .semibold))
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }
            }
            .padding(size * 0.14)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct LiveBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color.white)
                .frame(width: 5, height: 5)
            Text("EN VIVO")
                .font(.caption2.weight(.heavy))
                .tracking(0.5)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(LumenTheme.Colors.live, in: Capsule())
        .accessibilityLabel("En directo")
    }
}

private struct ChannelCard: View {
    let channel: XtreamChannel
    let now: XtreamEPGProgram?
    let next: XtreamEPGProgram?
    let date: Date
    let isFavorite: Bool
    let onToggleFavorite: () -> Void
    let onSelect: () -> Void

    @State private var favoriteFeedback = 0

    var body: some View {
        HStack(alignment: .top, spacing: LumenTheme.Spacing.sm) {
            Button(action: onSelect) {
                HStack(alignment: .top, spacing: LumenTheme.Spacing.sm) {
                    ChannelLogo(url: channel.streamIconURL)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(channel.name)
                            .font(LumenTheme.Typography.sectionTitle)
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                            .lineLimit(1)

                        if let now {
                            HStack(spacing: 6) {
                                LiveBadge()
                                Text(now.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(LumenTheme.Colors.primaryText)
                                    .lineLimit(1)
                            }
                            LumenProgressBar(value: now.progress(at: date))
                            Text(now.timeRangeLabel)
                                .font(.caption2)
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                        } else {
                            Text("Sin información EPG")
                                .font(.caption)
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                        }

                        if let next {
                            Text("A continuación · \(next.title)")
                                .font(.caption)
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint("Abre la vista previa del canal")

            Button {
                onToggleFavorite()
                favoriteFeedback += 1
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.title3)
                    .foregroundStyle(isFavorite ? LumenTheme.Colors.accent : LumenTheme.Colors.secondaryText)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: favoriteFeedback)
            .accessibilityLabel(isFavorite ? "Quitar de favoritos" : "Añadir a favoritos")
        }
        .padding(LumenTheme.Spacing.sm)
        .background(
            LumenTheme.Colors.surface,
            in: RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                .stroke(LumenTheme.Colors.separator, lineWidth: 1)
        }
    }

    private var accessibilityLabel: String {
        var parts = [channel.name]
        if let now {
            parts.append("En directo: \(now.title)")
        }
        if let next {
            parts.append("A continuación: \(next.title)")
        }
        return parts.joined(separator: ". ")
    }
}

// MARK: - Preview sheet

struct LiveChannelPreviewSheet: View {
    let channel: XtreamChannel
    let viewModel: LiveTVViewModel
    let onPlay: (XtreamChannel) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    let pair = viewModel.nowAndNext(for: channel, at: context.date)
                    VStack(alignment: .leading, spacing: LumenTheme.Spacing.lg) {
                        header(pair: pair, date: context.date)
                        epgCard(pair: pair, date: context.date)
                        signalCard
                        playbackCard
                    }
                    .padding(LumenTheme.Spacing.lg)
                }
            }
            .background(LumenTheme.Colors.background)
            .navigationTitle("Vista previa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func header(pair: LiveTVViewModel.NowAndNext, date: Date) -> some View {
        HStack(alignment: .center, spacing: LumenTheme.Spacing.md) {
            ChannelLogo(url: channel.streamIconURL, size: 72)

            VStack(alignment: .leading, spacing: 4) {
                Text(channel.name)
                    .font(LumenTheme.Typography.title)
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .lineLimit(2)

                Text(channel.serverName.isEmpty ? "Xtream Codes" : channel.serverName)
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)

                if pair.current != nil {
                    LiveBadge()
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func epgCard(pair: LiveTVViewModel.NowAndNext, date: Date) -> some View {
        SectionCard(title: "Guía EPG", symbol: "calendar") {
            if let current = pair.current {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        LiveBadge()
                        Text(current.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                            .lineLimit(1)
                    }
                    Text(current.timeRangeLabel)
                        .font(.caption2)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                    LumenProgressBar(value: current.progress(at: date))
                    if !current.description.isEmpty {
                        Text(current.description)
                            .font(.caption)
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                            .lineLimit(3)
                    }
                }
            } else {
                Text("Sin programación disponible para este canal.")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
            }

            if let next = pair.next {
                Divider()
                VStack(alignment: .leading, spacing: 2) {
                    Text("A continuación")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                    Text(next.title)
                        .font(.subheadline)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                        .lineLimit(1)
                    Text(next.timeRangeLabel)
                        .font(.caption2)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }
            }
        }
    }

    private var signalCard: some View {
        SectionCard(title: "Señal", symbol: "antenna.radiowaves.left.and.right") {
            HStack(spacing: LumenTheme.Spacing.sm) {
                StreamTypePill(
                    title: "HLS",
                    subtitle: ".m3u8",
                    isAvailable: channel.hlsStreamURL != nil
                )
                StreamTypePill(
                    title: "TS",
                    subtitle: ".ts",
                    isAvailable: channel.tsStreamURL != nil
                )
            }
            Text("Las URLs directas se generan con tus credenciales y no se muestran por seguridad.")
                .font(.caption2)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
        }
    }

    private var playbackCard: some View {
        SectionCard(title: "Reproducción", symbol: "play.rectangle") {
            Text("Abre el reproductor para ver este canal en directo con zapping rápido y guía EPG.")
                .font(.caption)
                .foregroundStyle(LumenTheme.Colors.secondaryText)

            Button {
                onPlay(channel)
                dismiss()
            } label: {
                Label("Reproducir", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(LumenTheme.Colors.accent)
            .foregroundStyle(LumenTheme.Colors.onAccent)
            .controlSize(.large)
        }
    }
}

// MARK: - Categories sheet

struct LiveTVCategorySheet: View {
    let viewModel: LiveTVViewModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.manageableCategories.isEmpty {
                    ContentUnavailableView(
                        "Sin categorías",
                        systemImage: "eye.slash",
                        description: Text("Conecta un servidor Xtream Codes para gestionar categorías.")
                    )
                } else {
                    List {
                        Section {
                            ForEach(viewModel.manageableCategories) { entry in
                                Toggle(isOn: binding(for: entry)) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.category.categoryName)
                                            .foregroundStyle(LumenTheme.Colors.primaryText)
                                        Text(entry.serverName)
                                            .font(.caption)
                                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                                    }
                                }
                                .tint(LumenTheme.Colors.accent)
                            }
                        } footer: {
                            Text("Los canales de las categorías desactivadas se ocultan en Canales y en la Guía.")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .navigationTitle("Ocultar categorías")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func binding(for entry: LiveTVViewModel.CategoryEntry) -> Binding<Bool> {
        Binding(
            get: {
                !viewModel.isCategoryHidden(entry.category.categoryID, serverID: entry.serverID)
            },
            set: { isVisible in
                viewModel.setCategoryHidden(
                    entry.category.categoryID,
                    serverID: entry.serverID,
                    hidden: !isVisible
                )
            }
        )
    }
}

// MARK: - Shared cards

struct SectionCard<Content: View>: View {
    let title: String
    let symbol: String
    let content: Content

    init(title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            Label(title, systemImage: symbol)
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)
            content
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
    }
}

struct StreamTypePill: View {
    let title: String
    let subtitle: String
    let isAvailable: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(LumenTheme.Colors.primaryText)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, LumenTheme.Spacing.sm)
        .padding(.vertical, LumenTheme.Spacing.xs)
        .background(
            isAvailable ? LumenTheme.Colors.accent.opacity(0.16) : LumenTheme.Colors.elevatedSurface,
            in: RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
                .stroke(
                    isAvailable ? LumenTheme.Colors.accent.opacity(0.5) : LumenTheme.Colors.separator,
                    lineWidth: 1
                )
        }
        .opacity(isAvailable ? 1 : 0.5)
    }
}

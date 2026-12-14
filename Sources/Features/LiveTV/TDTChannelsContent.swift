import LumenCore
import SwiftUI

/// TDT España TV & Radio browser (TDTChannels + iptv-org merged) with Mediaset web-only support.
struct TDTChannelsContent: View {
    @Environment(RadioPlayerManager.self) private var radioPlayer
    @Bindable var viewModel: TDTViewModel
    let onPlayStream: (PlaybackRequest) -> Void
    let onPlayWeb: (TDTChannel) -> Void

    var body: some View {
        VStack(spacing: 0) {
            kindPicker
            ambitBar

            if viewModel.isLoading && viewModel.channels.isEmpty {
                ProgressView("Cargando TDT España…")
                    .tint(LumenTheme.Colors.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = viewModel.errorMessage, viewModel.channels.isEmpty {
                ContentUnavailableView {
                    Label("No se pudo cargar TDT España", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("Reintentar") {
                        Task { await viewModel.load(forceRefresh: true) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LumenTheme.Colors.accent)
                    .foregroundStyle(LumenTheme.Colors.onAccent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.filteredChannels.isEmpty {
                ContentUnavailableView(
                    "Sin canales",
                    systemImage: viewModel.mediaKind == .radio ? "radio" : "antenna.radiowaves.left.and.right",
                    description: Text("No hay emisoras o canales que coincidan con tu filtro.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: LumenTheme.Spacing.xs) {
                        ForEach(viewModel.filteredChannels) { channel in
                            TDTChannelRow(
                                channel: channel,
                                epg: viewModel.nowAndNext(for: channel),
                                isFavorite: viewModel.isFavorite(channel),
                                isActiveRadio: radioPlayer.currentStation?.id == channel.id && radioPlayer.isPlaying,
                                onTap: {
                                    if channel.isRadio {
                                        radioPlayer.play(channel)
                                    } else if let request = viewModel.playbackRequest(for: channel) {
                                        onPlayStream(request)
                                    } else if channel.isWebOnly {
                                        onPlayWeb(channel)
                                    }
                                },
                                onToggleFavorite: {
                                    viewModel.toggleFavorite(channel)
                                }
                            )
                        }
                    }
                    .padding(.horizontal, LumenTheme.Spacing.lg)
                    .padding(.vertical, LumenTheme.Spacing.sm)
                }
            }
        }
        .task {
            await viewModel.load()
        }
        .refreshable {
            await viewModel.load(forceRefresh: true)
        }
    }

    private var kindPicker: some View {
        Picker("Tipo TDT", selection: $viewModel.mediaKind) {
            ForEach(TDTMediaKind.allCases) { kind in
                Text(kind.title).tag(kind)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, LumenTheme.Spacing.lg)
        .padding(.vertical, LumenTheme.Spacing.xxs)
        .onChange(of: viewModel.mediaKind) { _, _ in
            viewModel.selectedAmbit = nil
        }
    }

    private var ambitBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenTheme.Spacing.xs) {
                chip(
                    title: "Todos",
                    isSelected: !viewModel.showsFavoritesOnly && viewModel.selectedAmbit == nil
                ) {
                    viewModel.showsFavoritesOnly = false
                    viewModel.selectedAmbit = nil
                }

                chip(
                    title: "Favoritos",
                    symbol: "star.fill",
                    isSelected: viewModel.showsFavoritesOnly
                ) {
                    viewModel.showsFavoritesOnly.toggle()
                }

                ForEach(viewModel.ambits, id: \.self) { ambit in
                    let isSelected = !viewModel.showsFavoritesOnly && viewModel.selectedAmbit == ambit
                    chip(title: ambit, isSelected: isSelected) {
                        viewModel.showsFavoritesOnly = false
                        viewModel.selectedAmbit = isSelected ? nil : ambit
                    }
                }
            }
            .padding(.horizontal, LumenTheme.Spacing.lg)
            .padding(.vertical, LumenTheme.Spacing.xs)
        }
    }

    private func chip(
        title: String,
        symbol: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.caption2)
                }
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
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

private struct TDTChannelRow: View {
    let channel: TDTChannel
    let epg: (now: XtreamEPGProgram?, next: XtreamEPGProgram?)
    let isFavorite: Bool
    let isActiveRadio: Bool
    let onTap: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            Button(action: onTap) {
                HStack(spacing: LumenTheme.Spacing.sm) {
                    AsyncImage(url: channel.logoURL) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFit()
                        default:
                            Image(systemName: channel.isRadio ? "radio" : "tv")
                                .font(.title3)
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                        }
                    }
                    .frame(width: 48, height: 48)
                    .padding(4)
                    .background(LumenTheme.Colors.elevatedSurface, in: RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(channel.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(LumenTheme.Colors.primaryText)
                                .lineLimit(1)

                            Text(badgeTitle)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(badgeColor, in: Capsule())
                        }

                        if let now = epg.now {
                            Text(now.title)
                                .font(.caption)
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                                .lineLimit(1)
                            ProgressView(value: now.progress())
                                .tint(LumenTheme.Colors.accent)
                                .scaleEffect(y: 0.7)
                        } else {
                            Text(isActiveRadio ? "Sonando en directo" : channel.ambit)
                                .font(.caption)
                                .foregroundStyle(isActiveRadio ? LumenTheme.Colors.accent : LumenTheme.Colors.secondaryText)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onToggleFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.subheadline)
                    .foregroundStyle(isFavorite ? LumenTheme.Colors.accent : LumenTheme.Colors.secondaryText)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Quitar \(channel.name) de favoritos" : "Añadir \(channel.name) a favoritos")
        }
        .padding(LumenTheme.Spacing.sm)
        .background(
            LumenTheme.Colors.surface,
            in: RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                .stroke(isActiveRadio ? LumenTheme.Colors.accent : LumenTheme.Colors.separator, lineWidth: 1)
        }
    }

    private var badgeTitle: String {
        if channel.isRadio { return "RADIO" }
        return channel.isWebOnly ? "WEB" : "DIRECTO"
    }

    private var badgeColor: Color {
        if channel.isRadio || channel.isWebOnly { return LumenTheme.Colors.accent }
        return LumenTheme.Colors.live
    }
}

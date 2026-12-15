import LumenCore
import SwiftUI
import UIKit

/// Full-screen OLED player with auto-hiding controls, live zapping and stats.
struct VideoPlayerView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var controller: LumenPlayerController
    @State private var hudVisible = true
    @State private var hideSequence = 0
    @State private var isShowingStats = false
    @State private var isShowingSubtitles = false
    @State private var isShowingZapping = false
    @State private var isShowingWatchParty = false
    @State private var isShowingSources = false
    @State private var isScrubbing = false
    @State private var scrubPosition: Double = 0

    init(request: PlaybackRequest) {
        _controller = State(initialValue: LumenPlayerController(request: request))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            LumenPlayerSurface(controller: controller)
                .ignoresSafeArea()

            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture {
                    toggleHUD()
                }

            if controller.isBuffering && controller.errorMessage == nil {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .allowsHitTesting(false)
                    .accessibilityLabel("Cargando vídeo")
            }

            if let error = controller.errorMessage {
                errorCard(error)
            }

            if hudVisible {
                hud
                    .transition(.opacity)
            }

            if isShowingStats {
                statsOverlay
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .task {
            controller.start()
            bumpInteraction()
        }
        .task(id: hideSequence) {
            guard hudVisible else { return }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                hudVisible = false
            }
        }
        .onDisappear {
            controller.stop()
        }
        .onChange(of: controller.isPlaying) { _, _ in
            bumpInteraction()
        }
        .sheet(isPresented: $isShowingSubtitles) {
            SubtitleAppearanceSheet(controller: controller)
        }
        .sheet(isPresented: $isShowingWatchParty) {
            WatchPartySheet(
                mediaTitle: controller.request.title,
                mediaKey: controller.request.item?.id ?? controller.request.title
            )
        }
        .sheet(isPresented: $isShowingZapping) {
            QuickZappingDrawer(
                channels: controller.request.allChannels,
                currentChannelID: controller.request.channel?.id
            ) { channel in
                controller.switchChannel(channel)
                isShowingZapping = false
            }
        }
        .sheet(isPresented: $isShowingSources) {
            PlayerSourcePickerSheet(
                sources: controller.request.item?.sources ?? [],
                selectedSourceID: controller.request.source?.id
            ) { copy in
                controller.switchCopy(copy)
                isShowingSources = false
            }
        }
    }

    // MARK: - HUD

    private var hud: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            if controller.errorMessage == nil {
                centerControls
            }
            Spacer(minLength: 0)
            bottomBar
        }
        .padding(.horizontal, 20)
        .safeAreaPadding(.top, 8)
        .safeAreaPadding(.bottom, 8)
        .background {
            LinearGradient(
                colors: [
                    .black.opacity(0.72),
                    .clear,
                    .clear,
                    .black.opacity(0.78)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar reproductor")

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(controller.request.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if controller.isLive {
                        LiveBadge()
                    }
                }

                if let program = controller.request.nowProgram, controller.isLive {
                    Text(program.title)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                } else if let subtitle = controller.request.subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            AirPlayRoutePicker()
                .frame(width: 36, height: 36)

            if !controller.isLive {
                hudButton(
                    systemName: WatchPartySession.shared.isConnected ? "person.2.fill" : "person.2"
                ) {
                    isShowingWatchParty = true
                }
                .accessibilityLabel("Watch Party")
            }

            hudButton(systemName: controller.isPictureInPictureActive ? "pip.exit" : "pip.enter") {
                controller.togglePictureInPicture()
            }
            .accessibilityLabel(controller.isPictureInPictureActive ? "Salir de imagen en imagen" : "Imagen en imagen")

            hudButton(systemName: isShowingStats ? "chart.bar.xaxis.circle.fill" : "chart.bar.xaxis") {
                isShowingStats.toggle()
            }
            .accessibilityLabel("Estadísticas de reproducción")

            trackMenu
        }
    }

    private var centerControls: some View {
        HStack(spacing: 34) {
            if controller.isLive {
                centerButton(systemName: "backward.end.fill", label: "Canal anterior") {
                    controller.previousChannel()
                }
            } else {
                centerButton(systemName: "gobackward.10", label: "Retroceder 10 segundos") {
                    controller.skip(by: -10)
                }
            }

            Button {
                bumpInteraction()
                controller.playPause()
            } label: {
                Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay {
                        Circle().stroke(Color.white.opacity(0.16), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(controller.isPlaying ? "Pausar" : "Reproducir")

            if controller.isLive {
                centerButton(systemName: "forward.end.fill", label: "Canal siguiente") {
                    controller.nextChannel()
                }
            } else {
                centerButton(systemName: "goforward.10", label: "Avanzar 10 segundos") {
                    controller.skip(by: 10)
                }
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            if controller.isLive {
                liveProgress
            } else if controller.duration > 0 {
                vodProgress
            }

            HStack(spacing: 12) {
                if controller.isLive {
                    Button {
                        bumpInteraction()
                        isShowingZapping = true
                    } label: {
                        Label("Zapping rápido", systemImage: "list.bullet.rectangle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(controller.request.allChannels.count <= 1)

                    Spacer(minLength: 0)

                    Text(controller.liveStreamFormat.displayName)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.1), in: Capsule())

                    Text("\(controller.request.allChannels.count) canales")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                } else {
                    if let item = controller.request.item, item.sources.count > 1 {
                        Button {
                            bumpInteraction()
                            isShowingSources = true
                        } label: {
                            Label(
                                controller.request.source?.serverName ?? "Fuente",
                                systemImage: "rectangle.stack"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 0)

                    Button {
                        bumpInteraction()
                        controller.toggleAspectFill()
                    } label: {
                        Label(
                            controller.isFilling ? "Rellenar" : "Ajustar",
                            systemImage: controller.isFilling
                                ? "rectangle.arrowtriangle.2.inward"
                                : "rectangle.arrowtriangle.2.outward"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Text(speedLabel)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.1), in: Capsule())
                }
            }
        }
    }

    private var vodProgress: some View {
        HStack(spacing: 12) {
            Text(timeLabel(isScrubbing ? scrubPosition : controller.currentTime))
                .font(.system(.caption2, design: .monospaced, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 50, alignment: .leading)

            Slider(
                value: Binding(
                    get: { isScrubbing ? scrubPosition : controller.currentTime },
                    set: { scrubPosition = $0 }
                ),
                in: 0...max(controller.duration, 1),
                onEditingChanged: { editing in
                    bumpInteraction()
                    if editing {
                        isScrubbing = true
                        scrubPosition = controller.currentTime
                    } else {
                        controller.seek(to: scrubPosition)
                        isScrubbing = false
                    }
                }
            )
            .tint(LumenTheme.Colors.accent)
            .accessibilityLabel("Posición de reproducción")

            Text("-\(timeLabel(max(0, controller.duration - (isScrubbing ? scrubPosition : controller.currentTime))))")
                .font(.system(.caption2, design: .monospaced, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 54, alignment: .trailing)
        }
    }

    private var liveProgress: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            VStack(alignment: .leading, spacing: 7) {
                if let program = controller.request.nowProgram {
                    HStack(spacing: 7) {
                        LiveBadge()
                        Text(program.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text("Ahora")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(LumenTheme.Colors.accent)
                    }

                    LumenProgressBar(value: program.progress(at: context.date))

                    HStack {
                        Text(program.timeRangeLabel)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                        Spacer(minLength: 0)
                        Text("Ahora y siguiente en la guía EPG")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                } else {
                    HStack(spacing: 7) {
                        LiveBadge()
                        Text("Sin información EPG para este canal")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private var statsOverlay: some View {
        VStack {
            HStack {
                Spacer(minLength: 0)
                StatsForNerdsOverlay(stats: controller.statsSnapshot)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 66)
        .padding(.horizontal, 16)
        .transition(.opacity)
        .allowsHitTesting(false)
    }

    private var trackMenu: some View {
        Menu {
            if !controller.audioTracks.isEmpty {
                Section("Audio") {
                    ForEach(controller.audioTracks) { track in
                        Button {
                            bumpInteraction()
                            controller.selectAudioTrack(id: track.id)
                        } label: {
                            Label(
                                track.displayName,
                                systemImage: controller.selectedAudioTrackID == track.id ? "checkmark" : "speaker.wave.2"
                            )
                        }
                    }
                }
            }

            Section("Subtítulos") {
                Button {
                    bumpInteraction()
                    controller.selectSubtitleTrack(id: nil)
                } label: {
                    Label(
                        "Desactivados",
                        systemImage: controller.selectedSubtitleTrackID == nil ? "checkmark" : "captions.bubble"
                    )
                }

                ForEach(controller.subtitleTracks) { track in
                    Button {
                        bumpInteraction()
                        controller.selectSubtitleTrack(id: track.id)
                    } label: {
                        Label(
                            track.displayName,
                            systemImage: controller.selectedSubtitleTrackID == track.id ? "checkmark" : "captions.bubble"
                        )
                    }
                }

                Button {
                    bumpInteraction()
                    isShowingSubtitles = true
                } label: {
                    Label("Personalizar aspecto…", systemImage: "textformat.size")
                }
            }

            Section("Velocidad") {
                ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                    Button {
                        bumpInteraction()
                        controller.setRate(rate)
                    } label: {
                        Label(
                            speedTitle(rate),
                            systemImage: abs(controller.rate - rate) < 0.01 ? "checkmark" : "speedometer"
                        )
                    }
                }
            }
        } label: {
            Image(systemName: "captions.bubble")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel("Audio, subtítulos y velocidad")
    }

    // MARK: - Components

    private func hudButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button {
            bumpInteraction()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
    }

    private func centerButton(
        systemName: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            bumpInteraction()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func errorCard(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(LumenTheme.Colors.accent)
            Text("No se pudo reproducir")
                .font(.headline)
                .foregroundStyle(.white)
            Text(message)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .lineLimit(4)
            HStack(spacing: 10) {
                Button("Reintentar") {
                    controller.retry()
                    bumpInteraction()
                }
                .buttonStyle(.borderedProminent)
                .tint(LumenTheme.Colors.accent)
                .foregroundStyle(LumenTheme.Colors.onAccent)

                Button("Cerrar") {
                    close()
                }
                .buttonStyle(.bordered)
                .tint(.white)
            }
        }
        .padding(22)
        .frame(maxWidth: 320)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                .stroke(LumenTheme.Colors.separator, lineWidth: 1)
        }
        .padding(24)
    }

    // MARK: - Actions

    private func close() {
        controller.stop()
        dismiss()
    }

    private func toggleHUD() {
        withAnimation(.easeInOut(duration: 0.2)) {
            hudVisible.toggle()
        }
        if hudVisible {
            bumpInteraction()
        }
    }

    private func bumpInteraction() {
        hudVisible = true
        hideSequence += 1
    }

    // MARK: - Formatting

    private func timeLabel(_ value: TimeInterval) -> String {
        guard value.isFinite, value >= 0 else { return "0:00" }
        let total = Int(value.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    private var speedLabel: String {
        speedTitle(controller.rate)
    }

    private func speedTitle(_ rate: Double) -> String {
        if abs(rate - 1.0) < 0.01 { return "1×" }
        return String(format: "%.2g×", rate)
    }
}

// MARK: - Quick zapping drawer

private struct QuickZappingDrawer: View {
    let channels: [XtreamChannel]
    let currentChannelID: String?
    let onSelect: (XtreamChannel) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filteredChannels: [XtreamChannel] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return channels }
        return channels.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filteredChannels) { channel in
                    Button {
                        onSelect(channel)
                        dismiss()
                    } label: {
                        HStack(spacing: LumenTheme.Spacing.sm) {
                            ChannelLogo(url: channel.streamIconURL, size: 44)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(channel.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(LumenTheme.Colors.primaryText)
                                    .lineLimit(1)
                                Text(channel.serverName.isEmpty ? "Xtream Codes" : channel.serverName)
                                    .font(.caption2)
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 0)

                            if channel.id == currentChannelID {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(LumenTheme.Colors.accent)
                            } else {
                                Image(systemName: "play.circle")
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(LumenTheme.Colors.surface)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar canal")
            .navigationTitle("Zapping rápido")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(LumenTheme.Colors.accent)
    }
}

// MARK: - Source / copy switcher

private struct PlayerSourcePickerSheet: View {
    let sources: [MediaSourceCopy]
    let selectedSourceID: String?
    let onSelect: (MediaSourceCopy) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(sources) { source in
                        Button {
                            onSelect(source)
                            dismiss()
                        } label: {
                            HStack(spacing: LumenTheme.Spacing.sm) {
                                Image(systemName: source.serverKind.symbolName)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(LumenTheme.Colors.accent)
                                    .frame(width: 40, height: 40)
                                    .background(
                                        LumenTheme.Colors.elevatedSurface,
                                        in: RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
                                    )

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(source.serverName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(LumenTheme.Colors.primaryText)
                                        .lineLimit(1)
                                    Text(details(for: source))
                                        .font(.caption)
                                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 0)

                                if source.id == selectedSourceID {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(LumenTheme.Colors.accent)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(LumenTheme.Colors.surface)
                    }
                } footer: {
                    Text("Cambiar de copia reinicia el reproductor manteniendo tu posición actual.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .navigationTitle("Versiones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .tint(LumenTheme.Colors.accent)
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
}

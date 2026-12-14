import LumenCore
import SwiftUI
import WebKit

/// Persistent in-app web player overlay mounted at the RootView ZStack.
/// Uses a single WKWebView instance that resizes between full-screen and 112x64
/// minimized mode without reloading the page or re-triggering pre-roll ads.
struct InAppWebPlayerOverlay: View {
    @Environment(TDTWebPlaybackCoordinator.self) private var coordinator
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var currentChannel: TDTChannel
    @State private var engine = WebPlayerEngine()
    @State private var showHUD = true

    init(channel: TDTChannel) {
        _currentChannel = State(initialValue: channel)
    }

    private var webChannels: [TDTChannel] {
        coordinator.webChannels
    }

    private var isMinimized: Bool {
        coordinator.isMinimized
    }

    var body: some View {
        let miniBottomPadding: CGFloat = horizontalSizeClass == .regular ? 18 : 64

        ZStack(alignment: isMinimized ? .bottomLeading : .center) {
            if !isMinimized {
                Color.black.ignoresSafeArea()
            }

            if isMinimized {
                minimizedBar
                    .padding(.horizontal, LumenTheme.Spacing.md)
                    .padding(.bottom, miniBottomPadding)
            }

            TDTWebViewContainer(engine: engine)
                .frame(
                    width: isMinimized ? 112 : nil,
                    height: isMinimized ? 64 : nil
                )
                .clipShape(RoundedRectangle(cornerRadius: isMinimized ? 12 : 0, style: .continuous))
                .padding(.leading, isMinimized ? LumenTheme.Spacing.md + 8 : 0)
                .padding(.bottom, isMinimized ? miniBottomPadding + 8 : 0)
                .allowsHitTesting(!isMinimized)
                .onTapGesture {
                    if isMinimized {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                            coordinator.expand()
                        }
                    } else {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showHUD.toggle()
                        }
                    }
                }

            if !isMinimized && engine.isLoading {
                ProgressView("Cargando \(currentChannel.name)…")
                    .tint(LumenTheme.Colors.accent)
                    .foregroundStyle(.white)
                    .padding()
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            }

            if !isMinimized && showHUD {
                VStack {
                    topBar
                    Spacer()
                    bottomControls
                }
                .padding()
                .transition(.opacity)
            }
        }
        .statusBarHidden(!isMinimized && !showHUD)
        .onAppear {
            engine.onDetectedChannelChange = { detectedURL, detectedTitle in
                if let matched = WebPlayerScripts.matchChannel(
                    urlString: detectedURL,
                    title: detectedTitle,
                    in: webChannels
                ) {
                    currentChannel = matched
                }
            }
            if let url = currentChannel.webURL {
                engine.load(url: url)
            }
        }
        .onChange(of: coordinator.activeChannel?.id) { _, newID in
            guard let newID,
                  let target = webChannels.first(where: { $0.id == newID }) ?? coordinator.activeChannel else {
                return
            }
            currentChannel = target
            if let url = target.webURL {
                engine.load(url: url)
            }
        }
        .onDisappear {
            engine.tearDown()
        }
    }

    // MARK: - Minimized Bar

    private var minimizedBar: some View {
        HStack(spacing: 12) {
            Color.clear
                .frame(width: 112, height: 64)

            VStack(alignment: .leading, spacing: 3) {
                Text(currentChannel.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Circle()
                        .fill(LumenTheme.Colors.live)
                        .frame(width: 6, height: 6)
                    Text("WEB · EN VIVO")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }

            Spacer()

            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                    coordinator.expand()
                }
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .accessibilityLabel("Expandir canal")

            Button {
                coordinator.close()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .accessibilityLabel("Cerrar canal")
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(.white.opacity(0.14), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                coordinator.expand()
            }
        }
    }

    // MARK: - Full-Screen HUD

    private var topBar: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                    coordinator.minimize()
                }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Minimizar reproductor")

            Button {
                coordinator.close()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Cerrar reproductor web")

            AsyncImage(url: currentChannel.logoURL) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFit()
                } else {
                    Image(systemName: "tv").foregroundStyle(.white)
                }
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(currentChannel.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Circle()
                        .fill(LumenTheme.Colors.live)
                        .frame(width: 7, height: 7)
                    Text("EN VIVO")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            Spacer()

            Button {
                engine.toggleCinemaMode()
            } label: {
                Label(
                    engine.isolateVideo ? "Ver web" : "Modo Cine",
                    systemImage: engine.isolateVideo ? "safari" : "rectangle.inset.filled"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(engine.isolateVideo ? .white : LumenTheme.Colors.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
            }
            .accessibilityLabel(engine.isolateVideo ? "Ver web completa" : "Activar modo cine")

            Button {
                engine.reload()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Recargar canal")
        }
    }

    private var bottomControls: some View {
        VStack(spacing: LumenTheme.Spacing.sm) {
            if webChannels.count > 1 {
                HStack(spacing: LumenTheme.Spacing.md) {
                    Button {
                        switchChannel(offset: -1)
                    } label: {
                        Label("Anterior", systemImage: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .accessibilityLabel("Canal anterior")

                    Spacer()

                    Button {
                        switchChannel(offset: 1)
                    } label: {
                        Label("Siguiente", systemImage: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .accessibilityLabel("Siguiente canal")
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: LumenTheme.Spacing.xs) {
                        ForEach(webChannels) { channel in
                            let isCurrent = channel.id == currentChannel.id
                            Button {
                                selectChannel(channel)
                            } label: {
                                Text(channel.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isCurrent ? LumenTheme.Colors.onAccent : .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        isCurrent ? LumenTheme.Colors.accent : Color.white.opacity(0.15),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private func switchChannel(offset: Int) {
        guard !webChannels.isEmpty else { return }
        let currentIndex = webChannels.firstIndex(where: { $0.id == currentChannel.id }) ?? 0
        let nextIndex = (currentIndex + offset + webChannels.count) % webChannels.count
        selectChannel(webChannels[nextIndex])
    }

    private func selectChannel(_ channel: TDTChannel) {
        currentChannel = channel
        if let url = channel.webURL {
            engine.load(url: url)
        }
    }
}

private struct TDTWebViewContainer: UIViewRepresentable {
    let engine: WebPlayerEngine

    func makeUIView(context: Context) -> WKWebView {
        engine.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

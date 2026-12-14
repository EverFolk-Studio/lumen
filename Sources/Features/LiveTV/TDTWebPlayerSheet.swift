import LumenCore
import SwiftUI
import WebKit

/// Full-screen web player for web-only TDT channels (e.g. Mediaset / Mitele).
struct TDTWebPlayerSheet: View {
    let initialChannel: TDTChannel
    let webChannels: [TDTChannel]
    @Environment(\.dismiss) private var dismiss

    @State private var currentChannel: TDTChannel
    @State private var engine = WebPlayerEngine()
    @State private var showHUD = true

    init(channel: TDTChannel, webChannels: [TDTChannel]) {
        self.initialChannel = channel
        self.webChannels = webChannels
        _currentChannel = State(initialValue: channel)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TDTWebViewContainer(engine: engine)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showHUD.toggle()
                    }
                }

            if engine.isLoading {
                ProgressView("Cargando \(currentChannel.name)…")
                    .tint(LumenTheme.Colors.accent)
                    .foregroundStyle(.white)
                    .padding()
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            }

            if showHUD {
                VStack {
                    topBar
                    Spacer()
                    if webChannels.count > 1 {
                        channelStrip
                    }
                }
                .padding()
                .transition(.opacity)
            }
        }
        .statusBarHidden(!showHUD)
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
        .onDisappear {
            engine.tearDown()
        }
    }

    private var topBar: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Cerrar reproductor web")

            VStack(alignment: .leading, spacing: 2) {
                Text(currentChannel.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Circle()
                        .fill(LumenTheme.Colors.live)
                        .frame(width: 7, height: 7)
                    Text("WEB · EN VIVO")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            Spacer()

            Button {
                engine.toggleCinemaMode()
            } label: {
                Image(systemName: engine.isolateVideo ? "rectangle.inset.filled" : "rectangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(engine.isolateVideo ? LumenTheme.Colors.accent : .white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel(engine.isolateVideo ? "Salir de modo cine" : "Activar modo cine")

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

    private var channelStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenTheme.Spacing.xs) {
                ForEach(webChannels) { channel in
                    let isCurrent = channel.id == currentChannel.id
                    Button {
                        currentChannel = channel
                        if let url = channel.webURL {
                            engine.load(url: url)
                        }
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

private struct TDTWebViewContainer: UIViewRepresentable {
    let engine: WebPlayerEngine

    func makeUIView(context: Context) -> WKWebView {
        engine.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

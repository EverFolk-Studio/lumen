import LumenCore
import SwiftUI

/// Live customization for text subtitles rendered by KSPlayer.
struct SubtitleAppearanceSheet: View {
    let controller: LumenPlayerController

    @Environment(\.dismiss) private var dismiss
    @State private var appearance: SubtitleAppearance

    init(controller: LumenPlayerController) {
        self.controller = controller
        _appearance = State(initialValue: controller.subtitleAppearance)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Vista previa") {
                    preview
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .listRowBackground(LumenTheme.Colors.background)
                }

                Section("Tamaño y estilo") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Tamaño")
                            Spacer()
                            Text("\(Int(appearance.fontSize)) pt")
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                        }
                        Slider(value: $appearance.fontSize, in: 12...40, step: 1)
                            .tint(LumenTheme.Colors.accent)
                    }

                    Toggle("Negrita", isOn: $appearance.isBold)
                        .tint(LumenTheme.Colors.accent)
                }

                Section("Color") {
                    Picker("Color del texto", selection: $appearance.textColor) {
                        ForEach(SubtitleTextColor.allCases) { color in
                            Text(color.displayName).tag(color)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Fondo y contorno") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Fondo")
                            Spacer()
                            Text("\(Int(appearance.backgroundOpacity * 100)) %")
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                        }
                        Slider(value: $appearance.backgroundOpacity, in: 0...1, step: 0.05)
                            .tint(LumenTheme.Colors.accent)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Contorno")
                            Spacer()
                            Text(String(format: "%.1f pt", appearance.outlineWidth))
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                        }
                        Slider(value: $appearance.outlineWidth, in: 0...4, step: 0.5)
                            .tint(LumenTheme.Colors.accent)
                    }
                }

                Section {
                    Button("Restablecer") {
                        appearance = .default
                    }
                } footer: {
                    Text("Los subtítulos ASS/PGS con estilos propios conservan el diseño del archivo original.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .navigationTitle("Subtítulos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onChange(of: appearance) { _, newValue in
            controller.applySubtitleAppearance(newValue)
        }
    }

    private var preview: some View {
        ZStack {
            LinearGradient(
                colors: [Color.black, LumenTheme.Colors.elevatedSurface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text("Así se verán tus subtítulos")
                .font(.system(
                    size: appearance.fontSize,
                    weight: appearance.isBold ? .bold : .regular,
                    design: .rounded
                ))
                .foregroundStyle(Color(uiColor: appearance.textColor.uiColor))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Color.black.opacity(appearance.backgroundOpacity),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.black.opacity(appearance.outlineWidth > 0 ? 0.8 : 0), lineWidth: appearance.outlineWidth)
                }
                .multilineTextAlignment(.center)
                .padding(16)
        }
        .frame(height: 130)
        .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                .stroke(LumenTheme.Colors.separator, lineWidth: 1)
        }
    }
}

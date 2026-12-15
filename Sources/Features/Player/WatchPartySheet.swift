import LumenCore
import SwiftUI

struct WatchPartySheet: View {
    let mediaTitle: String
    let mediaKey: String
    var onStartSyncedPlayback: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var session = WatchPartySession.shared
    @State private var joinCode = ""
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("URL del servidor (ej. wss://party.tudominio.com)", text: $session.serverURLString)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Tu nombre", text: $session.displayName)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                } header: {
                    Text("Servidor Watch Party")
                } footer: {
                    Text("Despliega el contenedor ligero watch-party-server en tu servidor y pon su dirección WebSocket (wss:// o ws://).")
                }

                if session.isConnected || session.isConnecting, let roomCode = session.roomCode {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Código de sala")
                                    .font(.caption)
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                                Text(roomCode)
                                    .font(.system(.title2, design: .monospaced, weight: .bold))
                                    .foregroundStyle(LumenTheme.Colors.accent)
                            }
                            Spacer()
                            Button {
                                UIPasteboard.general.string = roomCode
                                copied = true
                            } label: {
                                Label(copied ? "Copiado" : "Copiar", systemImage: copied ? "checkmark" : "doc.on.doc")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                        }

                        if !session.participants.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("En la sala (\(session.participants.count))")
                                    .font(.caption)
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                                Text(session.participants.joined(separator: " · "))
                                    .font(.subheadline)
                                    .foregroundStyle(LumenTheme.Colors.primaryText)
                            }
                        }

                        if let status = session.lastStatus {
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(LumenTheme.Colors.secondaryText)
                        }

                        if let onStartSyncedPlayback {
                            Button {
                                onStartSyncedPlayback()
                                dismiss()
                            } label: {
                                Label("Reproducir en grupo", systemImage: "play.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LumenTheme.Colors.accent)
                            .foregroundStyle(LumenTheme.Colors.onAccent)
                        }

                        Button("Salir de la sala", role: .destructive) {
                            session.leave()
                        }
                    } header: {
                        Text(session.isConnecting ? "Conectando…" : "Sala activa")
                    }
                } else {
                    Section {
                        Button {
                            let code = WatchPartySession.generateRoomCode()
                            session.join(code: code, mediaKey: mediaKey, title: mediaTitle)
                        } label: {
                            Label("Crear sala nueva", systemImage: "plus.circle.fill")
                                .font(.headline)
                        }
                        .disabled(session.serverURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        HStack {
                            TextField("Código (ej. LMN482)", text: $joinCode)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                            Button("Unirse") {
                                session.join(code: joinCode, mediaKey: mediaKey, title: mediaTitle)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LumenTheme.Colors.accent)
                            .foregroundStyle(LumenTheme.Colors.onAccent)
                            .disabled(
                                joinCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || session.serverURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            )
                        }
                    } header: {
                        Text(mediaTitle)
                    } footer: {
                        Text("Cada persona reproduce desde su servidor y la sala sincroniza Play, Pausa y saltos de tiempo.")
                    }
                }

                if let error = session.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(LumenTheme.Colors.danger)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .navigationTitle("Watch Party")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .tint(LumenTheme.Colors.accent)
    }
}

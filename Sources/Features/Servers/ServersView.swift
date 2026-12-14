import LumenCore
import SwiftData
import SwiftUI

struct ServersView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AudiobookPlayerManager.self) private var audiobookPlayer
    @State private var viewModel: ServersViewModel
    @State private var presentedLegalDocument: LegalDocumentKind?
    @State private var exportDocument: ComplianceExportDocument?
    @State private var isExportingData = false
    @State private var isConfirmingDeleteAll = false
    @State private var complianceNotice: String?
    @State private var serverToRename: ServerConnectionSnapshot?
    @State private var renameDraft = ""

    init(modelContext: ModelContext) {
        _viewModel = State(initialValue: ServersViewModel(modelContext: modelContext))
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            content
                .navigationTitle("Servidores")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            viewModel.isPresentingAddServer = true
                        } label: {
                            Label("Añadir servidor", systemImage: "plus")
                        }
                        .accessibilityLabel("Añadir servidor")
                    }
                }
                .sheet(isPresented: $viewModel.isPresentingAddServer) {
                    AddServerSheet(viewModel: viewModel)
                }
                .sheet(item: $presentedLegalDocument) { doc in
                    LegalDocumentView(kind: doc)
                }
                .fileExporter(
                    isPresented: $isExportingData,
                    document: exportDocument,
                    contentType: .json,
                    defaultFilename: "lumen-datos-locales"
                ) { result in
                    switch result {
                    case .success:
                        complianceNotice = "Datos exportados en formato JSON."
                    case .failure(let error):
                        viewModel.errorMessage = error.localizedDescription
                    }
                }
                .confirmationDialog(
                    "¿Eliminar todos tus datos locales?",
                    isPresented: $isConfirmingDeleteAll,
                    titleVisibility: .visible
                ) {
                    Button("Eliminar todos mis datos", role: .destructive) {
                        Task { await deleteAllData() }
                    }
                    Button("Cancelar", role: .cancel) {}
                } message: {
                    Text("Se desconectarán todos los servidores y se borrarán sus tokens del Keychain, caché EPG y preferencias locales.")
                }
                .alert("Aviso", isPresented: noticeAlertBinding) {
                    Button("Aceptar", role: .cancel) {
                        complianceNotice = nil
                    }
                } message: {
                    Text(complianceNotice ?? "")
                }
                .alert(
                    "Renombrar servidor",
                    isPresented: Binding(
                        get: { serverToRename != nil },
                        set: { if !$0 { serverToRename = nil } }
                    )
                ) {
                    TextField("Nombre", text: $renameDraft)
                    Button("Guardar") {
                        if let target = serverToRename {
                            viewModel.renameServer(target, to: renameDraft)
                        }
                        serverToRename = nil
                    }
                    Button("Cancelar", role: .cancel) {
                        serverToRename = nil
                    }
                } message: {
                    Text("Elige un nombre para identificar este servidor o lista.")
                }
                .alert("No se pudo completar", isPresented: errorAlertBinding) {
                    Button("Aceptar", role: .cancel) {
                        viewModel.errorMessage = nil
                    }
                } message: {
                    Text(viewModel.errorMessage ?? "")
                }
                .sensoryFeedback(.success, trigger: viewModel.successCount)
                .sensoryFeedback(.error, trigger: viewModel.errorCount)
                .task {
                    viewModel.loadServers()
                }
        }
        .tint(LumenTheme.Colors.accent)
    }

    @ViewBuilder
    private var content: some View {
        List {
            if viewModel.servers.isEmpty {
                Section {
                    emptyStateCard
                }
            } else {
                Section {
                    ForEach(viewModel.servers) { server in
                        ServerRow(server: server) {
                            viewModel.setActive(server)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                viewModel.deleteServer(server)
                            } label: {
                                Label("Eliminar", systemImage: "trash")
                            }
                            Button {
                                renameDraft = server.name
                                serverToRename = server
                            } label: {
                                Label("Renombrar", systemImage: "pencil")
                            }
                            .tint(LumenTheme.Colors.accent)
                        }
                    }
                } header: {
                    Text("Conectados")
                } footer: {
                    Text("El servidor activo se usa por defecto en Inicio y Biblioteca. Los tokens se guardan solo en el Keychain de este dispositivo.")
                }
            }

            dataRightsSection
            legalSection
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(LumenTheme.Colors.background)
    }

    private var emptyStateCard: some View {
        VStack(spacing: LumenTheme.Spacing.md) {
            Image(systemName: "server.rack")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(LumenTheme.Colors.accent)
                .accessibilityHidden(true)

            Text("Aún no hay servidores")
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)

            Text("Conecta Plex, Jellyfin, Audiobookshelf o Xtream Codes para empezar a explorar tu colección.")
                .font(.subheadline)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
                .multilineTextAlignment(.center)

            Button {
                viewModel.isPresentingAddServer = true
            } label: {
                Label("Añadir servidor", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .tint(LumenTheme.Colors.accent)
            .foregroundStyle(LumenTheme.Colors.onAccent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, LumenTheme.Spacing.md)
    }

    private var dataRightsSection: some View {
        Section {
            Button {
                exportLocalData()
            } label: {
                Label("Exportar mis datos (JSON)", systemImage: "square.and.arrow.up")
            }

            Button(role: .destructive) {
                isConfirmingDeleteAll = true
            } label: {
                Label("Eliminar todos mis datos", systemImage: "trash.slash")
            }
        } header: {
            Text("Tus datos y derechos")
        } footer: {
            Text("Lumen no usa analíticas ni cookies. Tus datos se conservan solo en este dispositivo hasta que los elimines.")
        }
    }

    private var legalSection: some View {
        Section {
            ForEach(LegalDocumentKind.allCases) { doc in
                Button {
                    presentedLegalDocument = doc
                } label: {
                    HStack {
                        Label(doc.title, systemImage: doc.symbolName)
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                            .accessibilityHidden(true)
                    }
                }
            }
        } header: {
            Text("Legal, contacto y licencias")
        } footer: {
            Text("EverFolk Studio · Contacto: contact@everfolkstudio.es · DMCA: copyright@everfolkstudio.es")
        }
    }

    private func exportLocalData() {
        do {
            let data = try UserDataComplianceService.exportLocalDataJSON(servers: viewModel.servers)
            exportDocument = ComplianceExportDocument(data: data)
            isExportingData = true
        } catch {
            viewModel.errorMessage = error.localizedDescription
        }
    }

    private func deleteAllData() async {
        audiobookPlayer.stop()
        await UserDataComplianceService.deleteAllLocalData(modelContext: modelContext)
        viewModel.loadServers()
        complianceNotice = "Se han eliminado todos los datos locales y credenciales del dispositivo."
    }

    private var noticeAlertBinding: Binding<Bool> {
        Binding(
            get: { complianceNotice != nil },
            set: { isPresented in
                if !isPresented {
                    complianceNotice = nil
                }
            }
        )
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.errorMessage = nil
                }
            }
        )
    }
}

private struct ServerRow: View {
    let server: ServerConnectionSnapshot
    let onActivate: () -> Void

    var body: some View {
        Button(action: onActivate) {
            HStack(spacing: LumenTheme.Spacing.sm) {
                Image(systemName: server.kind.symbolName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(server.isActive ? LumenTheme.Colors.onAccent : LumenTheme.Colors.accent)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                            .fill(server.isActive ? LumenTheme.Colors.accent : LumenTheme.Colors.elevatedSurface)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(server.name)
                        .font(LumenTheme.Typography.sectionTitle)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: LumenTheme.Spacing.xs)

                if server.isActive {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(LumenTheme.Colors.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, LumenTheme.Spacing.xxs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(server.isActive ? "Servidor activo" : "Toca para usar este servidor por defecto")
        .accessibilityAddTraits(server.isActive ? [.isSelected] : [])
    }

    private var subtitle: String {
        var parts = [server.kind.displayName, server.hostDisplayName]
        if let username = server.username, !username.isEmpty {
            parts.append(username)
        }
        return parts.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let state = server.isActive ? ", activo" : ""
        return "\(server.kind.displayName), \(server.name), \(server.hostDisplayName)\(state)"
    }
}

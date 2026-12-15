import LumenCore
import SwiftUI

private enum JellyfinSignInMode: String, CaseIterable, Identifiable {
    case credentials
    case quickConnect

    var id: String { rawValue }

    var title: String {
        switch self {
        case .credentials:
            return "Usuario y contraseña"
        case .quickConnect:
            return "Quick Connect"
        }
    }
}

private enum SeerrSignInMode: String, CaseIterable, Identifiable {
    case local
    case plex
    case apiKey

    var id: String { rawValue }
    var title: String {
        switch self {
        case .local: return "Cuenta"
        case .plex: return "Plex"
        case .apiKey: return "API Key"
        }
    }
}

struct AddServerSheet: View {
    @Bindable var viewModel: ServersViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var kind: ServerKind = .plex
    @State private var customName = ""
    @State private var baseURL = ""
    @State private var username = ""
    @State private var password = ""
    @State private var jellyfinMode: JellyfinSignInMode = .credentials
    @State private var seerrMode: SeerrSignInMode = .local
    @State private var acceptedTerms = UserDataComplianceService.acceptedTermsTimestamp() != nil
    @State private var presentedLegal: LegalDocumentKind?

    private var trimmedBaseURL: String {
        baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tipo de servidor", selection: $kind) {
                        ForEach(ServerKind.allCases) { serverKind in
                            Text(serverKind.displayName).tag(serverKind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Tipo de servidor")
                } footer: {
                    Text(kind.summary)
                }

                consentSection

                Group {
                    switch kind {
                    case .plex:
                        plexSections
                    case .jellyfin:
                        jellyfinSections
                    case .audiobookshelf:
                        audiobookshelfSections
                    case .xtream:
                        xtreamSections
                    case .seerr:
                        seerrSections
                    }
                }
                .disabled(!acceptedTerms)

                if let errorMessage = viewModel.errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(LumenTheme.Colors.danger)
                            .accessibilityLabel("Error: \(errorMessage)")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .navigationTitle("Añadir servidor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") {
                        dismiss()
                    }
                }
                if kind != .plex {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            submitCurrentServer()
                        } label: {
                            if viewModel.isWorking {
                                ProgressView()
                            } else {
                                Text("Añadir")
                                    .fontWeight(.semibold)
                            }
                        }
                        .disabled(!canSubmitCurrentServer)
                        .accessibilityLabel("Añadir servidor")
                    }
                }
            }
            .onChange(of: viewModel.successCount) { _, _ in
                if acceptedTerms && UserDataComplianceService.acceptedTermsTimestamp() == nil {
                    UserDataComplianceService.recordTermsAcceptance()
                }
                dismiss()
            }
            .sheet(item: $presentedLegal) { doc in
                LegalDocumentView(kind: doc)
            }
            .onChange(of: kind) { _, _ in
                viewModel.cancelPendingSignIns()
                viewModel.errorMessage = nil
            }
            .onDisappear {
                viewModel.cancelPendingSignIns()
            }
            .sensoryFeedback(.success, trigger: viewModel.successCount)
            .sensoryFeedback(.success, trigger: viewModel.xtreamTestCount)
            .sensoryFeedback(.error, trigger: viewModel.errorCount)
            .interactiveDismissDisabled(viewModel.isWorking)
        }
        .tint(LumenTheme.Colors.accent)
    }

    // MARK: - Plex

    @ViewBuilder
    private var plexSections: some View {
        if let pin = viewModel.plexPin {
            Section {
                HStack(alignment: .center) {
                    Text(pin.code)
                        .font(LumenTheme.Typography.code)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                        .textSelection(.enabled)
                    Spacer()
                    ProgressView()
                        .accessibilityLabel("Esperando autorización de Plex")
                }
                .padding(.vertical, LumenTheme.Spacing.xs)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Código de vinculación de Plex: \(pin.code). Esperando autorización.")

                if let authURL = viewModel.plexAuthURL {
                    Link(destination: authURL) {
                        Label("Autorizar en Plex", systemImage: "safari")
                    }
                    .accessibilityHint("Abre Safari e inicia sesión en tu cuenta de Plex para autorizar Lumen. La vinculación es automática.")
                }

                Button("Cancelar vinculación", role: .cancel) {
                    viewModel.cancelPlexSignIn()
                }
            } header: {
                Text("Vinculación con Plex")
            } footer: {
                Text("Pulsa 'Autorizar en Plex', inicia sesión en tu cuenta y vuelve a Lumen. La vinculación es automática.")
            }
        } else {
            Section {
                if viewModel.isWorking {
                    HStack(spacing: LumenTheme.Spacing.sm) {
                        ProgressView()
                        Text("Solicitando código a Plex…")
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                    }
                } else {
                    Button {
                        viewModel.beginPlexSignIn()
                    } label: {
                        Label("Vincular con Plex", systemImage: "link")
                    }
                    .disabled(viewModel.isWorking)
                }
            } header: {
                Text("Cuenta de Plex")
            } footer: {
                Text("Pulsa 'Autorizar en Plex', inicia sesión en tu cuenta y vuelve a Lumen. La vinculación es automática.")
            }
        }
    }

    // MARK: - Jellyfin

    @ViewBuilder
    private var jellyfinSections: some View {
        Section {
            TextField("http://mi-servidor:8096", text: $baseURL)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("URL de Jellyfin")
        } header: {
            Text("Servidor")
        } footer: {
            Text("Incluye el puerto, por ejemplo http://mi-servidor:8096.")
        }

        Section {
            Picker("Método de acceso", selection: $jellyfinMode) {
                ForEach(JellyfinSignInMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Método de acceso a Jellyfin")
        }

        if jellyfinMode == .credentials {
            Section {
                TextField("Usuario", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Usuario de Jellyfin")
                SecureField("Contraseña", text: $password)
                    .textContentType(.password)
                    .accessibilityLabel("Contraseña de Jellyfin")
                Button {
                    Task {
                        await viewModel.signInJellyfin(
                            baseURL: baseURL,
                            username: username,
                            password: password
                        )
                    }
                } label: {
                    workingLabel(title: "Iniciar sesión", systemImage: "person.crop.circle.badge.checkmark")
                }
                .disabled(viewModel.isWorking || trimmedBaseURL.isEmpty)
            } header: {
                Text("Credenciales")
            }
        } else {
            jellyfinQuickConnectSection
        }
    }

    @ViewBuilder
    private var jellyfinQuickConnectSection: some View {
        if let state = viewModel.jellyfinQuickConnect {
            Section {
                HStack {
                    Text(state.code ?? "------")
                        .font(LumenTheme.Typography.code)
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                        .textSelection(.enabled)
                    Spacer()
                    ProgressView()
                        .accessibilityLabel("Esperando aprobación de Quick Connect")
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Código de Quick Connect: \(state.code ?? "no disponible"). Esperando aprobación.")

                Text("Abre Jellyfin, entra en Ajustes › Quick Connect e introduce este código.")
                    .font(.footnote)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)

                Button("Cancelar Quick Connect", role: .cancel) {
                    viewModel.cancelJellyfinQuickConnect()
                }
            } header: {
                Text("Quick Connect")
            }
        } else {
            Section {
                if viewModel.isWorking {
                    HStack(spacing: LumenTheme.Spacing.sm) {
                        ProgressView()
                        Text("Iniciando Quick Connect…")
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                    }
                } else {
                    Button {
                        Task {
                            await viewModel.beginJellyfinQuickConnect(baseURL: baseURL)
                        }
                    } label: {
                        Label("Iniciar Quick Connect", systemImage: "bolt.fill")
                    }
                    .disabled(viewModel.isWorking || trimmedBaseURL.isEmpty)
                }
            } header: {
                Text("Quick Connect")
            } footer: {
                Text("Genera un código temporal y apruébalo desde tu servidor Jellyfin sin escribir tu contraseña en Lumen.")
            }
        }
    }

    // MARK: - Audiobookshelf

    @ViewBuilder
    private var audiobookshelfSections: some View {
        Section {
            TextField("http://mi-servidor:13378", text: $baseURL)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("URL de Audiobookshelf")
        } header: {
            Text("Servidor")
        } footer: {
            Text("Incluye el puerto, por ejemplo http://mi-servidor:13378.")
        }

        Section {
            TextField("Usuario", text: $username)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("Usuario de Audiobookshelf")
            SecureField("Contraseña", text: $password)
                .textContentType(.password)
                .accessibilityLabel("Contraseña de Audiobookshelf")
            Button {
                Task {
                    await viewModel.signInAudiobookshelf(
                        baseURL: baseURL,
                        username: username,
                        password: password
                    )
                }
            } label: {
                workingLabel(title: "Iniciar sesión", systemImage: "person.crop.circle.badge.checkmark")
            }
            .disabled(viewModel.isWorking || trimmedBaseURL.isEmpty)
        } header: {
            Text("Credenciales")
        }
    }

    // MARK: - Xtream Codes

    @ViewBuilder
    private var seerrSections: some View {
        Section {
            Picker("Acceso", selection: $seerrMode) {
                ForEach(SeerrSignInMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            TextField("Nombre (opcional, ej. Peticiones)", text: $customName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()

            TextField("URL (ej. https://peticiones.ejemplo.com)", text: $baseURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            switch seerrMode {
            case .local:
                TextField("Email o usuario de Seerr", text: $username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Contraseña", text: $password)
            case .plex:
                if viewModel.hasConnectedPlexAccount {
                    Label("Usará tu sesión de Plex ya conectada en Lumen", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.accent)
                } else {
                    Label("Conecta primero Plex en Servidores para usar este acceso", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }
            case .apiKey:
                SecureField("API Key de Seerr (Admin)", text: $password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        } header: {
            Text("Seerr / Jellyseerr")
        } footer: {
            Text("Tus amigos pueden entrar con su cuenta local de Seerr o con su Plex para que las peticiones salgan a su nombre. La sesión se guarda solo en el Keychain.")
        }
    }

    @ViewBuilder
    private var xtreamSections: some View {
        Section {
            TextField("Nombre de la lista (opcional, ej. Deportes)", text: $customName)
                .textInputAutocapitalization(.words)
                .accessibilityLabel("Nombre de la lista Xtream")

            TextField("http://mi-proveedor.tv:8080", text: $baseURL)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("URL de Xtream Codes")
        } header: {
            Text("Lista y servidor")
        } footer: {
            Text("Pon un nombre para distinguir tus listas. Si lo dejas vacío, se usará el dominio del servidor.")
        }

        Section {
            TextField("Usuario", text: $username)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("Usuario de Xtream Codes")
            SecureField("Contraseña", text: $password)
                .textContentType(.password)
                .accessibilityLabel("Contraseña de Xtream Codes")

            Button {
                Task {
                    await viewModel.testXtream(
                        baseURL: baseURL,
                        username: username,
                        password: password
                    )
                }
            } label: {
                if viewModel.isTestingXtream {
                    HStack(spacing: LumenTheme.Spacing.xs) {
                        ProgressView()
                        Text("Comprobando…")
                    }
                } else {
                    Label("Probar conexión", systemImage: "checkmark.shield")
                }
            }
            .disabled(viewModel.isTestingXtream || viewModel.isWorking || trimmedBaseURL.isEmpty)
        } header: {
            Text("Credenciales")
        }

        if let account = viewModel.xtreamTestAccount {
            Section {
                LabeledContent("Estado", value: account.status)
                LabeledContent("Conexiones", value: account.connectionsLabel)
                if let expiration = account.expirationLabel {
                    LabeledContent("Caducidad", value: expiration)
                }
                if let serverURL = account.serverInfo?.url {
                    LabeledContent("Servidor", value: serverURL)
                }
            } header: {
                Text("Cuenta")
            } footer: {
                Text("La contraseña se guarda solo en el Keychain de este dispositivo. Pulsa Añadir arriba a la derecha para guardarla.")
            }
        }
    }

    private var canSubmitCurrentServer: Bool {
        guard acceptedTerms, !viewModel.isWorking, !trimmedBaseURL.isEmpty else { return false }
        switch kind {
        case .plex:
            return false
        case .jellyfin:
            return jellyfinMode == .credentials
                ? !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                : true
        case .audiobookshelf, .xtream:
            return !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
        case .seerr:
            switch seerrMode {
            case .local:
                return !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
            case .plex:
                return viewModel.hasConnectedPlexAccount
            case .apiKey:
                return !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }
    }

    private func submitCurrentServer() {
        Task {
            switch kind {
            case .plex:
                break
            case .jellyfin:
                if jellyfinMode == .credentials {
                    await viewModel.signInJellyfin(baseURL: baseURL, username: username, password: password)
                } else {
                    await viewModel.beginJellyfinQuickConnect(baseURL: baseURL)
                }
            case .audiobookshelf:
                await viewModel.signInAudiobookshelf(baseURL: baseURL, username: username, password: password)
            case .xtream:
                await viewModel.signInXtream(
                    baseURL: baseURL,
                    username: username,
                    password: password,
                    customName: customName
                )
            case .seerr:
                switch seerrMode {
                case .local:
                    await viewModel.signInSeerrLocal(
                        baseURL: baseURL,
                        email: username,
                        password: password,
                        customName: customName
                    )
                case .plex:
                    await viewModel.signInSeerrWithPlex(
                        baseURL: baseURL,
                        customName: customName
                    )
                case .apiKey:
                    await viewModel.signInSeerr(
                        baseURL: baseURL,
                        apiKey: password,
                        customName: customName
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var consentSection: some View {
        Section {
            Toggle(isOn: $acceptedTerms) {
                Text("Acepto los Términos de Uso y la Política de Privacidad")
                    .font(.subheadline)
            }
            .tint(LumenTheme.Colors.accent)
            .onChange(of: acceptedTerms) { _, newValue in
                if newValue {
                    UserDataComplianceService.recordTermsAcceptance()
                }
            }

            HStack(spacing: LumenTheme.Spacing.md) {
                Button("Política de Privacidad") {
                    presentedLegal = .privacy
                }
                .font(.caption.weight(.medium))

                Button("Términos y DMCA") {
                    presentedLegal = .termsAndDMCA
                }
                .font(.caption.weight(.medium))
            }
            .buttonStyle(.borderless)
        } header: {
            Text("Privacidad y consentimiento")
        } footer: {
            Text("Sin cuentas propias, sin cookies ni rastreo. Se registra la fecha de aceptación localmente.")
        }
    }

    @ViewBuilder
    private func workingLabel(title: String, systemImage: String) -> some View {
        if viewModel.isWorking {
            HStack(spacing: LumenTheme.Spacing.xs) {
                ProgressView()
                Text("Conectando…")
            }
        } else {
            Label(title, systemImage: systemImage)
        }
    }
}

import LumenCore
import SwiftUI
import UniformTypeIdentifiers

enum LegalDocumentKind: String, Identifiable, CaseIterable {
    case privacy
    case termsAndDMCA
    case openSource

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privacy:
            return "Política de Privacidad"
        case .termsAndDMCA:
            return "Términos de Uso y DMCA"
        case .openSource:
            return "Licencias Open Source"
        }
    }

    var symbolName: String {
        switch self {
        case .privacy:
            return "hand.raised.fill"
        case .termsAndDMCA:
            return "doc.text.fill"
        case .openSource:
            return "curlybraces"
        }
    }
}

struct LegalDocumentView: View {
    let kind: LegalDocumentKind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenTheme.Spacing.lg) {
                    switch kind {
                    case .privacy:
                        privacyContent
                    case .termsAndDMCA:
                        termsAndDMCAContent
                    case .openSource:
                        openSourceContent
                    }
                }
                .padding(LumenTheme.Spacing.lg)
            }
            .background(LumenTheme.Colors.background)
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") {
                        dismiss()
                    }
                    .foregroundStyle(LumenTheme.Colors.accent)
                }
            }
        }
        .tint(LumenTheme.Colors.accent)
    }

    private var privacyContent: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.md) {
            LegalSection(
                title: "1. Datos que recopilamos (Minimización)",
                contentText: "Lumen no crea cuentas propias, no utiliza cookies ni SDKs de analítica o publicidad (NSPrivacyTracking = false). Únicamente guarda en tu dispositivo las URLs de tus servidores, nombres de usuario y tokens de sesión en el Keychain de Apple."
            )
            LegalSection(
                title: "2. Retención de datos",
                contentText: "Los datos permanecen almacenados localmente en tu dispositivo (SwiftData, Keychain y caché EPG temporal de 25 minutos) únicamente hasta que desconectes un servidor o pulses \"Eliminar todos mis datos\"."
            )
            LegalSection(
                title: "3. Servicios externos y subprocesadores",
                contentText: "Lumen se conecta únicamente a las direcciones de servidor que tú configures explícitamente (Plex, Jellyfin, Audiobookshelf o Xtream Codes) y, si inicias sesión con Plex, a plex.tv para el flujo PIN oficial. No se envían datos a servidores de EverFolk Studio."
            )
            LegalSection(
                title: "4. Tus derechos (Exportación y Borrado)",
                contentText: "Puedes exportar tus metadatos locales en formato JSON (sin exponer contraseñas ni tokens) o eliminar todos tus datos locales de forma inmediata desde Servidores > Tus datos y derechos."
            )
            LegalSection(
                title: "5. Contacto de Privacidad",
                contentText: "Responsable: EverFolk Studio\nEmail de contacto y privacidad: contact@everfolkstudio.es"
            )
        }
    }

    private var termsAndDMCAContent: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.md) {
            LegalSection(
                title: "1. Uso autorizado",
                contentText: "Lumen es un reproductor y cliente multimedia para tus propios servidores y bibliotecas. No aloja, distribuye ni proporciona contenido audiovisual, listas IPTV ni audiolibros. Eres responsable de contar con los derechos o licencias del contenido que reproduzcas."
            )
            LegalSection(
                title: "2. Canal DMCA y Derechos de Autor",
                contentText: "EverFolk Studio respeta los derechos de propiedad intelectual de terceros. Lumen no aloja ni transmite contenido protegido. Para consultas legales o notificaciones DMCA:\nEmail DMCA: copyright@everfolkstudio.es\nTitular: EverFolk Studio"
            )
            LegalSection(
                title: "3. Disponibilidad y soporte",
                contentText: "La reproducción depende de la disponibilidad de tu red local y de tus servidores externos. Para soporte técnico: contact@everfolkstudio.es."
            )
        }
    }

    private var openSourceContent: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.md) {
            LegalSection(
                title: "KSPlayer",
                contentText: "Motor de reproducción de vídeo utilizado mediante Swift Package Manager para reproducción directa de formatos MKV, HDR, audio multicanal y subtítulos ASS/PGS. Sujeto a su licencia Open Source correspondiente (LGPL/BSD)."
            )
            LegalSection(
                title: "FFmpeg / FFmpegKit",
                contentText: "Bibliotecas de decodificación multimedia incluidas como dependencia de KSPlayer. Consulta los términos de licencia LGPL/GPL aplicables antes de cualquier distribución pública en App Store."
            )
            LegalSection(
                title: "Frameworks del sistema Apple",
                contentText: "SwiftUI, SwiftData, AVFoundation, MediaPlayer y Security (Keychain) utilizados bajo las licencias estándar del SDK de Apple."
            )
        }
    }
}

private struct LegalSection: View {
    let title: String
    let contentText: String

    var body: some View {
        VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
            Text(title)
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)
            Text(contentText)
                .font(.subheadline)
                .foregroundStyle(LumenTheme.Colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(LumenTheme.Spacing.md)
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

struct ComplianceExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

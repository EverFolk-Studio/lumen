import LumenCore
import SwiftData
import SwiftUI

@main
struct LumenApp: App {
    private let modelContainer: ModelContainer
    @State private var audiobookPlayer = AudiobookPlayerManager()

    init() {
        do {
            let schema = Schema([ServerConnection.self])
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            modelContainer = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("No se pudo crear el contenedor de SwiftData: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(audiobookPlayer)
        }
        .modelContainer(modelContainer)
    }
}

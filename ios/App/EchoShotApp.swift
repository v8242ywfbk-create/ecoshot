import SwiftUI

@main
struct EchoShotApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(model: .shared)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    // iOS erlaubt im Hintergrund keine Kamera: alles sauber anhalten statt weiterzuhören.
                    switch phase {
                    case .active: AppModel.shared.activate()
                    case .background: AppModel.shared.deactivate()
                    default: break
                    }
                }
        }
    }
}

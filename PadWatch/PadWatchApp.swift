import SwiftUI

@main
struct PadWatchApp: App {
    @StateObject private var model = AppModel.make()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        model.handleBecameActive()
                    case .inactive, .background:
                        model.handleBecameInactive()
                    @unknown default:
                        break
                    }
                }
        }
    }
}

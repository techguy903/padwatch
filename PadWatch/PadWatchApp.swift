import SwiftUI

@main
struct PadWatchApp: App {
    @StateObject private var model = AppModel.make()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }
    }
}

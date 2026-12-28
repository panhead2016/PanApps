import SwiftUI

@main
struct PinballTycoonApp: App {
    @StateObject private var game = GameState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(game)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                game.save()
            case .active:
                game.handleForeground()
            default:
                break
            }
        }
    }
}

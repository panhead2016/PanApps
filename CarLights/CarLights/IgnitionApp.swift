import SwiftUI

@main
struct IgnitionApp: App {
    @StateObject private var settings = LightSettings()
    @StateObject private var controller = GoveeController()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(controller)
                .preferredColorScheme(.dark)
        }
    }
}

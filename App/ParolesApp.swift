import SwiftUI

@main
struct ParolesApp: App {
    @StateObject private var engine = LyricsEngine()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(engine)
        }
    }
}

import SwiftUI

@main
struct ParolesApp: App {
    @StateObject private var engine = LyricsEngine()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(engine)
                .task {
                    if ProcessInfo.processInfo.arguments.contains("-demo") {
                        await engine.startDemo()
                    }
                }
        }
    }
}

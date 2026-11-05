import SwiftUI

@main
struct ChessOpeningsApp: App {
    @State private var progress = ProgressStore()

    var body: some Scene {
        WindowGroup {
            PathView()
                .environment(progress)
                .preferredColorScheme(.light)
                .tint(Theme.blue)
        }
    }
}

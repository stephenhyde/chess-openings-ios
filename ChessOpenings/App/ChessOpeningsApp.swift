import GoogleSignIn
import SwiftUI

@main
struct ChessOpeningsApp: App {
    @State private var progress: ProgressStore
    @State private var account: AccountStore
    @State private var ads: AdsManager
    @Environment(\.scenePhase) private var scenePhase

    init() {
        FirebaseSetup.configure()
        let progress = ProgressStore()
        _progress = State(initialValue: progress)
        _account = State(initialValue: AccountStore(progress: progress))
        _ads = State(initialValue: AdsManager())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(progress)
                .environment(account)
                .environment(ads)
                .preferredColorScheme(.light)
                .tint(Theme.blue)
                .task {
                    await CurriculumSync.refresh()
                    await RemoteSettings.refresh()
                }
                // Consent form (where required), then the tracking prompt, then ads.
                .task { await ads.start() }
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { Task { await account.sync() } }
                }
        }
    }
}

struct RootView: View {
    @Environment(AccountStore.self) private var account

    var body: some View {
        TabView {
            PathView()
                .tabItem { Label("Learn", systemImage: "map") }
            ReviewView()
                .tabItem { Label("Review", systemImage: "arrow.triangle.2.circlepath") }
                .badge(account.dueOpeningIDs().count)
        }
    }
}

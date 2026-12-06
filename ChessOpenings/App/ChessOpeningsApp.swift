import GoogleSignIn
import StoreKit
import SwiftUI

@main
struct ChessOpeningsApp: App {
    @State private var progress: ProgressStore
    @State private var account: AccountStore
    @State private var ads: AdsManager
    @State private var reviewPrompter = ReviewPrompter()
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
                .environment(reviewPrompter)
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
                    guard phase == .active else { return }
                    ReviewTracker.standard.recordSession()
                    Task { await account.sync() }
                }
        }
    }
}

struct RootView: View {
    @Environment(AccountStore.self) private var account
    @Environment(AdsManager.self) private var ads
    @Environment(ReviewPrompter.self) private var reviewPrompter
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        TabView {
            PathView()
                .tabItem { Label("Learn", systemImage: "map") }
            ReviewView()
                .tabItem { Label("Review", systemImage: "arrow.triangle.2.circlepath") }
                .badge(account.dueOpeningIDs().count)
        }
        .onChange(of: reviewPrompter.checkRequests) {
            // A beat after the lesson screen closes, so an interstitial it triggered is already up.
            askForReviewIfDue(.lessonFinished, after: .seconds(1))
        }
        .onChange(of: ads.isPresentingAd) { _, presenting in
            // A check an ad got in the way of: try once more, once the quiet time after it has passed.
            if !presenting, reviewPrompter.flow.adDidDismiss() {
                askForReviewIfDue(.afterAd, after: .seconds(ReviewEligibility.quietAfterAd + 0.5))
            }
        }
    }

    /// Apple's rating prompt after a good lesson, back on the path, if due. See ReviewEligibility.
    private func askForReviewIfDue(_ trigger: ReviewTrigger, after delay: Duration) {
        Task {
            try? await Task.sleep(for: delay)
            let tracker = ReviewTracker.standard
            let decision = RemoteSettings.reviewRules.decide(
                stats: tracker.stats,
                currentVersion: ReviewTracker.currentVersion,
                inLesson: reviewPrompter.lessonsOnScreen > 0,
                adShowing: ads.isPresentingAd,
                lastAdEndedAt: ads.lastAdEndedAt,
                now: .now
            )
            guard reviewPrompter.flow.handle(decision, trigger: trigger) else { return }
            tracker.didPrompt()
            requestReview()
        }
    }
}

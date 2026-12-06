import FirebaseCore
import FirebaseRemoteConfig
import Foundation

enum FirebaseSetup {
    /// GoogleService-Info.plist is kept out of git, so a fresh clone runs without Firebase instead of crashing.
    static func configure() {
        guard FirebaseApp.app() == nil,
              Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        FirebaseApp.configure()
    }

    static var isConfigured: Bool { FirebaseApp.app() != nil }

    /// Google sign-in needs the iOS OAuth client ID that Firebase adds to the plist once Google is enabled.
    static var googleClientID: String? { FirebaseApp.app()?.options.clientID }
}

/// Settings we can change without an app update.
enum RemoteSettings {
    private enum Key {
        static let interstitialEveryLessons = "interstitial_every_lessons"
        static let reviewPromptEnabled = "review_prompt_enabled"
        static let reviewMinSessionDays = "review_min_session_days"
        static let reviewMinLessons = "review_min_lessons"
        static let reviewMinDaysBetween = "review_min_days_between"
    }

    static let defaults: [String: NSObject] = [
        Key.interstitialEveryLessons: 2 as NSNumber,
        Key.reviewPromptEnabled: true as NSNumber,
        Key.reviewMinSessionDays: 2 as NSNumber,
        Key.reviewMinLessons: 3 as NSNumber,
        Key.reviewMinDaysBetween: 30 as NSNumber
    ]

    static func refresh() async {
        guard FirebaseSetup.isConfigured else { return }
        let config = RemoteConfig.remoteConfig()
        config.setDefaults(defaults)
        _ = try? await config.fetchAndActivate()
    }

    static var interstitialEveryLessons: Int {
        guard FirebaseSetup.isConfigured else { return 2 }
        return max(1, RemoteConfig.remoteConfig()[Key.interstitialEveryLessons].numberValue.intValue)
    }

    /// When to ask for an App Store rating (see ReviewEligibility); the in-app defaults without Firebase.
    static var reviewRules: ReviewEligibility {
        guard FirebaseSetup.isConfigured else { return ReviewEligibility() }
        let config = RemoteConfig.remoteConfig()
        return ReviewEligibility(
            enabled: config[Key.reviewPromptEnabled].boolValue,
            minSessionDays: config[Key.reviewMinSessionDays].numberValue.intValue,
            minLessons: config[Key.reviewMinLessons].numberValue.intValue,
            minDaysBetween: config[Key.reviewMinDaysBetween].numberValue.intValue
        )
    }
}

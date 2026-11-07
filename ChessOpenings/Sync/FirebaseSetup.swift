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
    static let defaults: [String: NSObject] = [
        "interstitial_every_lessons": 2 as NSNumber
    ]

    static func refresh() async {
        guard FirebaseSetup.isConfigured else { return }
        let config = RemoteConfig.remoteConfig()
        config.setDefaults(defaults)
        _ = try? await config.fetchAndActivate()
    }

    static var interstitialEveryLessons: Int {
        guard FirebaseSetup.isConfigured else { return 2 }
        return max(1, RemoteConfig.remoteConfig()["interstitial_every_lessons"].numberValue.intValue)
    }
}

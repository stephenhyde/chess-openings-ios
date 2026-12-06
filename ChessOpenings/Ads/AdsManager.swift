import AppTrackingTransparency
import GoogleMobileAds
import Observation
import UIKit
import UserMessagingPlatform

/// Consent, tracking permission, and the app's three ad kinds: the bottom banner on the Learn
/// and Review tabs, an interstitial between lessons, and rewarded ads (double XP, streak restore).
/// Works without the backend; only needs Google Mobile Ads.
@MainActor
@Observable
final class AdsManager: NSObject {
    /// Consent gathered and the SDK started, so ads may be requested.
    private(set) var canRequestAds = false
    /// A rewarded ad is loaded and can be offered right now.
    private(set) var isRewardedReady = false
    private(set) var isPresentingAd = false
    /// When the last full-screen ad closed (the rating prompt keeps its distance).
    private(set) var lastAdEndedAt: Date?

    let bannerAdUnitID = AdsManager.infoString("AdMobBannerID")
    private let interstitialAdUnitID = AdsManager.infoString("AdMobInterstitialID")
    private let rewardedAdUnitID = AdsManager.infoString("AdMobRewardedID")

    let pacing: AdPacing
    private var interstitial: InterstitialAd?
    private var rewarded: RewardedAd?
    private var loadingInterstitial = false
    private var loadingRewarded = false
    private var hasStarted = false
    /// A lesson or review finished; the interstitial check runs once the player is back on the path.
    private var interstitialPending = false
    /// The rewarded ad on screen earned its reward.
    private var rewardEarned = false
    /// Runs when the full-screen ad on screen closes.
    private var afterAd: (() -> Void)?

    init(pacing: AdPacing = AdPacing()) {
        self.pacing = pacing
    }

    var showsBanner: Bool { canRequestAds && !bannerAdUnitID.isEmpty }

    /// Consent form (where required), then the tracking prompt, then the SDK. Call once the
    /// main screen is up.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        // Unit tests run inside the app: no consent form, tracking prompt or ads there.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }

        try? await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())
        try? await ConsentForm.loadAndPresentIfRequired(from: nil)
        guard ConsentInformation.shared.canRequestAds else { return }

        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            _ = await ATTrackingManager.requestTrackingAuthorization()
        }
        _ = await MobileAds.shared.start()
        canRequestAds = true
        loadInterstitial()
        loadRewarded()
    }

    /// Google requires a way back to the consent form where it applies (EEA, UK, some US states).
    var privacyOptionsRequired: Bool {
        ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }

    func showPrivacyOptions() {
        ConsentForm.presentPrivacyOptionsForm(from: Self.topViewController()) { _ in }
    }

    // MARK: - Interstitial

    /// Call when a lesson or review is finished (on its complete screen).
    func lessonCompleted() {
        pacing.recordCompletion()
        interstitialPending = true
    }

    /// The player watched a rewarded ad in this lesson: no interstitial straight after it. The
    /// count isn't reset, so if one was due it shows after the next lesson instead.
    func skipPendingInterstitial() {
        interstitialPending = false
    }

    /// Call when the lesson screen has closed. Shows the interstitial if one is due and loaded;
    /// if it isn't loaded, skips silently. Returns whether an ad is showing.
    @discardableResult
    func showInterstitialIfDue() -> Bool {
        guard interstitialPending else { return false }
        interstitialPending = false
        guard canRequestAds, !isPresentingAd, pacing.isDue(every: RemoteSettings.interstitialEveryLessons) else {
            return false
        }
        guard let ad = interstitial else {
            loadInterstitial()
            return false
        }
        interstitial = nil
        pacing.resetCount()
        isPresentingAd = true
        afterAd = { [weak self] in self?.loadInterstitial() }
        ad.present(from: Self.topViewController())
        return true
    }

    private func loadInterstitial() {
        guard canRequestAds, interstitial == nil, !loadingInterstitial, !interstitialAdUnitID.isEmpty else { return }
        loadingInterstitial = true
        InterstitialAd.load(with: interstitialAdUnitID, request: Request()) { [weak self] ad, _ in
            Task { @MainActor in
                guard let self else { return }
                self.loadingInterstitial = false
                guard let ad else { return }
                ad.fullScreenContentDelegate = self
                self.interstitial = ad
            }
        }
    }

    // MARK: - Rewarded

    /// Shows the loaded rewarded ad. `onReward` runs after the ad closes, only if the reward
    /// was earned; `onClose` runs after it closes either way (after `onReward`).
    func showRewarded(onReward: @escaping () -> Void, onClose: @escaping () -> Void = {}) {
        guard let ad = rewarded, !isPresentingAd else {
            onClose()
            return
        }
        rewarded = nil
        isRewardedReady = false
        rewardEarned = false
        isPresentingAd = true
        afterAd = { [weak self] in
            guard let self else { return }
            if self.rewardEarned { onReward() }
            self.rewardEarned = false
            onClose()
            self.loadRewarded()
        }
        ad.present(from: Self.topViewController()) { [weak self] in
            Task { @MainActor in self?.rewardEarned = true }
        }
    }

    private func loadRewarded() {
        guard canRequestAds, rewarded == nil, !loadingRewarded, !rewardedAdUnitID.isEmpty else { return }
        loadingRewarded = true
        RewardedAd.load(with: rewardedAdUnitID, request: Request()) { [weak self] ad, _ in
            Task { @MainActor in
                guard let self else { return }
                self.loadingRewarded = false
                guard let ad else {
                    // Try again in a while rather than never offering a rewarded ad this session.
                    try? await Task.sleep(for: .seconds(60))
                    self.loadRewarded()
                    return
                }
                ad.fullScreenContentDelegate = self
                self.rewarded = ad
                self.isRewardedReady = true
            }
        }
    }

    // MARK: - Shared

    private func finishPresenting() {
        isPresentingAd = false
        lastAdEndedAt = .now
        let next = afterAd
        afterAd = nil
        next?()
    }

    private static func infoString(_ key: String) -> String {
        let value = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
        return value.hasPrefix("$(") ? "" : value
    }

    static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

extension AdsManager: FullScreenContentDelegate {
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        finishPresenting()
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        finishPresenting()
    }
}

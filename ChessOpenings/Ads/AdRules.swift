import Foundation

/// When the between-lessons interstitial may show. Pure rules, no ad SDK, so they can be tested.
enum InterstitialRule {
    /// The player must have finished this many lessons or reviews before any interstitial.
    static let minimumCompletions = 2

    /// - Parameters:
    ///   - totalCompletions: lessons and reviews finished, ever.
    ///   - sinceLastAd: lessons and reviews finished since the last interstitial (or since install).
    ///   - every: show after every Nth completion (`RemoteSettings.interstitialEveryLessons`).
    ///   - isFirstSession: the app's first launch; never interrupt it.
    static func shouldShow(totalCompletions: Int, sinceLastAd: Int, every: Int, isFirstSession: Bool) -> Bool {
        !isFirstSession && totalCompletions >= minimumCompletions && sinceLastAd >= max(1, every)
    }
}

/// Saved counters behind `InterstitialRule`, plus whether this is the app's first launch session.
final class AdPacing {
    private let defaults: UserDefaults
    private static let totalKey = "ads.completions.total"
    private static let sinceKey = "ads.completions.sinceLastAd"
    private static let launchedKey = "ads.launchedBefore"

    /// True for the whole first run of the app after install (or after its data is cleared).
    let isFirstSession: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isFirstSession = !defaults.bool(forKey: Self.launchedKey)
        defaults.set(true, forKey: Self.launchedKey)
    }

    var totalCompletions: Int { defaults.integer(forKey: Self.totalKey) }
    var sinceLastAd: Int { defaults.integer(forKey: Self.sinceKey) }

    func recordCompletion() {
        defaults.set(totalCompletions + 1, forKey: Self.totalKey)
        defaults.set(sinceLastAd + 1, forKey: Self.sinceKey)
    }

    /// An interstitial showed: start counting again.
    func resetCount() {
        defaults.set(0, forKey: Self.sinceKey)
    }

    func isDue(every: Int) -> Bool {
        InterstitialRule.shouldShow(totalCompletions: totalCompletions, sinceLastAd: sinceLastAd,
                                    every: every, isFirstSession: isFirstSession)
    }
}

/// When a broken streak may be restored by watching a rewarded ad.
enum StreakRestoreRule {
    static let minimumStreak = 2
    static let daysBetweenRestores = 7

    /// - Parameters:
    ///   - lastActiveDay: the last day with a lesson ("yyyy-MM-dd").
    ///   - streak: the streak as it stood on that day.
    ///   - today: today ("yyyy-MM-dd").
    ///   - offeredFor: the `lastActiveDay` of the broken streak last offered (declined or used).
    ///   - lastRestoreDay: the day a streak was last restored.
    static func canOffer(lastActiveDay: String?, streak: Int, today: String,
                         offeredFor: String?, lastRestoreDay: String?) -> Bool {
        guard let last = lastActiveDay, streak >= minimumStreak,
              Day.between(last, today) == 2 else { return false }
        if offeredFor == last { return false }
        if let restored = lastRestoreDay, let gap = Day.between(restored, today), gap < daysBetweenRestores {
            return false
        }
        return true
    }
}

/// "yyyy-MM-dd" day strings, as saved by `ProgressStore`.
enum Day {
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func string(_ offset: Int, from date: Date = Date()) -> String {
        formatter.string(from: Calendar.current.date(byAdding: .day, value: offset, to: date) ?? date)
    }

    /// Whole days from `a` to `b` (positive when `b` is later).
    static func between(_ a: String, _ b: String) -> Int? {
        guard let from = formatter.date(from: a), let to = formatter.date(from: b) else { return nil }
        return Calendar.current.dateComponents([.day], from: from, to: to).day
    }
}

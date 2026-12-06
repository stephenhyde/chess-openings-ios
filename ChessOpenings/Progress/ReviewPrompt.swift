import Foundation
import Observation

/// What led the app to check whether to ask for a rating.
enum ReviewTrigger: String {
    /// A lesson or review finished and the player is back on the path (or the Review tab).
    case lessonFinished = "lesson_finished"
    /// A check was put off because a full-screen ad was showing; retried once it closed.
    case afterAd = "after_ad"
}

enum ReviewDecision: Equatable {
    /// Ask Apple now.
    case ask
    /// Eligible, but a full-screen ad is showing: try again when it closes.
    case waitForAd
    /// Not now.
    case skip
}

/// When to call Apple's rating prompt: once someone has opened the app on a couple of different
/// days and finished a few lessons, right after a lesson that went well (at least
/// `minAccuracy` right first try), back on the path. At most once per app version and at least
/// `minDaysBetween` days apart (Remote Config), never during a lesson, over a full-screen ad or
/// just after one. Apple still decides whether it shows (and limits it to a few times a year).
/// No "Enjoying the app?" pre-prompt; Apple doesn't allow gating.
struct ReviewEligibility {
    var enabled = true
    var minSessionDays = 2
    var minLessons = 3
    var minDaysBetween = 30

    /// Only ask after a good lesson.
    static let minAccuracy = 0.8
    /// Nothing is asked this soon after a full-screen ad closes; the after-ad retry waits this long too.
    static let quietAfterAd: TimeInterval = 10

    func decide(
        stats: ReviewStats,
        currentVersion: String,
        inLesson: Bool,
        adShowing: Bool,
        lastAdEndedAt: Date?,
        now: Date
    ) -> ReviewDecision {
        guard enabled,
              stats.sessionDays >= minSessionDays,
              stats.lessonsCompleted >= minLessons,
              let accuracy = stats.lastLessonAccuracy, accuracy >= Self.minAccuracy,
              stats.lastPromptVersion != currentVersion else { return .skip }
        if let last = stats.lastPromptAt, now.timeIntervalSince(last) < TimeInterval(max(minDaysBetween, 0)) * 86_400 {
            return .skip
        }
        if adShowing { return .waitForAd }
        if let lastAdEndedAt, now.timeIntervalSince(lastAdEndedAt) < Self.quietAfterAd { return .skip }
        if inLesson { return .skip }
        return .ask
    }
}

/// Remembers a check that an ad got in the way of, so it's tried again (once) after the ad.
struct ReviewPromptFlow {
    private(set) var waitingForAd = false

    /// Whether to ask Apple now.
    mutating func handle(_ decision: ReviewDecision, trigger: ReviewTrigger) -> Bool {
        switch decision {
        case .ask:
            waitingForAd = false
            return true
        case .waitForAd:
            // The retry is the one second chance: another ad straight after ends it.
            waitingForAd = trigger != .afterAd
            return false
        case .skip:
            if trigger == .afterAd { waitingForAd = false }
            return false
        }
    }

    /// A full-screen ad closed: whether to check again.
    mutating func adDidDismiss() -> Bool {
        defer { waitingForAd = false }
        return waitingForAd
    }
}

struct ReviewStats: Equatable {
    var sessionDays = 0
    var lessonsCompleted = 0
    /// First-try accuracy (0...1) of the lesson or review that finished last.
    var lastLessonAccuracy: Double?
    var lastPromptAt: Date?
    var lastPromptVersion: String?
}

/// Keeps the few numbers the rating prompt needs, on this device only.
struct ReviewTracker {
    static let standard = ReviewTracker(defaults: .standard)

    private enum Key {
        static let sessionDays = "review.sessionDays"
        static let lessonsCompleted = "review.lessonsCompleted"
        static let lastLessonAccuracy = "review.lastLessonAccuracy"
        static let lastPromptAt = "review.lastPromptAt"
        static let lastPromptVersion = "review.lastPromptVersion"
    }

    let defaults: UserDefaults

    /// The app came to the foreground: counts at most once per calendar day.
    func recordSession(now: Date = .now) {
        let day = Self.dayString(now)
        var days = defaults.stringArray(forKey: Key.sessionDays) ?? []
        guard !days.contains(day) else { return }
        days.append(day)
        defaults.set(Array(days.suffix(10)), forKey: Key.sessionDays)
    }

    /// A lesson or review finished (on its complete screen).
    func recordLessonCompleted(accuracy: Double) {
        defaults.set(defaults.integer(forKey: Key.lessonsCompleted) + 1, forKey: Key.lessonsCompleted)
        defaults.set(min(max(accuracy, 0), 1), forKey: Key.lastLessonAccuracy)
    }

    var stats: ReviewStats {
        ReviewStats(
            sessionDays: defaults.stringArray(forKey: Key.sessionDays)?.count ?? 0,
            lessonsCompleted: defaults.integer(forKey: Key.lessonsCompleted),
            lastLessonAccuracy: defaults.object(forKey: Key.lastLessonAccuracy) as? Double,
            lastPromptAt: defaults.object(forKey: Key.lastPromptAt) as? Date,
            lastPromptVersion: defaults.string(forKey: Key.lastPromptVersion)
        )
    }

    func didPrompt(version: String = Self.currentVersion, now: Date = .now) {
        defaults.set(now, forKey: Key.lastPromptAt)
        defaults.set(version, forKey: Key.lastPromptVersion)
    }

    /// Debug: moves every saved day back by one (with "Pretend a day has passed"), then counts today.
    func pretendADayPassed(now: Date = .now) {
        let days = defaults.stringArray(forKey: Key.sessionDays) ?? []
        defaults.set(days.compactMap(Self.dayBefore), forKey: Key.sessionDays)
        if let last = defaults.object(forKey: Key.lastPromptAt) as? Date {
            defaults.set(last.addingTimeInterval(-86_400), forKey: Key.lastPromptAt)
        }
        recordSession(now: now)
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func dayString(_ date: Date) -> String {
        dayFormatter.string(from: date)
    }

    private static func dayBefore(_ day: String) -> String? {
        dayFormatter.date(from: day)
            .flatMap { Calendar.current.date(byAdding: .day, value: -1, to: $0) }
            .map(dayFormatter.string)
    }
}

/// Shared between the lesson screens and RootView, which owns Apple's prompt: lessons say when
/// they're on screen and when a lesson flow has ended; RootView decides whether to ask.
@MainActor
@Observable
final class ReviewPrompter {
    /// Lesson screens currently up (never ask over one).
    var lessonsOnScreen = 0
    /// Bumped each time a lesson flow ends and the player is back on the path or Review tab.
    private(set) var checkRequests = 0
    var flow = ReviewPromptFlow()

    func lessonFlowEnded() { checkRequests += 1 }
}

import XCTest
@testable import ChessOpenings

final class ReviewEligibilityTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let rules = ReviewEligibility(enabled: true, minSessionDays: 2, minLessons: 3, minDaysBetween: 30)
    private let day: TimeInterval = 86_400

    private func decide(
        _ rules: ReviewEligibility? = nil,
        days: Int = 2, lessons: Int = 3, accuracy: Double? = 0.9,
        lastPromptAt: Date? = nil, lastVersion: String? = nil, version: String = "1.0",
        inLesson: Bool = false, adShowing: Bool = false, lastAdEndedAt: Date? = nil
    ) -> ReviewDecision {
        (rules ?? self.rules).decide(
            stats: ReviewStats(sessionDays: days, lessonsCompleted: lessons, lastLessonAccuracy: accuracy,
                               lastPromptAt: lastPromptAt, lastPromptVersion: lastVersion),
            currentVersion: version,
            inLesson: inLesson, adShowing: adShowing, lastAdEndedAt: lastAdEndedAt, now: now
        )
    }

    func testAsksWhenAllConditionsMet() {
        XCTAssertEqual(decide(), .ask)
    }

    func testNeedsTwoDaysAndThreeLessons() {
        XCTAssertEqual(decide(days: 1), .skip)
        XCTAssertEqual(decide(days: 0), .skip)
        XCTAssertEqual(decide(lessons: 2), .skip)
        XCTAssertEqual(decide(days: 5, lessons: 40), .ask)
    }

    func testOnlyAfterAGoodLesson() {
        XCTAssertEqual(decide(accuracy: 0.8), .ask, "80% counts")
        XCTAssertEqual(decide(accuracy: 1), .ask)
        XCTAssertEqual(decide(accuracy: 0.79), .skip)
        XCTAssertEqual(decide(accuracy: nil), .skip, "no lesson recorded yet")
    }

    func testDefaultsMatchTheRemoteConfigDefaults() {
        let defaults = ReviewEligibility()
        XCTAssertTrue(defaults.enabled)
        XCTAssertEqual(defaults.minSessionDays, 2)
        XCTAssertEqual(defaults.minLessons, 3)
        XCTAssertEqual(defaults.minDaysBetween, 30)
        XCTAssertEqual(RemoteSettings.defaults["review_prompt_enabled"] as? Bool, true)
        XCTAssertEqual(RemoteSettings.defaults["review_min_session_days"] as? Int, 2)
        XCTAssertEqual(RemoteSettings.defaults["review_min_lessons"] as? Int, 3)
        XCTAssertEqual(RemoteSettings.defaults["review_min_days_between"] as? Int, 30)
    }

    func testRemoteConfigCanTurnItOffOrChangeThresholds() {
        XCTAssertEqual(decide(ReviewEligibility(enabled: false)), .skip)
        XCTAssertEqual(decide(ReviewEligibility(minSessionDays: 1, minLessons: 1), days: 1, lessons: 1), .ask)
        XCTAssertEqual(decide(ReviewEligibility(minSessionDays: 3, minLessons: 10)), .skip)
    }

    // MARK: Once per version and cooldown

    func testOncePerVersion() {
        XCTAssertEqual(decide(lastPromptAt: now.addingTimeInterval(-365 * day), lastVersion: "1.0"), .skip)
        XCTAssertEqual(decide(lastPromptAt: now.addingTimeInterval(-365 * day), lastVersion: "0.9"), .ask)
    }

    func testDaysBetweenPrompts() {
        XCTAssertEqual(decide(lastPromptAt: now.addingTimeInterval(-29 * day), lastVersion: "0.9"), .skip)
        XCTAssertEqual(decide(lastPromptAt: now.addingTimeInterval(-31 * day), lastVersion: "0.9"), .ask)
        let ninety = ReviewEligibility(minDaysBetween: 90)
        XCTAssertEqual(decide(ninety, lastPromptAt: now.addingTimeInterval(-60 * day), lastVersion: "0.9"), .skip)
        XCTAssertEqual(decide(ninety, lastPromptAt: now.addingTimeInterval(-91 * day), lastVersion: "0.9"), .ask)
        let none = ReviewEligibility(minDaysBetween: 0)
        XCTAssertEqual(decide(none, lastPromptAt: now.addingTimeInterval(-60), lastVersion: "0.9"), .ask)
        XCTAssertEqual(decide(none, lastPromptAt: now.addingTimeInterval(-60), lastVersion: "1.0"), .skip)
    }

    // MARK: Lessons and ads

    func testNeverDuringALesson() {
        XCTAssertEqual(decide(inLesson: true), .skip)
    }

    func testWaitsForAnAdThatIsShowing() {
        XCTAssertEqual(decide(adShowing: true), .waitForAd)
    }

    func testNotEligibleMeansNoWaitingForAds() {
        XCTAssertEqual(decide(days: 1, adShowing: true), .skip)
        XCTAssertEqual(decide(accuracy: 0.5, adShowing: true), .skip)
        XCTAssertEqual(decide(lastVersion: "1.0", adShowing: true), .skip)
    }

    func testKeepsTenSecondsFromAnAdThatJustClosed() {
        XCTAssertEqual(decide(lastAdEndedAt: now.addingTimeInterval(-2)), .skip)
        XCTAssertEqual(decide(lastAdEndedAt: now.addingTimeInterval(-9.9)), .skip)
        XCTAssertEqual(decide(lastAdEndedAt: now.addingTimeInterval(-10.5)), .ask)
        XCTAssertEqual(ReviewEligibility.quietAfterAd, 10)
    }
}

final class ReviewPromptFlowTests: XCTestCase {
    func testAsksStraightAwayWhenEligible() {
        var flow = ReviewPromptFlow()
        XCTAssertTrue(flow.handle(.ask, trigger: .lessonFinished))
        XCTAssertFalse(flow.adDidDismiss())
    }

    func testRetriesOnceAfterTheInterstitialCloses() {
        var flow = ReviewPromptFlow()
        XCTAssertFalse(flow.handle(.waitForAd, trigger: .lessonFinished))
        XCTAssertTrue(flow.waitingForAd)
        XCTAssertTrue(flow.adDidDismiss())
        XCTAssertTrue(flow.handle(.ask, trigger: .afterAd))
        XCTAssertFalse(flow.adDidDismiss(), "nothing left waiting for the next ad")
    }

    func testOnlyOneRetry() {
        var flow = ReviewPromptFlow()
        _ = flow.handle(.waitForAd, trigger: .lessonFinished)
        XCTAssertTrue(flow.adDidDismiss())
        XCTAssertFalse(flow.handle(.waitForAd, trigger: .afterAd))
        XCTAssertFalse(flow.adDidDismiss())
    }

    func testRetrySkippedWhenANewLessonStarted() {
        var flow = ReviewPromptFlow()
        _ = flow.handle(.waitForAd, trigger: .lessonFinished)
        XCTAssertTrue(flow.adDidDismiss())
        XCTAssertFalse(flow.handle(.skip, trigger: .afterAd))
        XCTAssertFalse(flow.adDidDismiss())
    }

    func testAdsWithNothingWaitingDoNothing() {
        var flow = ReviewPromptFlow()
        XCTAssertFalse(flow.adDidDismiss())
        _ = flow.handle(.skip, trigger: .lessonFinished)
        XCTAssertFalse(flow.adDidDismiss())
    }
}

final class ReviewTrackerTests: XCTestCase {
    private func tracker() -> ReviewTracker {
        let name = "ReviewTrackerTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return ReviewTracker(defaults: defaults)
    }

    func testCountsLessonsAndKeepsTheLastAccuracy() {
        let tracker = tracker()
        XCTAssertNil(tracker.stats.lastLessonAccuracy)
        tracker.recordLessonCompleted(accuracy: 1)
        tracker.recordLessonCompleted(accuracy: 0.6)
        XCTAssertEqual(tracker.stats.lessonsCompleted, 2)
        XCTAssertEqual(tracker.stats.lastLessonAccuracy, 0.6)
    }

    func testSessionsCountOncePerDay() {
        let tracker = tracker()
        let day1 = Date(timeIntervalSince1970: 2_000_000_000)
        tracker.recordSession(now: day1)
        tracker.recordSession(now: day1.addingTimeInterval(60))
        XCTAssertEqual(tracker.stats.sessionDays, 1)
        tracker.recordSession(now: day1.addingTimeInterval(86_400))
        XCTAssertEqual(tracker.stats.sessionDays, 2)
    }

    func testPretendADayPassedMakesTodayASecondDay() {
        let tracker = tracker()
        tracker.recordSession()
        tracker.pretendADayPassed()
        XCTAssertEqual(tracker.stats.sessionDays, 2)
        tracker.recordSession()
        XCTAssertEqual(tracker.stats.sessionDays, 2)
    }

    func testRemembersThePrompt() {
        let tracker = tracker()
        let when = Date(timeIntervalSince1970: 2_000_000_000)
        tracker.didPrompt(version: "1.0", now: when)
        XCTAssertEqual(tracker.stats.lastPromptAt, when)
        XCTAssertEqual(tracker.stats.lastPromptVersion, "1.0")
    }
}

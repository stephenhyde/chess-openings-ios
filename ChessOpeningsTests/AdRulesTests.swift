import XCTest
@testable import ChessOpenings

/// Ad rules that don't need the ad SDK: bonus XP, streak restore eligibility, interstitial pacing.
final class AdRulesTests: XCTestCase {
    private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "test-\(UUID())")! }

    // MARK: Bonus XP

    func testBonusXPAddsAndCanRankUp() {
        let store = ProgressStore(defaults: freshDefaults())
        XCTAssertNil(store.addBonusXP(40))
        XCTAssertEqual(store.xp, 40)
        XCTAssertEqual(store.addBonusXP(60), .knight, "100 XP reaches Knight")
        XCTAssertEqual(store.xp, 100)
        XCTAssertNil(store.addBonusXP(0))
        XCTAssertNil(store.addBonusXP(-5))
        XCTAssertEqual(store.xp, 100)
    }

    func testBonusXPLeavesStreakAlone() {
        let store = ProgressStore(defaults: freshDefaults())
        store.addBonusXP(10)
        XCTAssertEqual(store.streak, 0)
        XCTAssertFalse(store.practicedToday)
    }

    // MARK: Streak restore rule

    private let today = "2026-11-21"

    func testRestoreOfferedOnlyWhenExactlyOneDayMissed() {
        func offer(_ last: String) -> Bool {
            StreakRestoreRule.canOffer(lastActiveDay: last, streak: 5, today: today, offeredFor: nil, lastRestoreDay: nil)
        }
        XCTAssertFalse(offer("2026-11-21"), "practiced today")
        XCTAssertFalse(offer("2026-11-20"), "practiced yesterday: streak still alive")
        XCTAssertTrue(offer("2026-11-19"), "missed exactly one day")
        XCTAssertFalse(offer("2026-11-18"), "missed two days")
        XCTAssertFalse(StreakRestoreRule.canOffer(lastActiveDay: nil, streak: 5, today: today,
                                                  offeredFor: nil, lastRestoreDay: nil))
    }

    func testRestoreNeedsStreakOfTwo() {
        XCTAssertFalse(StreakRestoreRule.canOffer(lastActiveDay: "2026-11-19", streak: 1, today: today,
                                                  offeredFor: nil, lastRestoreDay: nil))
        XCTAssertTrue(StreakRestoreRule.canOffer(lastActiveDay: "2026-11-19", streak: 2, today: today,
                                                 offeredFor: nil, lastRestoreDay: nil))
    }

    func testRestoreOfferedOncePerBrokenStreak() {
        XCTAssertFalse(StreakRestoreRule.canOffer(lastActiveDay: "2026-11-19", streak: 4, today: today,
                                                  offeredFor: "2026-11-19", lastRestoreDay: nil))
        XCTAssertTrue(StreakRestoreRule.canOffer(lastActiveDay: "2026-11-19", streak: 4, today: today,
                                                 offeredFor: "2026-11-02", lastRestoreDay: nil),
                      "an earlier break's offer doesn't count")
    }

    func testAtMostOneRestorePerSevenDays() {
        func offer(lastRestore: String) -> Bool {
            StreakRestoreRule.canOffer(lastActiveDay: "2026-11-19", streak: 4, today: today,
                                       offeredFor: nil, lastRestoreDay: lastRestore)
        }
        XCTAssertFalse(offer(lastRestore: "2026-11-18"), "3 days ago")
        XCTAssertFalse(offer(lastRestore: "2026-11-15"), "6 days ago")
        XCTAssertTrue(offer(lastRestore: "2026-11-14"), "7 days ago")
    }

    func testDayMathCrossesMonthAndYear() {
        XCTAssertEqual(Day.between("2026-11-30", "2026-12-02"), 2)
        XCTAssertEqual(Day.between("2026-12-31", "2027-01-02"), 2)
        XCTAssertEqual(Day.between("2027-03-07", "2027-03-09"), 2, "across a DST change")
    }

    // MARK: Streak restore in the store

    /// A 2-day streak whose last lesson was two days ago.
    private func storeWithBrokenStreak() -> ProgressStore {
        let store = ProgressStore(defaults: freshDefaults())
        let lesson = Curriculum.shared.lessons[0]
        _ = store.recordLesson(lesson, correctFirstTry: 3, questions: 3)
        store.pretendADayPassed()
        _ = store.recordLesson(lesson, correctFirstTry: 3, questions: 3)
        XCTAssertEqual(store.streak, 2)
        store.pretendADayPassed()
        store.pretendADayPassed()
        return store
    }

    func testRestoreCarriesTheStreakOn() {
        let store = storeWithBrokenStreak()
        XCTAssertEqual(store.streak, 0, "shown as broken")
        XCTAssertEqual(store.restorableStreak, 2)

        store.markStreakRestoreOffered()
        store.restoreStreak()
        XCTAssertEqual(store.streak, 2, "restored, count kept")
        XCTAssertFalse(store.practicedToday)
        XCTAssertNil(store.restorableStreak)
        XCTAssertTrue(store.lastSevenDays[5].active, "yesterday now counts as active")

        let outcome = store.recordLesson(Curriculum.shared.lessons[0], correctFirstTry: 3, questions: 3)
        XCTAssertEqual(outcome.streak, 3, "today's lesson extends it")
    }

    func testDecliningUsesUpTheOffer() {
        let store = storeWithBrokenStreak()
        store.markStreakRestoreOffered()
        XCTAssertNil(store.restorableStreak)
    }

    func testOfferSurvivesRelaunchAndRestoreRespectsWeek() {
        let defaults = freshDefaults()
        let store = ProgressStore(defaults: defaults)
        let lesson = Curriculum.shared.lessons[0]
        _ = store.recordLesson(lesson, correctFirstTry: 1, questions: 1)
        store.pretendADayPassed()
        _ = store.recordLesson(lesson, correctFirstTry: 1, questions: 1)
        store.pretendADayPassed()
        store.pretendADayPassed()
        store.restoreStreak()
        // Practice today, then break again right away: within 7 days of the restore, no offer.
        _ = store.recordLesson(lesson, correctFirstTry: 1, questions: 1)
        store.pretendADayPassed()
        store.pretendADayPassed()
        XCTAssertEqual(store.streak, 0)
        XCTAssertNil(ProgressStore(defaults: defaults).restorableStreak, "restored 2 days ago")
    }

    func testRestoreDoesNothingWhenNotEligible() {
        let store = ProgressStore(defaults: freshDefaults())
        _ = store.recordLesson(Curriculum.shared.lessons[0], correctFirstTry: 1, questions: 1)
        store.pretendADayPassed()
        store.pretendADayPassed()
        store.restoreStreak()
        XCTAssertEqual(store.streak, 0, "a 1-day streak can't be restored")
    }

    // MARK: Interstitial pacing

    func testInterstitialRule() {
        XCTAssertFalse(InterstitialRule.shouldShow(totalCompletions: 5, sinceLastAd: 5, every: 2, isFirstSession: true),
                       "never in the first session")
        XCTAssertFalse(InterstitialRule.shouldShow(totalCompletions: 1, sinceLastAd: 1, every: 1, isFirstSession: false),
                       "never before 2 lessons in total")
        XCTAssertFalse(InterstitialRule.shouldShow(totalCompletions: 3, sinceLastAd: 1, every: 2, isFirstSession: false))
        XCTAssertTrue(InterstitialRule.shouldShow(totalCompletions: 2, sinceLastAd: 2, every: 2, isFirstSession: false))
        XCTAssertTrue(InterstitialRule.shouldShow(totalCompletions: 9, sinceLastAd: 3, every: 3, isFirstSession: false))
        XCTAssertTrue(InterstitialRule.shouldShow(totalCompletions: 2, sinceLastAd: 1, every: 0, isFirstSession: false),
                      "a bad remote value counts as every lesson")
    }

    func testPacingCountsAcrossSessions() {
        let defaults = freshDefaults()
        let first = AdPacing(defaults: defaults)
        XCTAssertTrue(first.isFirstSession)
        first.recordCompletion()
        first.recordCompletion()
        XCTAssertFalse(first.isDue(every: 2), "first session")

        let second = AdPacing(defaults: defaults)
        XCTAssertFalse(second.isFirstSession)
        XCTAssertEqual(second.totalCompletions, 2)
        XCTAssertTrue(second.isDue(every: 2), "carried over from the first session")
        second.resetCount()
        XCTAssertFalse(second.isDue(every: 2))
        second.recordCompletion()
        XCTAssertFalse(second.isDue(every: 2))
        second.recordCompletion()
        XCTAssertTrue(second.isDue(every: 2), "every 2nd lesson")
    }
}

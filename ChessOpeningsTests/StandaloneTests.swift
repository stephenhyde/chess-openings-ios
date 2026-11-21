import XCTest
@testable import ChessOpenings

/// v1 ships without the backend: everything below must work on the device alone.
final class StandaloneTests: XCTestCase {
    private func result(_ id: String, _ correct: Bool) -> AttemptPayload.Result {
        .init(openingId: id, quizType: "name_it", correctFirstTry: correct, mistakes: correct ? 0 : 1)
    }

    func testThisBuildRunsWithoutTheBackend() {
        XCTAssertFalse(Backend.isEnabled)
        XCTAssertNil(APIClient.configuredBaseURL)
        XCTAssertFalse(APIClient.shared.isConfigured)
    }

    func testReviewsComeDueOnTheDeviceAndMoveThroughBoxes() {
        let store = ProgressStore(defaults: UserDefaults(suiteName: "test-\(UUID())")!)
        store.scheduleReviews([result("a", true), result("b", true), result("b", false)])
        XCTAssertEqual(store.reviewCard("a")?.box, 1)
        XCTAssertEqual(store.reviewCard("b")?.box, 1)
        XCTAssertTrue(store.dueOpeningIDs.isEmpty, "nothing is due the day it's learned")

        store.pretendADayPassed()
        XCTAssertEqual(Set(store.dueOpeningIDs), ["a", "b"])

        store.scheduleReviews([result("a", true), result("b", false)])
        XCTAssertEqual(store.reviewCard("a")?.box, 2)
        XCTAssertEqual(store.reviewCard("b")?.box, 1)
        store.pretendADayPassed()
        XCTAssertEqual(store.dueOpeningIDs, ["b"], "box 2 waits three days")
        store.pretendADayPassed()
        store.pretendADayPassed()
        XCTAssertEqual(store.dueOpeningIDs, ["b", "a"], "both due, most overdue (b, due since day 1) first")

        store.reset()
        XCTAssertTrue(store.dueOpeningIDs.isEmpty)
    }

    func testScheduleSurvivesRelaunch() {
        let defaults = UserDefaults(suiteName: "test-\(UUID())")!
        ProgressStore(defaults: defaults).scheduleReviews([result("a", true)])
        XCTAssertNotNil(ProgressStore(defaults: defaults).reviewCard("a"))
    }

    @MainActor
    func testFinishedLessonsAreNotQueuedForAServer() {
        let defaults = UserDefaults(suiteName: "test-\(UUID())")!
        let progress = ProgressStore(defaults: defaults)
        let account = AccountStore(progress: progress, api: APIClient(baseURL: nil), defaults: defaults)
        let session = LessonSession(lesson: Curriculum.shared.lessons[0], alreadyCompleted: true)
        let before = account.pending.count
        account.enqueue(session.attemptPayload())
        XCTAssertEqual(account.pending.count, before)
        XCTAssertFalse(account.canSignIn)
    }
}

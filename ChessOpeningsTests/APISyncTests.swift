import XCTest
@testable import ChessOpenings

/// Runs against a local API (`bin/rails server -p 3009` in chess-openings-api); skipped when it isn't running.
@MainActor
final class APISyncTests: XCTestCase {
    func testLessonAttemptSyncsAndServerProgressIsAdopted() async throws {
        let api = APIClient(baseURL: URL(string: "http://localhost:3009"))
        guard (try? await api.raw("GET", "up", authorized: false)) != nil else {
            throw XCTSkip("Local API isn't running")
        }
        TokenStore.token = nil
        let defaults = UserDefaults(suiteName: "sync-test-\(UUID())")!
        let progress = ProgressStore(defaults: defaults)
        let account = AccountStore(progress: progress, api: api, defaults: defaults)

        await account.devSignIn(subject: "xctest-\(UUID())")
        XCTAssertTrue(account.isSignedIn, account.lastError ?? "")
        XCTAssertEqual(progress.xp, 0)

        // Play lesson 1 perfectly: every question answered right on the first try.
        let lesson = Curriculum.shared.unit.lessons[0]
        let session = LessonSession(lesson: lesson, alreadyCompleted: true)
        while session.stage != .complete {
            session.answer(correct: true, answer: "")
            session.advance()
        }
        account.enqueue(session.attemptPayload())
        await account.sync()

        XCTAssertTrue(account.pending.isEmpty)
        XCTAssertEqual(progress.xp, 28)
        XCTAssertEqual(progress.streak, 1)
        XCTAssertEqual(progress.timesCompleted(lesson), 1)

        await account.signOut()
        XCTAssertFalse(account.isSignedIn)
    }
}

import XCTest
@testable import ChessOpenings

final class ChessOpeningsTests: XCTestCase {
    func testEveryOpeningIsALegalLine() {
        for opening in Curriculum.shared.openings {
            var position = Position.start
            for san in opening.moves {
                guard let next = position.applying(san: san) else {
                    return XCTFail("\(opening.title): \(san) is not legal")
                }
                position = next
            }
        }
    }

    func testCurriculumIsConsistent() {
        let curriculum = Curriculum.shared
        XCTAssertEqual(curriculum.units.map(\.number), Array(1...curriculum.units.count))
        XCTAssertEqual(Set(curriculum.openings.map(\.title)).count, curriculum.openings.count, "titles must be unique")
        XCTAssertEqual(Set(curriculum.lessons.map(\.id)).count, curriculum.lessons.count)
        let taught = curriculum.lessons.filter { !$0.review }.flatMap(\.openings)
        XCTAssertEqual(Set(taught).count, taught.count, "each opening is taught in exactly one lesson")
        XCTAssertEqual(Set(taught), Set(curriculum.openings.map(\.id)), "every opening is taught somewhere")
        for unit in curriculum.units {
            XCTAssertTrue(unit.lessons.last?.review ?? false, "\(unit.title) ends with a review")
        }
    }

    func testCastlingMovesTheRook() {
        let p = Position.after(["e4", "e5", "Nf3", "Nc6", "Bc4", "Bc5", "O-O"])
        XCTAssertEqual(p.board[Square("g1")!]?.kind, .king)
        XCTAssertEqual(p.board[Square("f1")!]?.kind, .rook)
        XCTAssertNil(p.board[Square("h1")!])
    }

    func testDisambiguationAndIllegalMoves() {
        // Both knights can reach d2, so the move needs a file hint.
        let p = Position.after(["Nf3", "a6", "d3", "a5"])
        XCTAssertNil(p.resolve("Nd2"))
        XCTAssertEqual(p.resolve("Nbd2")?.from, Square("b1"))
        XCTAssertEqual(p.resolve("Nfd2")?.from, Square("f3"))
        XCTAssertNil(Position.start.resolve("e5"))
        XCTAssertNil(Position.start.resolve("Bc4"))
    }

    func testEveryLessonMakesQuestionsWithFourChoicesWhenPossible() {
        for lesson in Curriculum.shared.lessons {
            let questions = QuestionMaker.lesson(lesson)
            XCTAssertFalse(questions.isEmpty, lesson.title)
            for q in questions {
                switch q.kind {
                case .nextMove(let ply, let options):
                    XCTAssertTrue(options.contains(q.opening.moves[ply]))
                    XCTAssertEqual(options.count, 4, "\(q.opening.title) \(options)")
                case .nameIt(let options):
                    XCTAssertTrue(options.contains(q.opening.title))
                    XCTAssertGreaterThanOrEqual(options.count, 3)
                case .playIt:
                    break
                }
            }
        }
    }

    func testStreakGrowsDayByDayAndBreaks() {
        let defaults = UserDefaults(suiteName: "test-\(UUID())")!
        let store = ProgressStore(defaults: defaults)
        let lesson = Curriculum.shared.lessons[0]
        XCTAssertEqual(store.recordLesson(lesson, correctFirstTry: 9, questions: 9).streak, 1)
        XCTAssertFalse(store.recordLesson(lesson, correctFirstTry: 9, questions: 9).streakExtended)
        store.pretendADayPassed()
        XCTAssertEqual(store.recordLesson(lesson, correctFirstTry: 9, questions: 9).streak, 2)
        store.pretendADayPassed()
        store.pretendADayPassed()
        XCTAssertEqual(store.streak, 0)
        XCTAssertEqual(store.recordLesson(lesson, correctFirstTry: 9, questions: 9).streak, 1)
    }

    /// Next-move choices are previewed on the board, so every one must be playable from the question position.
    func testNextMoveChoicesAreAllPlayable() {
        let pool = Curriculum.shared.openings
        for opening in pool {
            guard case let .nextMove(ply, options) = QuestionMaker.nextMove(opening, pool).kind else {
                return XCTFail("expected a next-move question")
            }
            let position = Position.after(opening.moves, count: ply)
            XCTAssertEqual(options.count, 4, opening.title)
            XCTAssertTrue(options.contains(opening.moves[ply]), opening.title)
            for option in options {
                XCTAssertNotNil(position.resolve(option), "\(opening.title): \(option) can't be previewed")
            }
        }
    }
}

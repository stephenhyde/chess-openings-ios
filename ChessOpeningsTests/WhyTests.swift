import XCTest
@testable import ChessOpenings

final class WhyTests: XCTestCase {
    func testWalkthroughsAreLegalAndPointAtRealPieces() {
        let walks = Curriculum.shared.openings.filter(\.hasWhy)
        XCTAssertGreaterThanOrEqual(walks.count, 20)
        for opening in walks {
            let walk = opening.walkMoves
            XCTAssertEqual(Array(walk.prefix(opening.moves.count)), opening.moves, opening.title)
            let steps = opening.steps ?? []
            XCTAssertTrue((4...6).contains(steps.count), "\(opening.title) has \(steps.count) steps")
            XCTAssertNotNil(opening.plans, opening.title)
            for step in steps {
                XCTAssertTrue((1...walk.count).contains(step.ply), "\(opening.title) ply \(step.ply)")
                XCTAssertEqual(walk[step.ply - 1], step.san, opening.title)
                let position = Position.after(walk, count: step.ply)
                for arrow in step.arrowSquares {
                    XCTAssertNotNil(position.board[arrow.from], "\(opening.title) ply \(step.ply): arrow from an empty square")
                }
                XCTAssertEqual(step.arrowSquares.count, step.arrows?.count ?? 0, opening.title)
                XCTAssertEqual(step.highlightSquares.count, step.highlights?.count ?? 0, opening.title)
            }
            var position = Position.start
            for san in walk {
                guard let next = position.applying(san: san) else { return XCTFail("\(opening.title): \(san) is not legal") }
                position = next
            }
        }
    }

    func testTranspositionsReachTheSamePosition() {
        for opening in Curriculum.shared.openings {
            let target = Position.after(opening.moves)
            for t in opening.transpositions ?? [] where t.isSamePosition {
                XCTAssertEqual(Position.after(t.moves).board, target.board, "\(opening.title) via \(t.moves)")
            }
        }
    }

    func testReplaysShowLearnCardsAndCanSkipThem() {
        let lesson = Curriculum.shared.lessons.first { !$0.review }!
        let first = LessonSession(lesson: lesson, alreadyCompleted: false)
        XCTAssertEqual(first.stage, .learn(0))
        XCTAssertFalse(first.isReplay)

        let replay = LessonSession(lesson: lesson, alreadyCompleted: true)
        XCTAssertEqual(replay.stage, .learn(0))
        XCTAssertTrue(replay.isReplay)
        XCTAssertEqual(replay.toLearn.count, first.toLearn.count)
        replay.skipLearning()
        XCTAssertEqual(replay.stage, .quiz)

        let review = Curriculum.shared.lessons.first(where: \.review)!
        XCTAssertEqual(LessonSession(lesson: review, alreadyCompleted: true).stage, .quiz)
    }

    func testTheWhyChipIsOfferedOncePerOpening() {
        let defaults = UserDefaults(suiteName: "why-\(UUID())")!
        let withWhy = Curriculum.shared.openings.first(where: \.hasWhy)!
        let without = Curriculum.shared.openings.first { !$0.hasWhy }!
        XCTAssertTrue(WhyOffers.shouldOffer(withWhy, defaults: defaults))
        XCTAssertFalse(WhyOffers.shouldOffer(without, defaults: defaults))
        WhyOffers.markOffered(withWhy, defaults: defaults)
        XCTAssertFalse(WhyOffers.shouldOffer(withWhy, defaults: defaults))
    }
}

final class CurriculumCacheTests: XCTestCase {
    func testACacheOlderThanTheAppIsIgnored() {
        let bundled = Curriculum.loadBundled()
        let oneUnit = Curriculum.File(units: [bundled.units[1]],
                                      openings: bundled.openings.filter { o in bundled.units[1].lessons.contains { $0.openings.contains(o.id) } })
        XCTAssertNil(Curriculum.usable(oneUnit, over: bundled))
        XCTAssertNotNil(Curriculum.usable(bundled, over: bundled))
    }
}

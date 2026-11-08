import Foundation

struct Question: Identifiable {
    enum Kind {
        /// Watch the line, pick its name.
        case nameIt(options: [String])
        /// Make the moves yourself; the board plays the first `autoPlies` for you.
        case playIt(autoPlies: Int)
        /// Pick the move at `ply` (0-based) from the choices.
        case nextMove(ply: Int, options: [String])
    }

    let id = UUID()
    let kind: Kind
    let opening: Opening
    var isRetry = false

    func retry() -> Question {
        Question(kind: kind, opening: opening, isRetry: true)
    }

    /// The name the API uses for this quiz type.
    var quizType: String {
        switch kind {
        case .nameIt: return "name_it"
        case .playIt: return "play_it"
        case .nextMove: return "next_move"
        }
    }
}

enum QuestionMaker {
    /// Three questions per opening, easiest type first: name it, next move, play it.
    static func lesson(_ lesson: Lesson, curriculum: Curriculum = .shared) -> [Question] {
        let taught = curriculum.openings(in: lesson)
        let pool = curriculum.openingsLearned(through: lesson)

        if lesson.review {
            let makers: [(Opening, [Opening]) -> Question] = [nameIt, nextMove, playIt]
            return taught.shuffled().prefix(12).enumerated().map { i, opening in
                makers[i % makers.count](opening, pool)
            }.shuffled()
        }

        return taught.shuffled().map { nameIt($0, pool) }
            + taught.shuffled().map { nextMove($0, pool) }
            + taught.shuffled().map { playIt($0, pool) }
    }

    /// A Review tab session: openings that are due first, mixed question types, about ten questions.
    static func review(_ openings: [Opening], pool: [Opening], count: Int = 10) -> [Question] {
        guard !openings.isEmpty else { return [] }
        let makers: [(Opening, [Opening]) -> Question] = [nameIt, nextMove, playIt]
        return (0..<count).map { i in
            makers.randomElement()!(openings[i % openings.count], pool)
        }.shuffled()
    }

    static func nameIt(_ opening: Opening, _ pool: [Opening]) -> Question {
        // Closest relatives first (longest shared move order), so the choices are worth thinking about.
        let others = pool.filter { $0 != opening }
            .map { ($0, sharedPrefix($0.moves, opening.moves)) }
            .sorted { $0.1 > $1.1 }
        var picks = Array(others.prefix(2).map(\.0))
        picks += others.dropFirst(2).map(\.0).shuffled().prefix(3 - picks.count)
        let options = ([opening.title] + picks.map(\.title)).uniqued().shuffled()
        return Question(kind: .nameIt(options: options), opening: opening)
    }

    static func nextMove(_ opening: Opening, _ pool: [Opening]) -> Question {
        let ply = opening.moves.count - 1
        let answer = opening.moves[ply]
        let position = Position.after(opening.moves, count: ply)

        // Sibling openings that branch off at this exact move make the best wrong answers.
        let siblings = pool.filter { $0.moves.count > ply && Array($0.moves.prefix(ply)) == Array(opening.moves.prefix(ply)) }
            .map { $0.moves[ply] }
        let common = position.sideToMove == .white
            ? ["d4", "Nc3", "d3", "c3", "O-O", "Bc4", "Bb5", "h3", "Re1", "Bxc6", "Ng5", "b4",
               "Nf3", "e3", "e4", "g3", "Bg5", "Bf4", "Qc2", "a3", "cxd5", "f3"]
            : ["Nf6", "Bc5", "d6", "a6", "Be7", "f5", "d5", "h6", "g6", "Nd4", "b5", "Bb4",
               "e6", "c6", "c5", "e5", "Bg7", "b6", "O-O", "Nbd7", "dxc4", "Nc6"]
        // Last resort: any legal move, so there are always four choices.
        let anyLegal = position.allLegalMoves.compactMap { position.san(for: $0) }.shuffled()
        let distractors = (siblings.shuffled() + common.shuffled() + anyLegal)
            .filter { $0 != answer && position.resolve($0) != nil }
            .uniqued()
            .prefix(3)
        return Question(kind: .nextMove(ply: ply, options: ([answer] + distractors).shuffled()), opening: opening)
    }

    static func playIt(_ opening: Opening, _ pool: [Opening]) -> Question {
        let count = opening.moves.count
        return Question(kind: .playIt(autoPlies: count <= 6 ? 0 : count - 5), opening: opening)
    }

    private static func sharedPrefix(_ a: [String], _ b: [String]) -> Int {
        zip(a, b).prefix { $0 == $1 }.count
    }
}

import Foundation

struct Opening: Codable, Identifiable, Hashable {
    let id: String
    let eco: String
    let lichessName: String
    let title: String
    let moves: [String]
    let idea: String
}

struct Lesson: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let openings: [String]
    var isReview: Bool? = nil
    var piece: String? = nil

    var review: Bool { isReview ?? false }

    /// The piece drawn on this lesson's circle on the path.
    var pieceKind: PieceKind { piece.flatMap { $0.first }.flatMap { PieceKind(rawValue: $0) } ?? .pawn }
}

struct Unit: Codable, Identifiable {
    let id: String
    let number: Int
    let title: String
    let subtitle: String
    let lessons: [Lesson]
}

final class Curriculum {
    static let shared = Curriculum()

    let unit: Unit
    let openings: [Opening]
    private let byID: [String: Opening]

    private struct File: Codable {
        let unit: Unit
        let openings: [Opening]
    }

    init() {
        guard let url = Bundle.main.url(forResource: "Openings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            fatalError("Openings.json missing or invalid")
        }
        unit = file.unit
        openings = file.openings
        byID = Dictionary(uniqueKeysWithValues: file.openings.map { ($0.id, $0) })
    }

    func opening(_ id: String) -> Opening? { byID[id] }

    /// Openings taught in this lesson (the review lesson covers the whole unit).
    func openings(in lesson: Lesson) -> [Opening] {
        lesson.review ? openings : lesson.openings.compactMap { byID[$0] }
    }

    /// Everything taught up to and including this lesson, used for answer choices.
    func openingsLearned(through lesson: Lesson) -> [Opening] {
        guard let index = unit.lessons.firstIndex(of: lesson) else { return openings(in: lesson) }
        return unit.lessons[...index].flatMap { openings(in: $0) }.uniqued()
    }
}

extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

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

    /// Uses the copy last downloaded from the server when there is one, else the one bundled with the app.
    init() {
        let file = Self.loadCached() ?? Self.loadBundled()
        unit = file.unit
        openings = file.openings
        byID = Dictionary(uniqueKeysWithValues: file.openings.map { ($0.id, $0) })
    }

    private static func loadBundled() -> File {
        guard let url = Bundle.main.url(forResource: "Openings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            fatalError("Openings.json missing or invalid")
        }
        return file
    }

    private static func loadCached() -> File? {
        guard let data = try? Data(contentsOf: CurriculumSync.cacheURL),
              let server = try? APIClient.shared.decode(ServerCurriculum.self, from: data),
              let first = server.units.first else { return nil }
        let unit = Unit(id: first.id, number: first.number, title: first.title, subtitle: first.subtitle ?? "",
                        lessons: first.lessons.map {
                            Lesson(id: $0.id, title: $0.title, openings: $0.openingIds,
                                   isReview: $0.review ? true : nil, piece: $0.piece)
                        })
        let openings = server.openings.map {
            Opening(id: $0.id, eco: $0.eco, lichessName: $0.lichessName, title: $0.title, moves: $0.moves, idea: $0.idea)
        }
        // Every lesson must point at openings we have, or the cache is ignored.
        let ids = Set(openings.map(\.id))
        guard unit.lessons.allSatisfy({ $0.openings.allSatisfy(ids.contains) }) else { return nil }
        return File(unit: unit, openings: openings)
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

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

    let units: [Unit]
    let openings: [Opening]
    /// Every lesson in path order, across units.
    let lessons: [Lesson]
    private let byID: [String: Opening]
    private let unitByLesson: [String: Unit]

    private struct File: Codable {
        let units: [Unit]
        let openings: [Opening]
    }

    /// Uses the copy last downloaded from the server when there is one, else the one bundled with the app.
    init() {
        let file = Self.loadCached() ?? Self.loadBundled()
        units = file.units
        openings = file.openings
        lessons = file.units.flatMap(\.lessons)
        byID = Dictionary(uniqueKeysWithValues: file.openings.map { ($0.id, $0) })
        unitByLesson = Dictionary(uniqueKeysWithValues: file.units.flatMap { u in u.lessons.map { ($0.id, u) } })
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
              !server.units.isEmpty else { return nil }
        let units = server.units.map { u in
            Unit(id: u.id, number: u.number, title: u.title, subtitle: u.subtitle ?? "",
                 lessons: u.lessons.map {
                     Lesson(id: $0.id, title: $0.title, openings: $0.openingIds,
                            isReview: $0.review ? true : nil, piece: $0.piece)
                 })
        }
        let openings = server.openings.map {
            Opening(id: $0.id, eco: $0.eco, lichessName: $0.lichessName, title: $0.title, moves: $0.moves, idea: $0.idea)
        }
        // Every lesson must point at openings we have, or the cache is ignored.
        let ids = Set(openings.map(\.id))
        guard units.allSatisfy({ $0.lessons.allSatisfy { $0.openings.allSatisfy(ids.contains) } }) else { return nil }
        return File(units: units, openings: openings)
    }

    func opening(_ id: String) -> Opening? { byID[id] }

    func unit(of lesson: Lesson) -> Unit? { unitByLesson[lesson.id] }

    /// Openings taught in this lesson (a unit's review lesson covers that whole unit).
    func openings(in lesson: Lesson) -> [Opening] {
        guard lesson.review else { return lesson.openings.compactMap { byID[$0] } }
        return (unit(of: lesson)?.lessons ?? []).filter { !$0.review }
            .flatMap { $0.openings.compactMap { byID[$0] } }.uniqued()
    }

    /// Everything taught up to and including this lesson, used for answer choices.
    func openingsLearned(through lesson: Lesson) -> [Opening] {
        guard let index = lessons.firstIndex(of: lesson) else { return openings(in: lesson) }
        return lessons[...index].flatMap { openings(in: $0) }.uniqued()
    }
}

extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

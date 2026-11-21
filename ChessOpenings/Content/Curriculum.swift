import Foundation

struct Opening: Codable, Identifiable, Hashable {
    let id: String
    let eco: String
    let lichessName: String
    let title: String
    let moves: [String]
    let idea: String
    /// The line the "Why?" walkthrough plays, when it goes past `moves`.
    var walk: [String]? = nil
    var steps: [WhyStep]? = nil
    var plans: Plans? = nil
    var transpositions: [Transposition]? = nil
    /// The walkthrough is written but not yet reviewed by a strong player.
    var whyDraft: Bool? = nil

    var hasWhy: Bool { !(steps ?? []).isEmpty }
    var walkMoves: [String] { walk ?? moves }
}

/// One stop of a "Why?" walkthrough: the board after `ply` moves of the walk, with a note.
struct WhyStep: Codable, Hashable {
    let ply: Int
    let san: String
    let note: String
    var arrows: [[String]]? = nil
    var highlights: [String]? = nil

    var arrowSquares: [(from: Square, to: Square)] {
        (arrows ?? []).compactMap { pair in
            guard pair.count == 2, let from = Square(pair[0]), let to = Square(pair[1]) else { return nil }
            return (from, to)
        }
    }

    var highlightSquares: [Square] { (highlights ?? []).compactMap { Square($0) } }
}

struct Plans: Codable, Hashable {
    let white: String
    let black: String
}

/// Another move order reaching the same position, or a named line continuing from it.
struct Transposition: Codable, Hashable {
    let kind: String
    var name: String? = nil
    var eco: String? = nil
    let moves: [String]

    var isSamePosition: Bool { kind == "same_position" }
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
    /// The unit's colour on the path, as "#RRGGBB" (see `UnitColor`).
    var color: String? = nil
}

final class Curriculum {
    static let shared = Curriculum()

    let units: [Unit]
    let openings: [Opening]
    /// Every lesson in path order, across units.
    let lessons: [Lesson]
    private let byID: [String: Opening]
    private let unitByLesson: [String: Unit]

    struct File: Codable {
        let units: [Unit]
        let openings: [Opening]
    }

    /// Uses the copy last downloaded from the server when there is one (backend builds only),
    /// else the one bundled with the app.
    init() {
        let bundled = Self.loadBundled()
        let cached = Backend.isEnabled ? Self.loadCached() : nil
        let file = cached.flatMap { Self.usable($0, over: bundled) } ?? bundled
        units = file.units
        openings = file.openings
        lessons = file.units.flatMap(\.lessons)
        byID = Dictionary(uniqueKeysWithValues: file.openings.map { ($0.id, $0) })
        unitByLesson = Dictionary(uniqueKeysWithValues: file.units.flatMap { u in u.lessons.map { ($0.id, u) } })
    }

    static func loadBundled() -> File {
        guard let url = Bundle.main.url(forResource: "Openings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            fatalError("Openings.json missing or invalid")
        }
        return file
    }

    /// The server copy wins, unless it is older than the app: a cache missing units or openings
    /// that ship in the app (say, downloaded before they were added, from a server the device can no
    /// longer reach) would otherwise hide them for good.
    static func usable(_ cached: File, over bundled: File) -> File? {
        guard Set(bundled.units.map(\.id)).isSubset(of: cached.units.map(\.id)),
              Set(bundled.openings.map(\.id)).isSubset(of: cached.openings.map(\.id)) else { return nil }
        return fillingColors(fillingWhy(cached, from: bundled), from: bundled)
    }

    /// A curriculum cached from a server that doesn't send walkthroughs yet borrows them from the
    /// bundled copy, for openings whose moves are unchanged.
    private static func fillingWhy(_ file: File, from bundled: File) -> File {
        let extras = Dictionary(uniqueKeysWithValues: bundled.openings.map { ($0.id, $0) })
        let openings = file.openings.map { o -> Opening in
            guard o.steps == nil, o.transpositions == nil, let b = extras[o.id], b.moves == o.moves else { return o }
            var o = o
            o.walk = b.walk
            o.steps = b.steps
            o.plans = b.plans
            o.transpositions = b.transpositions
            o.whyDraft = b.whyDraft
            return o
        }
        return File(units: file.units, openings: openings)
    }

    /// A curriculum cached from a server that doesn't send unit colours yet borrows them from the bundled copy.
    private static func fillingColors(_ file: File, from bundled: File) -> File {
        let colors = Dictionary(uniqueKeysWithValues: bundled.units.map { ($0.id, $0.color) })
        let units = file.units.map { u -> Unit in
            guard u.color == nil, let color = colors[u.id] ?? nil else { return u }
            var u = u
            u.color = color
            return u
        }
        return File(units: units, openings: file.openings)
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
                 },
                 color: u.color)
        }
        let openings = server.openings.map {
            Opening(id: $0.id, eco: $0.eco, lichessName: $0.lichessName, title: $0.title, moves: $0.moves, idea: $0.idea,
                    walk: $0.walk, steps: $0.steps, plans: $0.plans, transpositions: $0.transpositions,
                    whyDraft: $0.whyDraft)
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

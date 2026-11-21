import Foundation
import Observation

enum Rank: Int, CaseIterable, Comparable {
    case pawn, knight, bishop, rook, queen, king

    var title: String {
        switch self {
        case .pawn: return "Pawn"
        case .knight: return "Knight"
        case .bishop: return "Bishop"
        case .rook: return "Rook"
        case .queen: return "Queen"
        case .king: return "King"
        }
    }

    var glyph: String {
        switch self {
        case .pawn: return PieceKind.pawn.solidGlyph
        case .knight: return PieceKind.knight.solidGlyph
        case .bishop: return PieceKind.bishop.solidGlyph
        case .rook: return PieceKind.rook.solidGlyph
        case .queen: return PieceKind.queen.solidGlyph
        case .king: return PieceKind.king.solidGlyph
        }
    }

    var minXP: Int { [0, 100, 250, 500, 1000, 2000][rawValue] }

    static func forXP(_ xp: Int) -> Rank {
        allCases.last { xp >= $0.minXP } ?? .pawn
    }

    var next: Rank? { Rank(rawValue: rawValue + 1) }

    static func < (a: Rank, b: Rank) -> Bool { a.rawValue < b.rawValue }
}

struct LessonOutcome {
    let xpGained: Int
    let accuracy: Double
    let streak: Int
    let streakExtended: Bool
    let rankUp: Rank?
}

@Observable
final class ProgressStore {
    private struct State: Codable {
        var xp = 0
        var streak = 0
        var lastActiveDay: String?
        var activeDays: [String] = []
        var completedLessons: [String: Int] = [:]
    }

    private var state: State {
        didSet { save() }
    }

    /// One opening's place in the on-device review schedule (Leitner boxes 1...5).
    struct ReviewCard: Codable, Equatable {
        var box: Int
        var dueDay: String
    }

    /// Kept under its own key so adding it never disturbs saved progress.
    private var reviews: [String: ReviewCard] {
        didSet { saveReviews() }
    }

    /// Streak restores (rewarded ad), under its own key like the review schedule.
    private struct StreakRestoreState: Codable {
        /// `lastActiveDay` of the broken streak last offered, so each break is offered once.
        var offeredFor: String?
        var lastRestoreDay: String?
    }

    private var streakRestore: StreakRestoreState {
        didSet {
            if let data = try? JSONEncoder().encode(streakRestore) { defaults.set(data, forKey: Self.streakRestoreKey) }
        }
    }

    private let defaults: UserDefaults
    private static let key = "progress.v1"
    private static let reviewsKey = "reviews.v1"
    private static let streakRestoreKey = "streakRestore.v1"
    /// Days until an opening comes back, by box: a miss sends it to box 1 (tomorrow).
    static let reviewIntervals = [1, 3, 7, 14, 30]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode(State.self, from: data) {
            state = saved
        } else {
            state = State()
        }
        if let data = defaults.data(forKey: Self.reviewsKey),
           let saved = try? JSONDecoder().decode([String: ReviewCard].self, from: data) {
            reviews = saved
        } else {
            reviews = [:]
        }
        if let data = defaults.data(forKey: Self.streakRestoreKey),
           let saved = try? JSONDecoder().decode(StreakRestoreState.self, from: data) {
            streakRestore = saved
        } else {
            streakRestore = StreakRestoreState()
        }
    }

    private func saveReviews() {
        if let data = try? JSONEncoder().encode(reviews) { defaults.set(data, forKey: Self.reviewsKey) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: Self.key) }
    }

    // MARK: Reading

    var xp: Int { state.xp }
    var rank: Rank { Rank.forXP(state.xp) }

    /// The streak as the user sees it: it drops to zero once a whole day is missed.
    var streak: Int {
        guard let last = state.lastActiveDay else { return 0 }
        return last == Self.day(0) || last == Self.day(-1) ? state.streak : 0
    }

    var practicedToday: Bool { state.lastActiveDay == Self.day(0) }

    func timesCompleted(_ lesson: Lesson) -> Int { state.completedLessons[lesson.id] ?? 0 }

    /// A lesson opens when the one before it on the path is done. Nothing that was open is ever
    /// locked again: a lesson also stays open if it, or a later lesson in its unit, is done.
    func isUnlocked(_ lesson: Lesson, in curriculum: Curriculum) -> Bool {
        let lessons = curriculum.lessons
        guard let index = lessons.firstIndex(of: lesson), index > 0 else { return true }
        if timesCompleted(lessons[index - 1]) > 0 { return true }
        let unitLessons = curriculum.unit(of: lesson)?.lessons ?? [lesson]
        let position = unitLessons.firstIndex(of: lesson) ?? 0
        return unitLessons[position...].contains { timesCompleted($0) > 0 }
    }

    /// First open lesson not yet completed, which the path highlights.
    func currentLesson(in curriculum: Curriculum) -> Lesson? {
        curriculum.lessons.first { timesCompleted($0) == 0 && isUnlocked($0, in: curriculum) }
    }

    func openingsLearned(in curriculum: Curriculum, unit: Unit? = nil) -> Int {
        (unit?.lessons ?? curriculum.lessons).filter { timesCompleted($0) > 0 }
            .flatMap { $0.review ? [] : $0.openings }.uniqued().count
    }

    /// Whether each of the last seven days (oldest first) had a lesson.
    var lastSevenDays: [(label: String, active: Bool)] {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE"
        return (-6...0).map { offset in
            let date = Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
            return (formatter.string(from: date), state.activeDays.contains(Self.day(offset)))
        }
    }

    /// Openings whose review day has come, most overdue first.
    var dueOpeningIDs: [String] {
        let today = Self.day(0)
        return reviews.filter { $0.value.dueDay <= today }
            .sorted { ($0.value.dueDay, $0.value.box, $0.key) < ($1.value.dueDay, $1.value.box, $1.key) }
            .map(\.key)
    }

    func reviewCard(_ openingID: String) -> ReviewCard? { reviews[openingID] }

    /// The streak that ended yesterday (exactly one day missed) and may be restored with a
    /// rewarded ad, or nil. Each broken streak is offered once, and one restore per 7 days.
    var restorableStreak: Int? {
        StreakRestoreRule.canOffer(lastActiveDay: state.lastActiveDay, streak: state.streak, today: Self.day(0),
                                   offeredFor: streakRestore.offeredFor,
                                   lastRestoreDay: streakRestore.lastRestoreDay) ? state.streak : nil
    }

    // MARK: Writing

    /// Updates the review schedule from a finished lesson or review. Each opening moves by its
    /// worst first-try answer in the session: all right moves it up a box, any miss sends it to box 1.
    func scheduleReviews(_ results: [AttemptPayload.Result]) {
        var missed: [String: Bool] = [:]
        for r in results { missed[r.openingId] = (missed[r.openingId] ?? false) || !r.correctFirstTry }
        var next = reviews
        for (id, miss) in missed {
            let box: Int
            if miss { box = 1 }
            else if let card = next[id] { box = min(card.box + 1, Self.reviewIntervals.count) }
            else { box = 1 }
            next[id] = ReviewCard(box: box, dueDay: Self.day(Self.reviewIntervals[box - 1]))
        }
        reviews = next
    }

    /// Same XP rules as the server, so the number shown right away matches after sync.
    static func xp(review: Bool, correctFirstTry: Int, questions: Int) -> Int {
        if review { return correctFirstTry + (questions >= 5 ? 2 : 0) }
        return correctFirstTry * 2 + 5 + (questions > 0 && correctFirstTry == questions ? 5 : 0)
    }

    func recordReview(correctFirstTry: Int, questions: Int) -> LessonOutcome {
        record(lessonID: nil, gained: Self.xp(review: true, correctFirstTry: correctFirstTry, questions: questions),
               correctFirstTry: correctFirstTry, questions: questions)
    }

    func recordLesson(_ lesson: Lesson, correctFirstTry: Int, questions: Int) -> LessonOutcome {
        record(lessonID: lesson.id, gained: Self.xp(review: false, correctFirstTry: correctFirstTry, questions: questions),
               correctFirstTry: correctFirstTry, questions: questions)
    }

    private func record(lessonID: String?, gained: Int, correctFirstTry: Int, questions: Int) -> LessonOutcome {
        let oldRank = rank
        let today = Self.day(0)
        let extended = state.lastActiveDay != today

        state.xp += gained
        if extended {
            state.streak = state.lastActiveDay == Self.day(-1) ? state.streak + 1 : 1
            state.lastActiveDay = today
            state.activeDays = (state.activeDays + [today]).suffix(30)
        }
        if let lessonID { state.completedLessons[lessonID, default: 0] += 1 }

        let newRank = rank
        return LessonOutcome(xpGained: gained,
                             accuracy: questions == 0 ? 1 : Double(correctFirstTry) / Double(questions),
                             streak: state.streak,
                             streakExtended: extended,
                             rankUp: newRank > oldRank ? newRank : nil)
    }

    /// Extra XP outside a lesson (the rewarded "double XP"). Returns the new rank if it went up.
    @discardableResult
    func addBonusXP(_ amount: Int) -> Rank? {
        guard amount > 0 else { return nil }
        let oldRank = rank
        state.xp += amount
        return rank > oldRank ? rank : nil
    }

    /// The restore offer was shown (whether or not it's taken): don't offer this break again.
    func markStreakRestoreOffered() {
        streakRestore.offeredFor = state.lastActiveDay
    }

    /// Marks yesterday as active so the broken streak carries on (its count is kept; today's
    /// lesson extends it). Only works while exactly one day has been missed.
    func restoreStreak() {
        guard let last = state.lastActiveDay, Day.between(last, Self.day(0)) == 2,
              state.streak >= StreakRestoreRule.minimumStreak else { return }
        let yesterday = Self.day(-1)
        var next = state
        next.lastActiveDay = yesterday
        if !next.activeDays.contains(yesterday) { next.activeDays = (next.activeDays + [yesterday]).suffix(30) }
        state = next
        streakRestore.offeredFor = last
        streakRestore.lastRestoreDay = Self.day(0)
    }

    /// Adopts the server's numbers after a sync. Lesson counts never go down, so a lesson finished
    /// offline on this device stays done even before the server has seen it.
    func apply(server: ServerProgress) {
        var next = state
        next.xp = server.xpTotal
        next.streak = server.currentStreak
        next.lastActiveDay = server.lastActiveDate
        if let last = server.lastActiveDate, !next.activeDays.contains(last) {
            next.activeDays = (next.activeDays + [last]).suffix(30)
        }
        for (id, count) in server.completedLessons {
            next.completedLessons[id] = max(next.completedLessons[id] ?? 0, count)
        }
        state = next
    }

    // MARK: Prototype controls

    func reset() {
        state = State()
        reviews = [:]
        streakRestore = StreakRestoreState()
    }

    /// Moves every saved day back by one, as if a day had passed, so the streak can be tried out.
    func pretendADayPassed() {
        state.lastActiveDay = state.lastActiveDay.flatMap(Self.shift)
        state.activeDays = state.activeDays.compactMap(Self.shift)
        reviews = reviews.compactMapValues { card in Self.shift(card.dueDay).map { ReviewCard(box: card.box, dueDay: $0) } }
        streakRestore = StreakRestoreState(offeredFor: streakRestore.offeredFor.flatMap(Self.shift),
                                           lastRestoreDay: streakRestore.lastRestoreDay.flatMap(Self.shift))
    }

    // MARK: Days

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func day(_ offset: Int) -> String {
        dayFormatter.string(from: Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date())
    }

    private static func shift(_ day: String) -> String? {
        dayFormatter.date(from: day)
            .flatMap { Calendar.current.date(byAdding: .day, value: -1, to: $0) }
            .map { dayFormatter.string(from: $0) }
    }
}

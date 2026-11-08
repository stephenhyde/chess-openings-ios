import Foundation
import Observation

@Observable
final class LessonSession {
    enum Stage: Equatable {
        case learn(Int)
        case quiz
        case complete
    }

    struct Feedback {
        let correct: Bool
        let answer: String
        var headline: String? = nil
    }

    let lesson: Lesson
    let toLearn: [Opening]
    private(set) var stage: Stage
    private(set) var questions: [Question]
    private(set) var index = 0
    private(set) var feedback: Feedback?
    private(set) var correctFirstTry = 0
    /// One result per question on its first try, for the server.
    private(set) var results: [AttemptPayload.Result] = []
    let firstTryCount: Int
    let isReviewSession: Bool
    /// The lesson was finished before, so the learn cards are a refresher with a Skip button.
    let isReplay: Bool
    let startedAt = Date()

    /// A Review tab session over openings the player has already learned.
    init(review openings: [Opening], curriculum: Curriculum = .shared) {
        lesson = Lesson(id: "review", title: "Review", openings: openings.map(\.id))
        isReviewSession = true
        isReplay = false
        toLearn = []
        let made = QuestionMaker.review(openings, pool: curriculum.openings)
        questions = made
        firstTryCount = made.count
        stage = .quiz
    }

    init(lesson: Lesson, alreadyCompleted: Bool, curriculum: Curriculum = .shared) {
        self.lesson = lesson
        isReviewSession = false
        // Learn cards show on every run of a lesson, replays included (they can be skipped then).
        toLearn = lesson.review ? [] : curriculum.openings(in: lesson)
        isReplay = alreadyCompleted
        let made = QuestionMaker.lesson(lesson, curriculum: curriculum)
        questions = made
        firstTryCount = made.count
        stage = toLearn.isEmpty ? .quiz : .learn(0)
    }

    var current: Question? { questions.indices.contains(index) ? questions[index] : nil }

    var progress: Double {
        let steps = toLearn.count + questions.count
        let done: Int
        switch stage {
        case .learn(let i): done = i
        case .quiz: done = toLearn.count + index + (feedback == nil ? 0 : 1)
        case .complete: done = steps
        }
        return steps == 0 ? 1 : Double(done) / Double(steps)
    }

    func finishLearnCard() {
        guard case .learn(let i) = stage else { return }
        stage = i + 1 < toLearn.count ? .learn(i + 1) : .quiz
    }

    /// Jumps from the learn cards straight to the quiz (offered on replays).
    func skipLearning() {
        guard case .learn = stage else { return }
        stage = .quiz
    }

    func answer(correct: Bool, answer: String, headline: String? = nil) {
        guard let question = current, feedback == nil else { return }
        if correct && !question.isRetry { correctFirstTry += 1 }
        if !question.isRetry {
            results.append(.init(openingId: question.opening.id, quizType: question.quizType,
                                 correctFirstTry: correct, mistakes: correct ? 0 : 1))
        }
        if !correct { questions.append(question.retry()) }
        feedback = Feedback(correct: correct, answer: answer, headline: headline)
    }

    func attemptPayload(completedAt: Date = Date()) -> AttemptPayload {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "0") (\(info?["CFBundleVersion"] as? String ?? "0"))"
        return AttemptPayload(id: UUID().uuidString.lowercased(), kind: isReviewSession ? "review" : "lesson",
                              lessonId: isReviewSession ? nil : lesson.id, startedAt: ISO8601.string(startedAt),
                              completedAt: ISO8601.string(completedAt), timeZone: TimeZone.current.identifier,
                              appVersion: version, results: results)
    }

    func advance() {
        feedback = nil
        index += 1
        if index >= questions.count { stage = .complete }
    }
}

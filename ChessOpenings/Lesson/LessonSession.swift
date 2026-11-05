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
    let firstTryCount: Int

    init(lesson: Lesson, alreadyCompleted: Bool, curriculum: Curriculum = .shared) {
        self.lesson = lesson
        // Learn cards show on the first run of a lesson only; replays go straight to the quiz.
        toLearn = lesson.review || alreadyCompleted ? [] : curriculum.openings(in: lesson)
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

    func answer(correct: Bool, answer: String, headline: String? = nil) {
        guard let question = current, feedback == nil else { return }
        if correct && !question.isRetry { correctFirstTry += 1 }
        if !correct { questions.append(question.retry()) }
        feedback = Feedback(correct: correct, answer: answer, headline: headline)
    }

    func advance() {
        feedback = nil
        index += 1
        if index >= questions.count { stage = .complete }
    }
}

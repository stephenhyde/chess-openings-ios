import SwiftUI

struct LessonView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var session: LessonSession
    @State private var outcome: LessonOutcome?
    @State private var showStreak = false
    @State private var confirmQuit = false

    init(lesson: Lesson, alreadyCompleted: Bool) {
        _session = State(initialValue: LessonSession(lesson: lesson, alreadyCompleted: alreadyCompleted))
    }

    init(review openings: [Opening]) {
        _session = State(initialValue: LessonSession(review: openings))
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if let outcome {
                if showStreak {
                    StreakView(streak: outcome.streak, days: progress.lastSevenDays) { dismiss() }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    LessonCompleteView(outcome: outcome) {
                        if outcome.streakExtended {
                            withAnimation(.spring) { showStreak = true }
                        } else {
                            dismiss()
                        }
                    }
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            } else {
                quiz
            }
        }
        .onChange(of: session.stage) { _, stage in
            guard stage == .complete else { return }
            let result = session.isReviewSession
                ? progress.recordReview(correctFirstTry: session.correctFirstTry, questions: session.firstTryCount)
                : progress.recordLesson(session.lesson, correctFirstTry: session.correctFirstTry,
                                        questions: session.firstTryCount)
            account.enqueue(session.attemptPayload())
            Haptics.celebrate()
            withAnimation(.spring) { outcome = result }
        }
    }

    private var quiz: some View {
        VStack(spacing: 16) {
            HStack(spacing: 14) {
                Button {
                    confirmQuit = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.inkSoft)
                }
                .accessibilityLabel("Quit lesson")
                ProgressBar(value: session.progress)
            }
            .padding(.top, 8)

            Group {
                switch session.stage {
                case .learn(let i):
                    LearnCardView(opening: session.toLearn[i]) {
                        withAnimation(.easeInOut(duration: 0.25)) { session.finishLearnCard() }
                    }
                    .id("learn-\(i)")
                case .quiz:
                    if let question = session.current {
                        questionView(question).id(question.id)
                    }
                case .complete:
                    Color.clear
                }
            }
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) {
            if let feedback = session.feedback {
                FeedbackPanel(feedback: feedback) {
                    withAnimation(.easeInOut(duration: 0.25)) { session.advance() }
                }
                .transition(.move(edge: .bottom))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: session.feedback != nil)
        .confirmationDialog("Quit this lesson?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit", role: .destructive) { dismiss() }
            Button("Keep learning", role: .cancel) {}
        } message: {
            Text("Your progress in this lesson won't be saved.")
        }
    }

    @ViewBuilder
    private func questionView(_ question: Question) -> some View {
        let answered = session.feedback != nil
        switch question.kind {
        case .nameIt(let options):
            NameItView(question: question, options: options, answered: answered, onAnswer: answer)
        case .nextMove(let ply, let options):
            NextMoveView(question: question, ply: ply, options: options, answered: answered, onAnswer: answer)
        case .playIt(let autoPlies):
            PlayItView(question: question, autoPlies: autoPlies, answered: answered, onAnswer: answer)
        }
    }

    private func answer(_ correct: Bool, _ text: String) {
        correct ? Haptics.success() : Haptics.error()
        var headline: String?
        if !correct, case .playIt = session.current?.kind { headline = "Almost! A wrong move on the way" }
        session.answer(correct: correct, answer: text, headline: headline)
    }
}

struct ProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.locked)
                Capsule()
                    .fill(Theme.blue)
                    .frame(width: max(8, geo.size.width * value))
            }
        }
        .frame(height: 8)
        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: value)
    }
}

struct FeedbackPanel: View {
    let feedback: LessonSession.Feedback
    let onContinue: () -> Void
    @State private var praise = ["Nice!", "Great job!", "Spot on!", "Excellent!", "You got it!", "Brilliant!"].randomElement()!

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: feedback.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 30, weight: .bold))
                Text(feedback.correct ? praise : feedback.headline ?? "Not quite")
                    .font(Theme.rounded(feedback.headline == nil ? 24 : 20, .black))
            }
            .foregroundStyle(feedback.correct ? Theme.greenLip : Theme.redLip)

            if !feedback.correct {
                VStack(alignment: .leading, spacing: 2) {
                    Text(feedback.headline == nil ? "Correct answer:" : "The line:")
                        .font(Theme.rounded(16, .heavy))
                    Notation.styled(feedback.answer, size: 17, weight: .semibold)
                }
                .foregroundStyle(Theme.redLip)
                Text("It'll come back later in this lesson.")
                    .font(Theme.rounded(14, .medium))
                    .foregroundStyle(Theme.redLip.opacity(0.8))
            }

            Button("Continue", action: onContinue)
                .buttonStyle(feedback.correct
                             ? ChunkyButtonStyle()
                             : ChunkyButtonStyle(fill: Theme.red, lip: Theme.redLip))
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((feedback.correct ? Theme.greenSoft : Theme.redSoft).ignoresSafeArea(edges: .bottom))
    }
}

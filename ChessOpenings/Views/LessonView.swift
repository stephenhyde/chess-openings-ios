import SwiftUI

struct LessonView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(AccountStore.self) private var account
    @Environment(AdsManager.self) private var ads
    @Environment(ReviewPrompter.self) private var reviewPrompter
    @Environment(\.dismiss) private var dismiss
    @State private var session: LessonSession
    @State private var outcome: LessonOutcome?
    @State private var showStreak = false
    @State private var confirmQuit = false
    /// XP the lesson itself earned (what the rewarded "double XP" adds again).
    @State private var lessonXP = 0
    /// The double XP offer was used (one per lesson).
    @State private var bonusUsed = false
    /// The opening whose "See why it works" chip shows on the current correct-answer banner.
    @State private var whyOffer: Opening?
    @State private var whyOpening: Opening?
    /// The lesson's unit colour; the brand teal for the mixed review.
    private let tint: UnitColor

    init(lesson: Lesson, alreadyCompleted: Bool) {
        _session = State(initialValue: LessonSession(lesson: lesson, alreadyCompleted: alreadyCompleted))
        tint = UnitColor(lesson: lesson)
    }

    init(review openings: [Opening]) {
        _session = State(initialValue: LessonSession(review: openings))
        tint = .brand
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if let outcome {
                if showStreak {
                    StreakView(streak: outcome.streak, days: progress.lastSevenDays) { dismiss() }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    LessonCompleteView(outcome: outcome, doubleXP: doubleXPOffer) {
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
            progress.scheduleReviews(session.results)
            account.enqueue(session.attemptPayload())
            ads.lessonCompleted()
            ReviewTracker.standard.recordLessonCompleted(accuracy: result.accuracy)
            lessonXP = result.xpGained
            Haptics.celebrate()
            withAnimation(.spring) { outcome = result }
        }
        .onAppear { reviewPrompter.lessonsOnScreen += 1 }
        .onDisappear { reviewPrompter.lessonsOnScreen -= 1 }
        .environment(\.unitColor, tint)
    }

    /// The rewarded "double XP" button's action, when a rewarded ad is loaded and it's unused.
    private var doubleXPOffer: DoubleXPOffer? {
        guard !bonusUsed, lessonXP > 0, ads.isRewardedReady else { return nil }
        return DoubleXPOffer(bonus: lessonXP) {
            bonusUsed = true
            ads.showRewarded(onReward: {
                let rankUp = progress.addBonusXP(lessonXP)
                ads.skipPendingInterstitial()
                Haptics.celebrate()
                if let old = outcome {
                    withAnimation(.spring) {
                        outcome = LessonOutcome(xpGained: old.xpGained + lessonXP, accuracy: old.accuracy,
                                                streak: old.streak, streakExtended: old.streakExtended,
                                                rankUp: old.rankUp ?? rankUp)
                    }
                }
            })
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
                if session.isReplay, case .learn = session.stage {
                    Button {
                        Haptics.tap()
                        withAnimation(.easeInOut(duration: 0.25)) { session.skipLearning() }
                    } label: {
                        Text("Skip")
                            .font(Theme.rounded(15, .heavy))
                            .foregroundStyle(tint.lip)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(tint.soft))
                    }
                    .accessibilityLabel("Skip to the quiz")
                    .transition(.opacity)
                }
            }
            .padding(.top, 8)

            Group {
                switch session.stage {
                case .learn(let i):
                    LearnCardView(opening: session.toLearn[i], isRefresher: session.isReplay) {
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
                FeedbackPanel(feedback: feedback, onWhy: whyOffer.map { opening in { whyOpening = opening } }) {
                    whyOffer = nil
                    withAnimation(.easeInOut(duration: 0.25)) { session.advance() }
                }
                .transition(.move(edge: .bottom))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: session.feedback != nil)
        .sheet(item: $whyOpening) { opening in
            WhySheet(opening: opening)
                .environment(\.unitColor, tint)
        }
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
        // The first correct answer for an opening with a walkthrough offers it, once ever.
        if correct, let opening = session.current?.opening, WhyOffers.shouldOffer(opening) {
            WhyOffers.markOffered(opening)
            whyOffer = opening
        }
        session.answer(correct: correct, answer: text, headline: headline)
    }
}

struct ProgressBar: View {
    let value: Double
    @Environment(\.unitColor) private var tint

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.locked)
                Capsule()
                    .fill(tint.fill)
                    .frame(width: max(8, geo.size.width * value))
            }
        }
        .frame(height: 8)
        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: value)
    }
}

struct FeedbackPanel: View {
    let feedback: LessonSession.Feedback
    /// Shows a "See why it works" chip when set.
    var onWhy: (() -> Void)? = nil
    let onContinue: () -> Void
    @State private var praise = ["Nice!", "Great job!", "Spot on!", "Excellent!", "You got it!", "Brilliant!"].randomElement()!

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: feedback.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 30, weight: .bold))
                Text(feedback.correct ? praise : feedback.headline ?? "Not quite")
                    .font(Theme.rounded(feedback.headline == nil ? 24 : 20, .black))
                Spacer(minLength: 0)
                if feedback.correct, let onWhy {
                    Button {
                        Haptics.tap()
                        onWhy()
                    } label: {
                        Label("See why it works", systemImage: "lightbulb.fill")
                            .font(Theme.rounded(14, .heavy))
                            .foregroundStyle(Theme.greenLip)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.white))
                            .overlay(Capsule().strokeBorder(Theme.green.opacity(0.5), lineWidth: 1.5))
                    }
                    .transition(.scale.combined(with: .opacity))
                }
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

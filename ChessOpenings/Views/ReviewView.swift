import SwiftUI

/// The Review tab: practice openings from finished lessons for extra XP, due ones first.
struct ReviewView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(AccountStore.self) private var account
    @Environment(AdsManager.self) private var ads
    @Environment(ReviewPrompter.self) private var reviewPrompter
    @State private var run: ReviewRun?
    private let curriculum = Curriculum.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Review")
                        .font(Theme.rounded(30, .bold))
                        .foregroundStyle(Theme.ink)
                    Text("Keep the openings you've learned sharp. Every review earns XP and counts toward your streak.")
                        .font(Theme.rounded(15, .regular))
                        .foregroundStyle(Theme.inkSoft)
                }

                summaryCard

                if !learned.isEmpty {
                    Text("Openings you know")
                        .font(Theme.rounded(17, .semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 4)
                    VStack(spacing: 8) {
                        ForEach(learned) { opening in
                            HStack {
                                Text(opening.title)
                                    .font(Theme.rounded(16, .regular))
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                                if dueIDs.contains(opening.id) {
                                    Text("Due")
                                        .font(Theme.rounded(12, .semibold))
                                        .foregroundStyle(Theme.blue)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Theme.accentSoft))
                                }
                                Text(opening.eco)
                                    .font(Theme.rounded(13, .medium))
                                    .foregroundStyle(Theme.inkSoft)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line, lineWidth: 1))
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { AdBanner() }
        .background(Theme.background.ignoresSafeArea())
        .refreshable { await account.sync() }
        .fullScreenCover(item: $run, onDismiss: {
            ads.showInterstitialIfDue()
            reviewPrompter.lessonFlowEnded()
        }) { run in
            LessonView(review: run.openings)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if learned.isEmpty {
                Label("Finish your first lesson to unlock reviews.", systemImage: "lock")
                    .font(Theme.rounded(16, .medium))
                    .foregroundStyle(Theme.inkSoft)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(due.count)")
                        .font(Theme.rounded(44, .bold))
                        .foregroundStyle(Theme.blue)
                    Text(due.count == 1 ? "opening due" : "openings due")
                        .font(Theme.rounded(17, .medium))
                        .foregroundStyle(Theme.ink)
                }
                Text(due.isEmpty ? "Nothing is due. A quick round still earns XP."
                                 : "About 10 questions, due openings first.")
                    .font(Theme.rounded(15, .regular))
                    .foregroundStyle(Theme.inkSoft)
                Button("Start review") {
                    Haptics.tap()
                    run = ReviewRun(openings: pickOpenings())
                }
                .buttonStyle(ChunkyButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 1))
    }

    /// Openings from every lesson the player has finished.
    private var learned: [Opening] {
        curriculum.lessons.filter { !$0.review && progress.timesCompleted($0) > 0 }
            .flatMap { curriculum.openings(in: $0) }.uniqued()
    }

    private var dueIDs: Set<String> { Set(account.dueOpeningIDs()) }

    private var due: [Opening] {
        let byID = Dictionary(uniqueKeysWithValues: learned.map { ($0.id, $0) })
        return account.dueOpeningIDs().compactMap { byID[$0] }
    }

    /// Due openings first (up to 5), topped up with others so a session always has some variety.
    private func pickOpenings() -> [Opening] {
        var picks = Array(due.prefix(5))
        let rest = learned.filter { !picks.contains($0) }.shuffled()
        picks += rest.prefix(max(0, 4 - picks.count))
        return picks
    }
}

struct ReviewRun: Identifiable {
    let id = UUID()
    let openings: [Opening]
}

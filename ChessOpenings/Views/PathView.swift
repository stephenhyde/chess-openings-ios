import SwiftUI

struct PathView: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(AccountStore.self) private var account
    @Environment(AdsManager.self) private var ads
    @Environment(ReviewPrompter.self) private var reviewPrompter
    private let curriculum = Curriculum.shared
    @State private var showSavePrompt = false
    /// The broken streak offered in the restore sheet, while it's showing.
    @State private var restoreOffer: StreakOffer?
    @AppStorage("savePrompt.shown") private var savePromptShown = false
    @State private var picked: Lesson?
    @State private var startNext: Lesson?
    @State private var playing: Lesson?
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(curriculum.units) { unit in
                        Group {
                            unitCard(unit)
                            timeline(unit)
                        }
                        .environment(\.unitColor, UnitColor(unit: unit))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            if let next = progress.currentLesson(in: curriculum) {
                Button(startTitle(next)) {
                    Haptics.tap()
                    playing = next
                }
                .buttonStyle(ChunkyButtonStyle())
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Theme.background)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { AdBanner() }
        .background(Theme.background.ignoresSafeArea())
        .onAppear(perform: offerStreakRestore)
        .onChange(of: ads.isRewardedReady) { offerStreakRestore() }
        .onChange(of: progress.restorableStreak) { offerStreakRestore() }
        .sheet(item: $picked, onDismiss: {
            if let lesson = startNext {
                startNext = nil
                playing = lesson
            }
        }) { lesson in
            LessonSheet(lesson: lesson, number: number(of: lesson),
                        unlocked: progress.isUnlocked(lesson, in: curriculum),
                        completed: progress.timesCompleted(lesson) > 0) {
                startNext = lesson
                picked = nil
            }
            .presentationDetents([.height(300)])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $playing, onDismiss: {
            // Back on the path after a lesson: the interstitial if one is due, else the save prompt.
            if !ads.showInterstitialIfDue() { offerSaveProgress() }
            // Then perhaps the App Store rating prompt (it waits out an interstitial; not over the save prompt).
            if !showSavePrompt { reviewPrompter.lessonFlowEnded() }
        }) { lesson in
            LessonView(lesson: lesson, alreadyCompleted: progress.timesCompleted(lesson) > 0)
        }
        .sheet(isPresented: $showSavePrompt) {
            SaveProgressSheet()
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showSettings, onDismiss: offerStreakRestore) {
            SettingsSheet()
                .presentationDetents([.medium])
        }
        .sheet(item: $restoreOffer) { offer in
            StreakRestoreSheet(streak: offer.streak) {
                Haptics.tap()
                ads.showRewarded(onReward: {
                    progress.restoreStreak()
                    Haptics.success()
                }, onClose: { restoreOffer = nil })
            } onDecline: {
                restoreOffer = nil
            }
            .presentationDetents([.height(440)])
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.background)
        }
    }

    /// On the Learn tab, offers to restore a streak that ended yesterday, if a rewarded ad is
    /// ready and nothing else is on screen. Each broken streak is offered once.
    private func offerStreakRestore() {
        guard ads.isRewardedReady, let streak = progress.restorableStreak, restoreOffer == nil,
              playing == nil, picked == nil, !showSettings, !showSavePrompt, !ads.isPresentingAd else { return }
        progress.markStreakRestoreOffered()
        restoreOffer = StreakOffer(streak: streak)
    }

    private var header: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Text(progress.rank.glyph).font(.system(size: 20))
                Text(progress.rank.title).font(Theme.rounded(17, .semibold))
            }
            .foregroundStyle(Theme.ink)
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: "clock")
                Text("\(progress.streak)")
            }
            .foregroundStyle(progress.practicedToday ? Theme.blue : Theme.inkSoft)
            .accessibilityLabel("\(progress.streak) day streak")
            HStack(spacing: 4) {
                Image(systemName: "star")
                Text("\(progress.xp)")
            }
            .foregroundStyle(Theme.ink)
            .accessibilityLabel("\(progress.xp) XP")
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape").foregroundStyle(Theme.inkSoft)
            }
            .accessibilityLabel("Settings")
        }
        .font(Theme.rounded(17, .semibold))
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func unitCard(_ unit: Unit) -> some View {
        let learned = progress.openingsLearned(in: curriculum, unit: unit)
        let total = unit.lessons.filter { !$0.review }.flatMap(\.openings).uniqued().count
        let tint = UnitColor(unit: unit)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Unit \(unit.number) · \(learned) of \(total) learned")
                .font(Theme.rounded(14, .semibold))
                .foregroundStyle(tint.lip)
            Text(unit.title)
                .font(Theme.rounded(26, .bold))
                .foregroundStyle(Theme.ink)
            Text(unit.subtitle)
                .font(Theme.rounded(15, .regular))
                .foregroundStyle(Theme.inkSoft)
            ProgressBar(value: total == 0 ? 0 : Double(learned) / Double(total))
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(tint.soft))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16)
                .fill(tint.fill)
                .frame(width: 6)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.top, unit.number == 1 ? 0 : 16)
    }

    private func timeline(_ unit: Unit) -> some View {
        let lessons = unit.lessons
        return VStack(spacing: 0) {
            ForEach(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
                if index > 0 {
                    Trail(from: xOffset(index - 1), to: xOffset(index), lit: progress.timesCompleted(lessons[index - 1]) > 0)
                        .frame(height: 34)
                }
                LessonNode(lesson: lesson, state: state(of: lesson),
                           preview: curriculum.openings(in: lesson).first?.moves ?? []) {
                    Haptics.tap()
                    picked = lesson
                }
                .offset(x: xOffset(index))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func xOffset(_ index: Int) -> CGFloat {
        CGFloat(sin(Double(index) * .pi / 2.5)) * 80
    }

    private func offerSaveProgress() {
        guard !savePromptShown, !account.isSignedIn, account.canSignIn,
              curriculum.lessons.contains(where: { progress.timesCompleted($0) > 0 }) else { return }
        savePromptShown = true
        showSavePrompt = true
    }

    private func number(of lesson: Lesson) -> Int {
        (curriculum.unit(of: lesson)?.lessons.firstIndex(of: lesson) ?? 0) + 1
    }

    private func startTitle(_ lesson: Lesson) -> String {
        if curriculum.lessons.first == lesson { return "Start lesson 1" }
        let unitNumber = curriculum.unit(of: lesson)?.number ?? 1
        return lesson.review ? "Continue with the unit \(unitNumber) review"
                             : "Continue with unit \(unitNumber), lesson \(number(of: lesson))"
    }

    private func state(of lesson: Lesson) -> LessonNode.NodeState {
        if progress.timesCompleted(lesson) > 0 { return .done }
        if progress.isUnlocked(lesson, in: curriculum) { return .current }
        return .locked
    }
}

/// Dotted trail joining two circles on the path; in the unit colour once the earlier lesson is done.
struct Trail: View {
    let from: CGFloat
    let to: CGFloat
    let lit: Bool
    @Environment(\.unitColor) private var tint

    var body: some View {
        Canvas { context, size in
            let start = CGPoint(x: size.width / 2 + from, y: 0)
            let end = CGPoint(x: size.width / 2 + to, y: size.height)
            var path = Path()
            path.move(to: start)
            path.addCurve(to: end, control1: CGPoint(x: start.x, y: size.height * 0.6),
                          control2: CGPoint(x: end.x, y: size.height * 0.4))
            context.stroke(path, with: .color(lit ? tint.fill : Theme.lockedLip),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 9]))
        }
    }
}

struct LessonNode: View {
    enum NodeState { case done, current, locked }

    let lesson: Lesson
    let state: NodeState
    /// Moves of the lesson's first opening, played on the mini board inside the current circle.
    let preview: [String]
    let action: () -> Void
    @State private var bob = false
    @Environment(\.unitColor) private var tint

    var body: some View {
        VStack(spacing: 8) {
            if state == .current {
                Text("Start")
                    .font(Theme.rounded(14, .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(tint.fill))
                    .offset(y: bob ? -4 : 0)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.8).repeatForever()) { bob = true }
                    }
            }
            Button(action: action) { circle }
                .buttonStyle(NodeStyle())
            Text(lesson.title)
                .font(Theme.rounded(14, state == .current ? .semibold : .regular))
                .foregroundStyle(state == .locked ? Theme.inkSoft : Theme.ink)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(lesson.title)
    }

    @ViewBuilder
    private var circle: some View {
        switch state {
        case .current:
            MiniBoard(moves: preview)
                .frame(width: 92, height: 92)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                .padding(4)
                .background(Circle().fill(tint.fill))
        case .done:
            Text(lesson.pieceKind.solidGlyph)
                .font(.system(size: 52))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Circle().fill(tint.fill))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(tint.fill)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(.white))
                        .overlay(Circle().strokeBorder(tint.fill, lineWidth: 2))
                }
        case .locked:
            Text(lesson.pieceKind.outlineGlyph)
                .font(.system(size: 48))
                .foregroundStyle(Theme.lockedLip)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Theme.card))
                .overlay(Circle().strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
        }
    }

    private struct NodeStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1)
        }
    }
}

/// A tiny board that keeps replaying a line, used inside the current lesson's circle.
struct MiniBoard: View {
    let moves: [String]
    @State private var position = Position.start

    var body: some View {
        BoardView(position: position, showCoordinates: false)
            .allowsHitTesting(false)
            .task {
                while !Task.isCancelled {
                    position = .start
                    try? await Task.sleep(for: .milliseconds(700))
                    for san in moves {
                        guard !Task.isCancelled, let next = position.applying(san: san) else { break }
                        position = next
                        try? await Task.sleep(for: .milliseconds(650))
                    }
                    try? await Task.sleep(for: .seconds(2.5))
                }
            }
    }
}

struct LessonSheet: View {
    let lesson: Lesson
    let number: Int
    let unlocked: Bool
    let completed: Bool
    let onStart: () -> Void
    private let curriculum = Curriculum.shared

    private var tint: UnitColor { UnitColor(lesson: lesson) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Unit \(curriculum.unit(of: lesson)?.number ?? 1) · Lesson \(number) of \(curriculum.unit(of: lesson)?.lessons.count ?? 1)")
                .font(Theme.rounded(14, .heavy))
                .textCase(.uppercase)
                .foregroundStyle(Theme.inkSoft)
            Text(lesson.title)
                .font(Theme.rounded(26, .black))
                .foregroundStyle(Theme.ink)
            if lesson.review {
                Text("A mixed quiz on all \(curriculum.openings(in: lesson).count) openings in this unit.")
                    .font(Theme.rounded(16, .medium))
                    .foregroundStyle(Theme.inkSoft)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(curriculum.openings(in: lesson)) { opening in
                        Text(opening.title)
                            .font(Theme.rounded(15, .bold))
                            .foregroundStyle(tint.lip)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(tint.soft))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
            if unlocked {
                Button(completed ? "Practice again" : "Start lesson", action: onStart)
                    .buttonStyle(ChunkyButtonStyle())
            } else {
                Label("Finish the lesson before this one to unlock it.", systemImage: "lock.fill")
                    .font(Theme.rounded(15, .bold))
                    .foregroundStyle(Theme.inkSoft)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.locked))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 12)
        .environment(\.unitColor, tint)
    }
}

struct StreakOffer: Identifiable {
    let id = UUID()
    let streak: Int
}

enum AppLinks {
    static let writeReview = URL(string: "https://apps.apple.com/app/id6832428099?action=write-review")!
}

struct SettingsSheet: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(AdsManager.self) private var ads
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            List {
                if account.canSignIn || account.isSignedIn { AccountSection() }
                #if DEBUG
                Section {
                    Button("Pretend a day has passed") {
                        progress.pretendADayPassed()
                        ReviewTracker.standard.pretendADayPassed()
                        dismiss()
                    }
                } header: {
                    Text("Testing (debug builds only)")
                } footer: {
                    Text("Do one lesson, pretend a day passed, then do another to see the streak grow. Skip two days to see it break.")
                }
                #endif
                Section {
                    Button("Reset all progress", role: .destructive) { confirmReset = true }
                } header: {
                    Text("Progress")
                } footer: {
                    Text(account.isSignedIn ? "" : "Your progress is saved on this device only.")
                }
                Section {
                    Button {
                        openURL(AppLinks.writeReview)
                    } label: {
                        Label("Rate Chess Openings", systemImage: "star")
                    }
                } footer: {
                    Text("Enjoying the app? A rating on the App Store helps others find it.")
                }
                if ads.privacyOptionsRequired {
                    Section {
                        Button("Privacy choices") { ads.showPrivacyOptions() }
                    } footer: {
                        Text("Change how ads use your data.")
                    }
                }
                Section("About") {
                    Text("Opening names and moves come from the Lichess open database of chess openings (public domain).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Reset all progress?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) {
                    progress.reset()
                    dismiss()
                }
            }
        }
    }
}

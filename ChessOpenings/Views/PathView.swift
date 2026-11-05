import SwiftUI

struct PathView: View {
    @Environment(ProgressStore.self) private var progress
    private let curriculum = Curriculum.shared
    @State private var picked: Lesson?
    @State private var startNext: Lesson?
    @State private var playing: Lesson?
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 26) {
                    unitBanner
                    VStack(spacing: 18) {
                        ForEach(Array(curriculum.unit.lessons.enumerated()), id: \.element.id) { index, lesson in
                            LessonNode(lesson: lesson, state: state(of: lesson), isReview: lesson.review) {
                                Haptics.tap()
                                picked = lesson
                            }
                            .offset(x: xOffset(index))
                        }
                    }
                    .padding(.vertical, 10)
                    comingSoon
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 18)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $picked, onDismiss: {
            if let lesson = startNext {
                startNext = nil
                playing = lesson
            }
        }) { lesson in
            LessonSheet(lesson: lesson, number: (curriculum.unit.lessons.firstIndex(of: lesson) ?? 0) + 1,
                        unlocked: progress.isUnlocked(lesson, in: curriculum.unit),
                        completed: progress.timesCompleted(lesson) > 0) {
                startNext = lesson
                picked = nil
            }
            .presentationDetents([.height(300)])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $playing) { lesson in
            LessonView(lesson: lesson, alreadyCompleted: progress.timesCompleted(lesson) > 0)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
                .presentationDetents([.medium])
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Text(progress.rank.glyph).font(.system(size: 22)).foregroundStyle(Theme.purple)
                Text(progress.rank.title).font(Theme.rounded(17, .heavy)).foregroundStyle(Theme.purple)
            }
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(progress.practicedToday ? Theme.flame : Theme.lockedLip)
                Text("\(progress.streak)")
                    .foregroundStyle(progress.practicedToday ? Theme.flame : Theme.inkSoft)
            }
            .accessibilityLabel("\(progress.streak) day streak")
            HStack(spacing: 4) {
                Image(systemName: "star.fill").foregroundStyle(Theme.gold)
                Text("\(progress.xp)").foregroundStyle(Theme.goldLip)
            }
            .accessibilityLabel("\(progress.xp) XP")
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill").foregroundStyle(Theme.lockedLip)
            }
            .accessibilityLabel("Settings")
        }
        .font(Theme.rounded(18, .heavy))
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Theme.card.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 2) }
    }

    private var unitBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Unit \(curriculum.unit.number)")
                .font(Theme.rounded(14, .heavy))
                .textCase(.uppercase)
                .foregroundStyle(.white.opacity(0.85))
            Text(curriculum.unit.title)
                .font(Theme.rounded(26, .black))
                .foregroundStyle(.white)
            Text(curriculum.unit.subtitle)
                .font(Theme.rounded(15, .medium))
                .foregroundStyle(.white.opacity(0.9))
            HStack(spacing: 6) {
                Image(systemName: "book.closed.fill")
                Text("\(progress.openingsLearned(in: curriculum))/\(curriculum.openings.count) openings learned")
            }
            .font(Theme.rounded(14, .bold))
            .foregroundStyle(.white)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.blue))
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.blueLip).offset(y: 5))
    }

    private var comingSoon: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.fill").font(.system(size: 22)).foregroundStyle(Theme.lockedLip)
            Text("Next up: the Sicilian")
                .font(Theme.rounded(18, .heavy))
                .foregroundStyle(Theme.inkSoft)
            Text("French & Caro-Kann, Queen's Gambit, London & Indian systems and gambits follow.")
                .font(Theme.rounded(14, .medium))
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
    }

    private func state(of lesson: Lesson) -> LessonNode.NodeState {
        if progress.timesCompleted(lesson) > 0 { return .done }
        if progress.isUnlocked(lesson, in: curriculum.unit) { return .current }
        return .locked
    }

    private func xOffset(_ index: Int) -> CGFloat {
        CGFloat(sin(Double(index) * .pi / 2.5)) * 80
    }
}

struct LessonNode: View {
    enum NodeState { case done, current, locked }

    let lesson: Lesson
    let state: NodeState
    let isReview: Bool
    let action: () -> Void
    @State private var bob = false

    var body: some View {
        VStack(spacing: 8) {
            if state == .current {
                Text("Start")
                    .font(Theme.rounded(15, .heavy))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.green)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.white))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 2))
                    .offset(y: bob ? -5 : 0)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.8).repeatForever()) { bob = true }
                    }
            }
            Button(action: action) {
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundStyle(state == .locked ? Theme.lockedLip : .white)
                    .frame(width: 78, height: 70)
            }
            .buttonStyle(NodeStyle(fill: fill, lip: lip))
            .overlay {
                if state == .current {
                    Ellipse().strokeBorder(Theme.locked, lineWidth: 8).frame(width: 104, height: 98).offset(y: 2)
                        .allowsHitTesting(false)
                }
            }
            Text(lesson.title)
                .font(Theme.rounded(14, .bold))
                .foregroundStyle(state == .locked ? Theme.inkSoft.opacity(0.7) : Theme.ink)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(lesson.title)
    }

    private var icon: String {
        switch state {
        case .done: return isReview ? "trophy.fill" : "checkmark"
        case .current: return isReview ? "trophy.fill" : "star.fill"
        case .locked: return isReview ? "trophy.fill" : "lock.fill"
        }
    }

    private var fill: Color {
        switch state {
        case .done: return Theme.gold
        case .current: return Theme.green
        case .locked: return Theme.locked
        }
    }

    private var lip: Color {
        switch state {
        case .done: return Theme.goldLip
        case .current: return Theme.greenLip
        case .locked: return Theme.lockedLip
        }
    }

    private struct NodeStyle: ButtonStyle {
        let fill: Color, lip: Color

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(Ellipse().fill(fill))
                .background(Ellipse().fill(lip).offset(y: configuration.isPressed ? 0 : 7))
                .offset(y: configuration.isPressed ? 7 : 0)
                .padding(.bottom, 7)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Lesson \(number) of \(curriculum.unit.lessons.count)")
                .font(Theme.rounded(14, .heavy))
                .textCase(.uppercase)
                .foregroundStyle(Theme.inkSoft)
            Text(lesson.title)
                .font(Theme.rounded(26, .black))
                .foregroundStyle(Theme.ink)
            if lesson.review {
                Text("A mixed quiz on all \(curriculum.openings.count) openings in this unit.")
                    .font(Theme.rounded(16, .medium))
                    .foregroundStyle(Theme.inkSoft)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(curriculum.openings(in: lesson)) { opening in
                        Text(opening.title)
                            .font(Theme.rounded(15, .bold))
                            .foregroundStyle(Theme.blueLip)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Theme.blue.opacity(0.1)))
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
    }
}

struct SettingsSheet: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Pretend a day has passed") {
                        progress.pretendADayPassed()
                        dismiss()
                    }
                    Button("Reset all progress", role: .destructive) { confirmReset = true }
                } header: {
                    Text("Prototype controls")
                } footer: {
                    Text("Do one lesson, pretend a day passed, then do another to see the streak grow. Skip two days to see it break.")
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

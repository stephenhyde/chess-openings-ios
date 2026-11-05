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
                VStack(alignment: .leading, spacing: 18) {
                    unitCard
                    timeline
                    comingSoon
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            if let next = progress.currentLesson(in: curriculum.unit) {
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
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $picked, onDismiss: {
            if let lesson = startNext {
                startNext = nil
                playing = lesson
            }
        }) { lesson in
            LessonSheet(lesson: lesson, number: number(of: lesson),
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

    private var unitCard: some View {
        let learned = progress.openingsLearned(in: curriculum)
        let total = curriculum.openings.count
        return VStack(alignment: .leading, spacing: 6) {
            Text("Unit \(curriculum.unit.number) · \(learned) of \(total) learned")
                .font(Theme.rounded(14, .medium))
                .foregroundStyle(Theme.inkSoft)
            Text(curriculum.unit.title)
                .font(Theme.rounded(26, .bold))
                .foregroundStyle(Theme.ink)
            Text(curriculum.unit.subtitle)
                .font(Theme.rounded(15, .regular))
                .foregroundStyle(Theme.inkSoft)
            ProgressBar(value: Double(learned) / Double(total))
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 1))
    }

    private var timeline: some View {
        VStack(spacing: 14) {
            ForEach(Array(curriculum.unit.lessons.enumerated()), id: \.element.id) { index, lesson in
                LessonNode(lesson: lesson, state: state(of: lesson)) {
                    Haptics.tap()
                    picked = lesson
                }
                .offset(x: CGFloat(sin(Double(index) * .pi / 2.5)) * 80)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var comingSoon: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Next up: the Sicilian", systemImage: "lock")
                .font(Theme.rounded(16, .semibold))
                .foregroundStyle(Theme.inkSoft)
            Text("French and Caro-Kann, Queen's Gambit, London and Indian systems, and gambits follow.")
                .font(Theme.rounded(14, .regular))
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
    }

    private func number(of lesson: Lesson) -> Int {
        (curriculum.unit.lessons.firstIndex(of: lesson) ?? 0) + 1
    }

    private func startTitle(_ lesson: Lesson) -> String {
        number(of: lesson) == 1 ? "Start lesson 1" : "Continue with lesson \(number(of: lesson))"
    }

    private func state(of lesson: Lesson) -> LessonNode.NodeState {
        if progress.timesCompleted(lesson) > 0 { return .done }
        if progress.isUnlocked(lesson, in: curriculum.unit) { return .current }
        return .locked
    }
}

struct LessonNode: View {
    enum NodeState { case done, current, locked }

    let lesson: Lesson
    let state: NodeState
    let action: () -> Void
    @State private var bob = false

    var body: some View {
        VStack(spacing: 8) {
            if state == .current {
                Text("Start")
                    .font(Theme.rounded(14, .semibold))
                    .foregroundStyle(Theme.blue)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.card))
                    .overlay(Capsule().strokeBorder(Theme.blue, lineWidth: 1.5))
                    .offset(y: bob ? -4 : 0)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.8).repeatForever()) { bob = true }
                    }
            }
            Button(action: action) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(foreground)
                    .frame(width: 72, height: 72)
                    .background(Circle().fill(fill))
                    .overlay(Circle().strokeBorder(border, lineWidth: state == .locked ? 1 : 0))
                    .padding(state == .current ? 7 : 0)
                    .overlay {
                        if state == .current { Circle().strokeBorder(Theme.blue.opacity(0.25), lineWidth: 5) }
                    }
            }
            .buttonStyle(NodeStyle())
            Text(lesson.title)
                .font(Theme.rounded(14, state == .current ? .semibold : .regular))
                .foregroundStyle(state == .locked ? Theme.inkSoft : Theme.ink)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(lesson.title)
    }

    private var icon: String {
        switch state {
        case .done: return lesson.review ? "trophy.fill" : "checkmark"
        case .current: return lesson.review ? "trophy.fill" : "play.fill"
        case .locked: return lesson.review ? "trophy" : "lock"
        }
    }

    private var fill: Color {
        switch state {
        case .done: return Theme.accentSoft
        case .current: return Theme.blue
        case .locked: return Theme.card
        }
    }

    private var foreground: Color {
        switch state {
        case .done: return Theme.blue
        case .current: return .white
        case .locked: return Theme.lockedLip
        }
    }

    private var border: Color { Theme.line }

    private struct NodeStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1)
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

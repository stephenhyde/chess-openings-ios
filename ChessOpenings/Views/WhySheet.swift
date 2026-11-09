import SwiftUI

/// The optional "Why?" walkthrough: steps through an opening's main line with a note, arrows and
/// highlighted squares at each stop, then each side's plan and other ways to reach the position.
/// Purely for reading: no XP, nothing to answer.
struct WhySheet: View {
    let opening: Opening
    @Environment(\.dismiss) private var dismiss
    @Environment(\.unitColor) private var tint
    @State private var index = 0
    @State private var position = Position.start
    @State private var lastMove: Move?
    @State private var shownPly = 0
    @State private var stepping = false

    private var steps: [WhyStep] { opening.steps ?? [] }
    private var walk: [String] { opening.walkMoves }
    private var step: WhyStep? { steps.indices.contains(index) ? steps[index] : nil }
    private var settled: Bool { !stepping && shownPly == step?.ply }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    BoardView(position: position, lastMove: lastMove,
                              arrows: settled ? step?.arrowSquares ?? [] : [],
                              highlights: settled ? step?.highlightSquares ?? [] : [])
                        .animation(.easeInOut(duration: 0.2), value: settled)
                    MoveChips(moves: walk, shown: shownPly, hideRest: false)
                    if let step { note(step) }
                    controls
                    if let plans = opening.plans { plansSection(plans) }
                    transpositionsSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(Theme.rounded(17, .bold))
                        .tint(tint.lip)
                }
            }
        }
        .task { await go(to: 0, animated: true) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label("Why it works", systemImage: "lightbulb.fill")
                    .font(Theme.rounded(13, .heavy))
                    .textCase(.uppercase)
                    .foregroundStyle(tint.lip)
                #if DEBUG
                if opening.whyDraft == true {
                    Text("Draft")
                        .font(Theme.rounded(11, .heavy))
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.goldLip)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.gold.opacity(0.2)))
                }
                #endif
            }
            Text(opening.title)
                .font(Theme.rounded(28, .black))
                .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ step: WhyStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("\((step.ply + 1) / 2).\(step.ply % 2 == 0 ? ".." : "")")
                    .foregroundStyle(Theme.inkSoft)
                Notation.styled(Notation.figurine(step.san), size: 17)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(index + 1) of \(steps.count)")
                    .font(Theme.rounded(13, .heavy))
                    .foregroundStyle(Theme.inkSoft)
            }
            .font(Theme.rounded(17, .bold))
            Text(step.note)
                .font(Theme.rounded(17, .medium))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(tint.soft))
        .id(index)
        .transition(.opacity)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                Task { await go(to: index - 1, animated: false) }
            } label: {
                Label("Back", systemImage: "chevron.left")
            }
            .buttonStyle(ChunkyButtonStyle(fill: Theme.locked, lip: Theme.lockedLip, text: Theme.ink))
            .disabled(index == 0)

            Button {
                Haptics.tap()
                if index + 1 < steps.count {
                    Task { await go(to: index + 1, animated: true) }
                } else {
                    dismiss()
                }
            } label: {
                if index + 1 < steps.count {
                    Label("Next", systemImage: "chevron.right").labelStyle(TrailingIcon())
                } else {
                    Text("Done")
                }
            }
            .buttonStyle(ChunkyButtonStyle())
        }
    }

    private func plansSection(_ plans: Plans) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("The plans")
            planRow(side: .white, text: plans.white)
            planRow(side: .black, text: plans.black)
        }
    }

    private func planRow(side: PieceColor, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(side == .white ? Color.white : Theme.ink)
                .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.5))
                .frame(width: 16, height: 16)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(side == .white ? "White" : "Black")
                    .font(Theme.rounded(15, .heavy))
                    .foregroundStyle(Theme.ink)
                Text(text)
                    .font(Theme.rounded(16, .medium))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 2))
    }

    @ViewBuilder
    private var transpositionsSection: some View {
        let all = opening.transpositions ?? []
        let same = all.filter(\.isSamePosition)
        let related = all.filter { !$0.isSamePosition }
        if !same.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Also reached by")
                Text("Different move order, same position.")
                    .font(Theme.rounded(14, .medium))
                    .foregroundStyle(Theme.inkSoft)
                ForEach(same, id: \.self) { lineRow($0) }
            }
        }
        if !related.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Related lines")
                ForEach(related, id: \.self) { lineRow($0) }
            }
        }
    }

    private func lineRow(_ t: Transposition) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let name = t.name, name != opening.lichessName {
                Text(name)
                    .font(Theme.rounded(15, .heavy))
                    .foregroundStyle(Theme.ink)
            }
            Notation.styled(Notation.line(t.moves), size: 15, weight: .semibold)
                .foregroundStyle(tint.lip)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(tint.soft))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(Theme.rounded(20, .black))
            .foregroundStyle(Theme.ink)
            .padding(.top, 6)
    }

    /// Moves the board to a step: forwards plays the moves one by one, backwards jumps.
    @MainActor
    private func go(to newIndex: Int, animated: Bool) async {
        guard steps.indices.contains(newIndex), !stepping else { return }
        stepping = true
        defer { stepping = false }
        let target = steps[newIndex].ply
        withAnimation(.easeInOut(duration: 0.2)) { index = newIndex }
        if !animated || target < shownPly {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { jump(to: target) }
            return
        }
        // Long stretches (routine moves) are skipped in a single jump, the last few are played.
        if target - shownPly > 3 {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { jump(to: target - 3) }
        }
        while shownPly < target {
            try? await Task.sleep(for: .milliseconds(shownPly == 0 ? 350 : 420))
            guard let move = position.resolve(walk[shownPly]) else { break }
            position.apply(move)
            lastMove = move
            shownPly += 1
            Haptics.move()
        }
    }

    private func jump(to ply: Int) {
        var p = Position.after(walk, count: max(0, ply - 1))
        var last: Move?
        if ply > 0, let move = p.resolve(walk[ply - 1]) {
            p.apply(move)
            last = move
        }
        position = p
        lastMove = last
        shownPly = ply
    }
}

/// Puts a label's icon after its title, for "Next ›".
private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon
        }
    }
}

/// The small "See why it works" chip on a correct-answer banner. Shows once per opening, ever.
enum WhyOffers {
    private static let key = "why.offered"

    static func shouldOffer(_ opening: Opening, defaults: UserDefaults = .standard) -> Bool {
        opening.hasWhy && !(defaults.stringArray(forKey: key) ?? []).contains(opening.id)
    }

    static func markOffered(_ opening: Opening, defaults: UserDefaults = .standard) {
        var seen = defaults.stringArray(forKey: key) ?? []
        guard !seen.contains(opening.id) else { return }
        seen.append(opening.id)
        defaults.set(seen, forKey: key)
    }
}

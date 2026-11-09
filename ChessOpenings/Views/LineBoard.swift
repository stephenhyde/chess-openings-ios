import SwiftUI

/// A board that plays a line of SAN moves by itself, with a replay button.
struct LineBoard: View {
    let moves: [String]
    /// Plies placed straight away before the animation starts.
    var instant = 0
    var stepDelay = 0.7
    var showReplay = true
    /// A move shown on top of the finished line: a previewed choice, or the revealed answer.
    /// Changing it takes the old move back before playing the new one; nil returns to the line's end.
    var extraMove: String? = nil
    var onPly: (Int) -> Void = { _ in }

    @State private var position = Position.start
    @State private var lastMove: Move?
    @State private var run = 0
    /// The position at the end of the line, and the move that reached it.
    @State private var base = Position.start
    @State private var baseLastMove: Move?
    @State private var lineDone = false
    /// The extra move currently on the board.
    @State private var shownExtra: String?
    @Environment(\.unitColor) private var tint

    var body: some View {
        VStack(spacing: 8) {
            BoardView(position: position, lastMove: lastMove)
            if showReplay {
                HStack {
                    Spacer()
                    Button {
                        Haptics.tap()
                        run += 1
                    } label: {
                        Label("Replay", systemImage: "arrow.counterclockwise")
                            .font(Theme.rounded(14, .heavy))
                            .foregroundStyle(tint.lip)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(tint.soft))
                    }
                }
            }
        }
        .task(id: run) { await play() }
        // `task(id:)` cancels the previous run, so rapid taps never stack animations.
        .task(id: extraMove) { await showExtra(extraMove) }
    }

    private func play() async {
        lineDone = false
        shownExtra = nil
        var p = Position.after(moves, count: instant)
        var last: Move?
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            position = p
            lastMove = nil
        }
        onPly(instant)
        try? await Task.sleep(for: .milliseconds(450))
        for (i, san) in moves.enumerated().dropFirst(instant) {
            guard !Task.isCancelled, let move = p.resolve(san) else { return }
            p.apply(move)
            last = move
            if extraMove != nil { continue }  // a choice was tapped: skip to the end of the line
            position = p
            lastMove = move
            onPly(i + 1)
            Haptics.move()
            if i + 1 < moves.count { try? await Task.sleep(for: .seconds(stepDelay)) }
        }
        guard !Task.isCancelled else { return }
        base = p
        baseLastMove = last
        position = p
        lastMove = last
        onPly(moves.count)
        lineDone = true
        await showExtra(extraMove)
    }

    /// Puts `san` on top of the finished line, taking back whatever extra move is showing first.
    private func showExtra(_ san: String?) async {
        while !lineDone {
            try? await Task.sleep(for: .milliseconds(40))
            if Task.isCancelled { return }
        }
        guard san != shownExtra else { return }
        if shownExtra != nil {
            position = base
            lastMove = baseLastMove
            shownExtra = nil
            guard san != nil else { return }
            // Let the take-back land before the next move starts.
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
        }
        guard let san, let move = base.resolve(san) else { return }
        position = base.applying(move)
        lastMove = move
        shownExtra = san
        Haptics.move()
    }
}

/// The moves of a line as little chips, with "?" for the ones still to come.
struct MoveChips: View {
    let moves: [String]
    let shown: Int
    var hideRest = false
    @Environment(\.unitColor) private var tint

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(moves.enumerated()), id: \.offset) { i, san in
                HStack(spacing: 3) {
                    if i % 2 == 0 {
                        Text("\(i / 2 + 1).").foregroundStyle(Theme.inkSoft)
                    }
                    Notation.styled(i < shown || !hideRest ? Notation.figurine(san) : "?", size: 15)
                        .foregroundStyle(i < shown ? Theme.ink : Theme.inkSoft.opacity(0.5))
                }
                .font(Theme.rounded(15, .bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Capsule().fill(i < shown ? Color.white : Theme.locked.opacity(0.6)))
                .overlay(Capsule().strokeBorder(i == shown - 1 ? tint.fill : Theme.line, lineWidth: 1.5))
                .animation(.spring(response: 0.3), value: shown)
            }
        }
    }
}

/// Wraps children onto new lines like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (indices: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let added = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if added > width, !current.indices.isEmpty {
                rows.append(current)
                current = ([index], size.width, size.height)
            } else {
                current = (current.indices + [index], added, max(current.height, size.height))
            }
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

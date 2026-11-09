import SwiftUI

/// Prompt shown at the top of every quiz screen.
struct QuestionHeader: View {
    let tag: String
    let icon: String
    let color: Color
    let title: String
    var subtitle: String? = nil
    var isRetry = false
    @Environment(\.unitColor) private var tint

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: isRetry ? "arrow.triangle.2.circlepath" : icon)
                Text(isRetry ? "Mistake review" : tag)
            }
            .font(Theme.rounded(13, .heavy))
            .textCase(.uppercase)
            .foregroundStyle(isRetry ? tint.lip : color)
            Text(title)
                .font(Theme.rounded(24, .heavy))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle)
                    .font(Theme.rounded(15, .medium))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Learn card

struct LearnCardView: View {
    let opening: Opening
    /// A replay of a finished lesson: the card is a refresher rather than a new opening.
    var isRefresher = false
    let onDone: () -> Void
    @State private var shown = 0
    @State private var showWhy = false
    @Environment(\.unitColor) private var tint

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(isRefresher ? "Refresher" : "New opening")
                        .font(Theme.rounded(13, .heavy))
                        .textCase(.uppercase)
                        .foregroundStyle(tint.lip)
                    Text(opening.eco)
                        .font(Theme.rounded(12, .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(tint.lip))
                    Spacer()
                    if opening.hasWhy {
                        Button {
                            Haptics.tap()
                            showWhy = true
                        } label: {
                            Label("Why?", systemImage: "lightbulb.fill")
                                .font(Theme.rounded(14, .heavy))
                                .foregroundStyle(tint.lip)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(tint.soft))
                        }
                        .accessibilityLabel("Why does \(opening.title) work?")
                    }
                }
                Text(opening.title)
                    .font(Theme.rounded(30, .black))
                    .foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            LineBoard(moves: opening.moves, stepDelay: 0.8) { shown = $0 }

            MoveChips(moves: opening.moves, shown: shown, hideRest: true)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lightbulb.fill")
                    .foregroundStyle(Theme.gold)
                    .font(.system(size: 20))
                Text(opening.idea)
                    .font(Theme.rounded(16, .medium))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 2))

            Spacer(minLength: 0)

            Button("Got it") {
                Haptics.tap()
                onDone()
            }
            .buttonStyle(ChunkyButtonStyle())
        }
        .sheet(isPresented: $showWhy) {
            WhySheet(opening: opening)
                .environment(\.unitColor, tint)
        }
    }
}

// MARK: - Name it

struct NameItView: View {
    let question: Question
    let options: [String]
    let answered: Bool
    let onAnswer: (Bool, String) -> Void
    @State private var choice: String?
    @Environment(\.unitColor) private var tint

    var body: some View {
        VStack(spacing: 14) {
            QuestionHeader(tag: "Name it", icon: "eye.fill", color: tint.fill,
                           title: "Which opening is this?", isRetry: question.isRetry)
            LineBoard(moves: question.opening.moves, stepDelay: 0.6)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(options, id: \.self) { option in
                    ChoiceTile(label: option, look: look(option), size: 16) {
                        Haptics.tap()
                        choice = option
                    }
                }
            }
            Spacer(minLength: 0)
            Button("Check") {
                onAnswer(choice == question.opening.title, question.opening.title)
            }
            .buttonStyle(ChunkyButtonStyle())
            .disabled(choice == nil)
        }
        .allowsHitTesting(!answered)
    }

    private func look(_ option: String) -> ChoiceTile.Look {
        guard answered else { return option == choice ? .selected : .idle }
        if option == question.opening.title { return .right }
        return option == choice ? .wrong : .faded
    }
}

// MARK: - Next move

struct NextMoveView: View {
    let question: Question
    let ply: Int
    let options: [String]
    let answered: Bool
    let onAnswer: (Bool, String) -> Void
    @State private var choice: String?
    @State private var reveal: String?

    private var answer: String { question.opening.moves[ply] }
    private var side: String { ply % 2 == 0 ? "White" : "Black" }

    var body: some View {
        VStack(spacing: 14) {
            QuestionHeader(tag: "Next move", icon: "arrow.right.circle.fill", color: Theme.green,
                           title: "\(question.opening.title): \(side)'s \(Notation.ordinal(ply / 2 + 1)) move?",
                           isRetry: question.isRetry)
            LineBoard(moves: Array(question.opening.moves.prefix(ply)),
                      instant: max(0, ply - 4), stepDelay: 0.45, showReplay: false, extraMove: reveal ?? choice)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(options, id: \.self) { option in
                    ChoiceTile(label: Notation.figurine(option), look: look(option), size: 24) {
                        // Tapping a choice previews it on the board; tapping it again takes it back.
                        Haptics.tap()
                        choice = choice == option ? nil : option
                    }
                }
            }
            Spacer(minLength: 0)
            Button("Check") {
                reveal = answer
                onAnswer(choice == answer, Notation.figurine(answer))
            }
            .buttonStyle(ChunkyButtonStyle())
            .disabled(choice == nil)
        }
        .allowsHitTesting(!answered)
    }

    private func look(_ option: String) -> ChoiceTile.Look {
        guard answered else { return option == choice ? .selected : .idle }
        if option == answer { return .right }
        return option == choice ? .wrong : .faded
    }
}

// MARK: - Play it

struct PlayItView: View {
    let question: Question
    let autoPlies: Int
    let answered: Bool
    let onAnswer: (Bool, String) -> Void

    @State private var position = Position.start
    @State private var ply = 0
    @State private var lastMove: Move?
    @State private var selected: Square?
    @State private var wrongSquare: Square?
    @State private var hint: Move?
    @State private var missesThisMove = 0
    @State private var hadMistake = false
    @State private var busy = true
    @State private var shake: CGFloat = 0
    @Environment(\.unitColor) private var tint

    private var moves: [String] { question.opening.moves }

    var body: some View {
        VStack(spacing: 14) {
            QuestionHeader(tag: "Play it", icon: "hand.tap.fill", color: tint.lip,
                           title: "Play the \(question.opening.title)",
                           subtitle: autoPlies > 0 ? "The first moves are set up. You finish the line." : "Make every move, for both sides.",
                           isRetry: question.isRetry)

            HStack(spacing: 8) {
                if ply < moves.count {
                    Circle()
                        .fill(position.sideToMove == .white ? Color.white : Theme.ink)
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1.5))
                        .frame(width: 14, height: 14)
                } else {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                }
                Text(ply < moves.count ? "\(position.sideToMove.name) to move" : "Line complete!")
                    .font(Theme.rounded(15, .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if hint != nil {
                    Text("Follow the arrow")
                        .font(Theme.rounded(14, .bold))
                        .foregroundStyle(Theme.greenLip)
                }
            }

            BoardView(position: position, lastMove: lastMove, selected: selected,
                      targets: selected.map { sq in position.legalMoves(from: sq).map(\.to) } ?? [],
                      hint: hint, wrongSquare: wrongSquare, onTap: tap)
                .modifier(Shake(animatableData: shake))

            MoveChips(moves: moves, shown: ply, hideRest: true)
            Spacer(minLength: 0)
        }
        .allowsHitTesting(!answered)
        .task { await setUp() }
    }

    private func setUp() async {
        try? await Task.sleep(for: .milliseconds(400))
        for san in moves.prefix(autoPlies) {
            guard let move = position.resolve(san) else { break }
            position.apply(move)
            lastMove = move
            ply += 1
            try? await Task.sleep(for: .milliseconds(380))
        }
        busy = false
    }

    private func tap(_ square: Square) {
        guard !busy, ply < moves.count else { return }
        if let from = selected {
            if square == from {
                selected = nil
                return
            }
            if position.board[square]?.color == position.sideToMove {
                Haptics.tap()
                selected = square
                return
            }
            guard let move = position.legalMoves(from: from).first(where: { $0.to == square }) else {
                selected = nil
                return
            }
            play(move)
        } else if position.board[square]?.color == position.sideToMove {
            Haptics.tap()
            selected = square
        }
    }

    private func play(_ move: Move) {
        selected = nil
        guard let expected = position.resolve(moves[ply]) else { return }
        if move.from == expected.from && move.to == expected.to {
            Haptics.move()
            position.apply(expected)
            lastMove = expected
            ply += 1
            hint = nil
            missesThisMove = 0
            if ply == moves.count {
                busy = true
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    onAnswer(!hadMistake, Notation.line(moves))
                }
            }
        } else {
            Haptics.error()
            hadMistake = true
            missesThisMove += 1
            busy = true
            let before = position
            position.apply(move)
            wrongSquare = move.to
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
            Task {
                try? await Task.sleep(for: .milliseconds(550))
                position = before
                wrongSquare = nil
                if missesThisMove >= 2 { withAnimation { hint = expected } }
                busy = false
            }
        }
    }
}

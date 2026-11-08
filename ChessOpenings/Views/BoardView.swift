import SwiftUI

struct BoardView: View {
    let position: Position
    var lastMove: Move? = nil
    var selected: Square? = nil
    var targets: [Square] = []
    var hint: Move? = nil
    var wrongSquare: Square? = nil
    var onTap: ((Square) -> Void)? = nil
    var showCoordinates = true
    /// Idea arrows drawn over the pieces (used by the "Why?" walkthrough).
    var arrows: [(from: Square, to: Square)] = []
    /// Squares tinted to draw the eye.
    var highlights: [Square] = []

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / 8
            ZStack(alignment: .topLeading) {
                ForEach(Square.all) { sq in
                    Rectangle()
                        .fill(fill(for: sq))
                        .frame(width: s, height: s)
                        .position(center(sq, s))
                }
                ForEach(highlights, id: \.self) { sq in
                    Circle()
                        .fill(Theme.gold.opacity(0.45))
                        .padding(s * 0.08)
                        .frame(width: s, height: s)
                        .position(center(sq, s))
                        .transition(.opacity)
                }
                if showCoordinates { coordinates(s) }

                ForEach(targets, id: \.self) { sq in
                    Group {
                        if position.board[sq] != nil {
                            Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: s * 0.08)
                        } else {
                            Circle().fill(Color.black.opacity(0.16)).padding(s * 0.34)
                        }
                    }
                    .frame(width: s, height: s)
                    .position(center(sq, s))
                }

                ForEach(pieces, id: \.piece.id) { item in
                    PieceView(piece: item.piece, size: s)
                        .scaleEffect(item.square == selected ? 1.12 : 1)
                        .position(center(item.square, s))
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }

                ForEach(Array(arrows.enumerated()), id: \.offset) { _, arrow in
                    HintArrow(from: center(arrow.from, s), to: center(arrow.to, s), width: s * 0.14,
                              color: Theme.goldLip.opacity(0.9))
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                if let hint {
                    HintArrow(from: center(hint.from, s), to: center(hint.to, s), width: s * 0.16)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .animation(.spring(response: 0.38, dampingFraction: 0.78), value: position)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: selected)
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { value in
                guard let onTap else { return }
                let file = Int(value.location.x / s), rank = 7 - Int(value.location.y / s)
                if (0..<8).contains(file), (0..<8).contains(rank) { onTap(Square(file: file, rank: rank)) }
            })
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.blueLip.opacity(0.35)).offset(y: 5))
    }

    private var pieces: [(square: Square, piece: Piece)] {
        position.board.map { ($0.key, $0.value) }.sorted { $0.piece.id < $1.piece.id }
    }

    private func center(_ sq: Square, _ s: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(sq.file) + 0.5) * s, y: (CGFloat(7 - sq.rank) + 0.5) * s)
    }

    private func fill(for sq: Square) -> Color {
        if sq == wrongSquare { return Theme.red.opacity(0.75) }
        if sq == selected { return Theme.boardHighlight }
        if let lastMove, sq == lastMove.from || sq == lastMove.to {
            return sq.isLight ? Color(hex: 0xFFF1B8) : Color(hex: 0xE3CC6E)
        }
        return sq.isLight ? Theme.boardLight : Theme.boardDark
    }

    private func coordinates(_ s: CGFloat) -> some View {
        ForEach(0..<8, id: \.self) { i in
            Text(String(UnicodeScalar(UInt8(97 + i))))
                .font(Theme.rounded(s * 0.17, .bold))
                .foregroundStyle(i % 2 == 0 ? Theme.boardLight : Theme.boardDark)
                .position(x: (CGFloat(i) + 0.86) * s, y: 7.84 * s)
            Text("\(8 - i)")
                .font(Theme.rounded(s * 0.17, .bold))
                .foregroundStyle(i % 2 == 0 ? Theme.boardDark : Theme.boardLight)
                .position(x: 0.12 * s, y: (CGFloat(i) + 0.16) * s)
        }
        .allowsHitTesting(false)
    }
}

struct PieceView: View {
    let piece: Piece
    let size: CGFloat

    var body: some View {
        ZStack {
            if piece.color == .white {
                Text(piece.kind.solidGlyph).foregroundStyle(.white)
                Text(piece.kind.outlineGlyph).foregroundStyle(Theme.ink)
            } else {
                Text(piece.kind.solidGlyph).foregroundStyle(Theme.ink)
            }
        }
        .font(.system(size: size * 0.82))
        .shadow(color: .black.opacity(0.18), radius: 0, x: 0, y: size * 0.03)
        .frame(width: size, height: size)
    }
}

private struct HintArrow: View {
    let from: CGPoint, to: CGPoint, width: CGFloat
    var color: Color = Theme.green.opacity(0.85)

    var body: some View {
        let angle = atan2(to.y - from.y, to.x - from.x)
        let head = width * 2.2
        let end = CGPoint(x: to.x - cos(angle) * head * 0.8, y: to.y - sin(angle) * head * 0.8)
        ZStack {
            Path { p in p.move(to: from); p.addLine(to: end) }
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
            Path { p in
                p.move(to: to)
                p.addLine(to: CGPoint(x: to.x - cos(angle - 0.5) * head, y: to.y - sin(angle - 0.5) * head))
                p.addLine(to: CGPoint(x: to.x - cos(angle + 0.5) * head, y: to.y - sin(angle + 0.5) * head))
                p.closeSubpath()
            }
            .fill(color)
        }
    }
}

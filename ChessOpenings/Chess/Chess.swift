import Foundation

enum PieceColor: Hashable {
    case white, black

    var opposite: PieceColor { self == .white ? .black : .white }
    var name: String { self == .white ? "White" : "Black" }
}

enum PieceKind: Character, Hashable {
    case king = "K", queen = "Q", rook = "R", bishop = "B", knight = "N", pawn = "P"

    /// Solid glyph, forced to text presentation so the pawn doesn't render as an emoji.
    var solidGlyph: String {
        let g: String
        switch self {
        case .king: g = "♚"
        case .queen: g = "♛"
        case .rook: g = "♜"
        case .bishop: g = "♝"
        case .knight: g = "♞"
        case .pawn: g = "♟"
        }
        return g + "\u{FE0E}"
    }

    var outlineGlyph: String {
        switch self {
        case .king: return "♔\u{FE0E}"
        case .queen: return "♕\u{FE0E}"
        case .rook: return "♖\u{FE0E}"
        case .bishop: return "♗\u{FE0E}"
        case .knight: return "♘\u{FE0E}"
        case .pawn: return "♙\u{FE0E}"
        }
    }
}

struct Square: Hashable, Identifiable {
    let file: Int
    let rank: Int

    init(file: Int, rank: Int) {
        self.file = file
        self.rank = rank
    }

    init?<S: StringProtocol>(_ name: S) {
        guard name.count == 2,
              let f = name.first?.asciiValue, let r = name.last?.asciiValue else { return nil }
        let file = Int(f) - 97, rank = Int(r) - 49
        guard (0..<8).contains(file), (0..<8).contains(rank) else { return nil }
        self.init(file: file, rank: rank)
    }

    var id: Int { rank * 8 + file }
    var name: String { String(UnicodeScalar(UInt8(97 + file))) + String(rank + 1) }
    var isLight: Bool { (file + rank) % 2 == 1 }

    static let all: [Square] = (0..<64).map { Square(file: $0 % 8, rank: $0 / 8) }
}

/// A piece keeps its id for the whole game so the board can animate it from square to square.
struct Piece: Hashable, Identifiable {
    let id: Int
    let color: PieceColor
    var kind: PieceKind
}

struct Move: Hashable {
    let from: Square
    let to: Square
    var promotion: PieceKind? = nil
}

struct Position: Hashable {
    var board: [Square: Piece]
    var sideToMove: PieceColor = .white
    var enPassant: Square? = nil
    var castling: Set<Character> = ["K", "Q", "k", "q"]

    static let start: Position = {
        var board: [Square: Piece] = [:]
        let back: [PieceKind] = [.rook, .knight, .bishop, .queen, .king, .bishop, .knight, .rook]
        var id = 0
        for (color, backRank, pawnRank) in [(PieceColor.white, 0, 1), (.black, 7, 6)] {
            for file in 0..<8 {
                board[Square(file: file, rank: backRank)] = Piece(id: id, color: color, kind: back[file]); id += 1
                board[Square(file: file, rank: pawnRank)] = Piece(id: id, color: color, kind: .pawn); id += 1
            }
        }
        return Position(board: board)
    }()

    // MARK: Move rules

    private func pathClear(_ from: Square, _ to: Square) -> Bool {
        let df = (to.file - from.file).signum(), dr = (to.rank - from.rank).signum()
        var f = from.file + df, r = from.rank + dr
        while f != to.file || r != to.rank {
            if board[Square(file: f, rank: r)] != nil { return false }
            f += df; r += dr
        }
        return true
    }

    /// Whether `piece` on `from` attacks `to`, ignoring what stands on `to`.
    private func attacks(_ piece: Piece, from: Square, to: Square) -> Bool {
        let dx = to.file - from.file, dy = to.rank - from.rank
        if dx == 0 && dy == 0 { return false }
        switch piece.kind {
        case .knight: return (abs(dx) == 1 && abs(dy) == 2) || (abs(dx) == 2 && abs(dy) == 1)
        case .king: return max(abs(dx), abs(dy)) == 1
        case .rook: return (dx == 0 || dy == 0) && pathClear(from, to)
        case .bishop: return abs(dx) == abs(dy) && pathClear(from, to)
        case .queen: return (dx == 0 || dy == 0 || abs(dx) == abs(dy)) && pathClear(from, to)
        case .pawn: return abs(dx) == 1 && dy == (piece.color == .white ? 1 : -1)
        }
    }

    private func canMove(_ piece: Piece, from: Square, to: Square) -> Bool {
        if let target = board[to], target.color == piece.color { return false }
        guard piece.kind == .pawn else { return attacks(piece, from: from, to: to) }
        let dir = piece.color == .white ? 1 : -1
        let dx = to.file - from.file, dy = to.rank - from.rank
        if dx == 0 {
            guard board[to] == nil else { return false }
            if dy == dir { return true }
            let startRank = piece.color == .white ? 1 : 6
            return dy == 2 * dir && from.rank == startRank
                && board[Square(file: from.file, rank: from.rank + dir)] == nil
        }
        return abs(dx) == 1 && dy == dir && (board[to] != nil || to == enPassant)
    }

    func isAttacked(_ square: Square, by color: PieceColor) -> Bool {
        board.contains { sq, piece in piece.color == color && attacks(piece, from: sq, to: square) }
    }

    func inCheck(_ color: PieceColor) -> Bool {
        guard let king = board.first(where: { $0.value.color == color && $0.value.kind == .king })?.key else { return false }
        return isAttacked(king, by: color.opposite)
    }

    func legalMoves(from: Square) -> [Move] {
        guard let piece = board[from], piece.color == sideToMove else { return [] }
        var moves: [Move] = []
        for to in Square.all where canMove(piece, from: from, to: to) {
            let lastRank = piece.color == .white ? 7 : 0
            let move = Move(from: from, to: to, promotion: piece.kind == .pawn && to.rank == lastRank ? .queen : nil)
            if !applying(move).inCheck(piece.color) { moves.append(move) }
        }
        if piece.kind == .king { moves += castlingMoves(from: from) }
        return moves
    }

    private func castlingMoves(from: Square) -> [Move] {
        let color = sideToMove
        let rank = color == .white ? 0 : 7
        guard from == Square(file: 4, rank: rank), !inCheck(color) else { return [] }
        var moves: [Move] = []
        let enemy = color.opposite
        let (kSide, qSide): (Character, Character) = color == .white ? ("K", "Q") : ("k", "q")
        if castling.contains(kSide),
           board[Square(file: 5, rank: rank)] == nil, board[Square(file: 6, rank: rank)] == nil,
           !isAttacked(Square(file: 5, rank: rank), by: enemy), !isAttacked(Square(file: 6, rank: rank), by: enemy) {
            moves.append(Move(from: from, to: Square(file: 6, rank: rank)))
        }
        if castling.contains(qSide),
           (1...3).allSatisfy({ board[Square(file: $0, rank: rank)] == nil }),
           !isAttacked(Square(file: 3, rank: rank), by: enemy), !isAttacked(Square(file: 2, rank: rank), by: enemy) {
            moves.append(Move(from: from, to: Square(file: 2, rank: rank)))
        }
        return moves
    }

    var allLegalMoves: [Move] {
        board.filter { $0.value.color == sideToMove }.keys.flatMap { legalMoves(from: $0) }
    }

    // MARK: Applying moves

    mutating func apply(_ move: Move) {
        guard var piece = board[move.from] else { return }
        if piece.kind == .pawn, move.to == enPassant, board[move.to] == nil {
            board[Square(file: move.to.file, rank: move.from.rank)] = nil
        }
        board[move.from] = nil
        if let promo = move.promotion { piece.kind = promo }
        board[move.to] = piece

        if piece.kind == .king, abs(move.to.file - move.from.file) == 2 {
            let rank = move.from.rank
            let (rookFrom, rookTo) = move.to.file == 6 ? (7, 5) : (0, 3)
            board[Square(file: rookTo, rank: rank)] = board[Square(file: rookFrom, rank: rank)]
            board[Square(file: rookFrom, rank: rank)] = nil
        }

        if piece.kind == .king {
            castling.subtract(piece.color == .white ? ["K", "Q"] : ["k", "q"])
        }
        let corners: [Square: Character] = [Square(file: 0, rank: 0): "Q", Square(file: 7, rank: 0): "K",
                                            Square(file: 0, rank: 7): "q", Square(file: 7, rank: 7): "k"]
        for sq in [move.from, move.to] { if let right = corners[sq] { castling.remove(right) } }

        enPassant = piece.kind == .pawn && abs(move.to.rank - move.from.rank) == 2
            ? Square(file: move.from.file, rank: (move.from.rank + move.to.rank) / 2) : nil
        sideToMove = sideToMove.opposite
    }

    func applying(_ move: Move) -> Position {
        var copy = self
        copy.apply(move)
        return copy
    }

    // MARK: SAN

    /// Turns a SAN move like "Nf3", "exd5", "O-O" or "e8=Q+" into a legal move, or nil if it isn't one.
    func resolve(_ san: String) -> Move? {
        var s = san.filter { !"+#!?".contains($0) }
        if s == "O-O" || s == "O-O-O" {
            let file = s == "O-O" ? 6 : 2
            let rank = sideToMove == .white ? 0 : 7
            return legalMoves(from: Square(file: 4, rank: rank)).first { $0.to.file == file && board[$0.from]?.kind == .king }
        }
        var promotion: PieceKind?
        if let eq = s.firstIndex(of: "=") {
            promotion = s[s.index(after: eq)...].first.flatMap { PieceKind(rawValue: $0) }
            s = String(s[..<eq])
        }
        let kind: PieceKind
        if let first = s.first, "KQRBN".contains(first), let k = PieceKind(rawValue: first) {
            kind = k
            s.removeFirst()
        } else {
            kind = .pawn
        }
        s.removeAll { $0 == "x" }
        guard s.count >= 2, let target = Square(s.suffix(2)) else { return nil }
        let hint = s.dropLast(2)

        let candidates = allLegalMoves.filter { move in
            guard move.to == target, board[move.from]?.kind == kind else { return false }
            return hint.allSatisfy { c in
                if let ascii = c.asciiValue, c.isLetter { return move.from.file == Int(ascii) - 97 }
                if let digit = c.wholeNumberValue { return move.from.rank == digit - 1 }
                return false
            }
        }
        guard candidates.count == 1, var move = candidates.first else { return nil }
        if let promotion, move.promotion != nil { move.promotion = promotion }
        return move
    }

    /// A short SAN for a legal move ("Nf3", "exd5", "O-O"), checked by resolving it back.
    func san(for move: Move) -> String? {
        guard let piece = board[move.from] else { return nil }
        var text: String
        if piece.kind == .king && abs(move.to.file - move.from.file) == 2 {
            text = move.to.file == 6 ? "O-O" : "O-O-O"
        } else if piece.kind == .pawn {
            let capture = move.from.file != move.to.file
            text = (capture ? String(move.from.name.prefix(1)) + "x" : "") + move.to.name
            if let promo = move.promotion { text += "=\(promo.rawValue)" }
        } else {
            text = String(piece.kind.rawValue) + (board[move.to] != nil ? "x" : "") + move.to.name
        }
        guard let back = resolve(text), back.from == move.from, back.to == move.to else { return nil }
        return text
    }

    func applying(san: String) -> Position? {
        resolve(san).map { applying($0) }
    }

    /// Position after the first `count` moves of a SAN line.
    static func after(_ moves: [String], count: Int? = nil) -> Position {
        var position = Position.start
        for san in moves.prefix(count ?? moves.count) {
            guard let next = position.applying(san: san) else { break }
            position = next
        }
        return position
    }
}

enum Notation {
    /// "Nf3" → "♞f3" for friendlier move labels.
    static func figurine(_ san: String) -> String {
        guard let first = san.first, "KQRBN".contains(first), let kind = PieceKind(rawValue: first) else { return san }
        return kind.solidGlyph + san.dropFirst()
    }

    /// "1. e4 e5 2. Nf3" style text for a line, starting at move one.
    static func line(_ moves: [String], figurines: Bool = true) -> String {
        moves.enumerated().map { i, san in
            let m = figurines ? figurine(san) : san
            return i % 2 == 0 ? "\(i / 2 + 1). \(m)" : m
        }.joined(separator: " ")
    }

    static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 10, n % 100) {
        case (_, 11...13): suffix = "th"
        case (1, _): suffix = "st"
        case (2, _): suffix = "nd"
        case (3, _): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }
}

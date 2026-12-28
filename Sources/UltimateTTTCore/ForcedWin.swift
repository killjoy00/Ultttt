import Foundation

/// Exhaustive search for a forced win by X. Used to make the daily puzzles, to
/// check them, and to choose O's defence, so all three always agree.
struct ForcedWin {
    private static let lines = UltimateGame.lines.map { $0.reduce(0) { $0 | 1 << $1 } }
    private static let hasLine: [Bool] = (0..<512).map { squares in
        lines.contains { squares & $0 == $0 }
    }

    private var x = SIMD16<UInt16>()
    private var o = SIMD16<UInt16>()
    private var xBoards = 0
    private var oBoards = 0
    private var closed = 0
    private var forced: Int?
    private var xToMove: Bool

    init(_ game: UltimateGame) {
        for board in 0..<9 {
            for cell in 0..<9 {
                switch game.cells[board][cell] {
                case .x: x[board] |= 1 << cell
                case .o: o[board] |= 1 << cell
                case nil: break
                }
            }
            switch game.boardResults[board] {
            case .won(.x): xBoards |= 1 << board; closed |= 1 << board
            case .won(.o): oBoards |= 1 << board; closed |= 1 << board
            case .drawn: closed |= 1 << board
            case .ongoing: break
            }
        }
        forced = game.forcedBoard
        xToMove = game.currentPlayer == .x
    }

    var xWon: Bool { Self.hasLine[xBoards] }
    var oWon: Bool { Self.hasLine[oBoards] }
    var isOver: Bool { xWon || oWon || closed == 511 }

    var legalMoves: [Move] {
        var moves: [Move] = []
        _ = firstMove { moves.append($0); return false }
        return moves
    }

    /// True if X, to move, wins within this many of its own moves whatever O does.
    func canForce(within moves: Int) -> Bool {
        guard moves > 0, canStillReachALine(taking: moves) else { return false }
        return firstMove { wins(playing: $0, within: moves) } != nil
    }

    /// True if this X move still forces the win in time, counting this move.
    func wins(playing move: Move, within moves: Int) -> Bool {
        let next = playing(move)
        if next.xWon { return true }
        guard moves > 1, !next.isOver else { return false }
        return next.firstMove { !next.playing($0).canForce(within: moves - 1) } == nil
    }

    func playing(_ move: Move) -> ForcedWin {
        var next = self
        let board = move.board, bit = UInt16(1) << UInt16(move.cell)
        if xToMove {
            next.x[board] |= bit
            if Self.hasLine[Int(next.x[board])] { next.xBoards |= 1 << board; next.closed |= 1 << board }
        } else {
            next.o[board] |= bit
            if Self.hasLine[Int(next.o[board])] { next.oBoards |= 1 << board; next.closed |= 1 << board }
        }
        if next.x[board] | next.o[board] == 511 { next.closed |= 1 << board }
        next.forced = move.cell
        next.xToMove.toggle()
        return next
    }

    /// Stops at the first legal move that matches, in board then square order.
    private func firstMove(where matches: (Move) -> Bool) -> Move? {
        guard !isOver else { return nil }
        let open: Int
        if let forced, closed >> forced & 1 == 0 { open = 1 << forced } else { open = 511 & ~closed }
        for board in 0..<9 where open >> board & 1 == 1 {
            let taken = x[board] | o[board]
            for cell in 0..<9 where taken >> UInt16(cell) & 1 == 0 {
                let move = Move(board: board, cell: cell)
                if matches(move) { return move }
            }
        }
        return nil
    }

    /// Each move takes at most one small board, which rules out most positions.
    private func canStillReachALine(taking moves: Int) -> Bool {
        let lost = closed & ~xBoards
        return Self.lines.contains { $0 & lost == 0 && ($0 & ~xBoards).nonzeroBitCount <= moves }
    }
}

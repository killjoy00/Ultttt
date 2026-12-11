import Foundation

/// The outcome of a hypothetical legal move. No session or history is mutated.
public enum MoveDestination: Equatable, Sendable {
    case forced(Int)
    case freeChoice([Int])
    case finished(GameResult)
}

public extension UltimateGame {
    func destination(after move: Move) -> MoveDestination? {
        var next = self
        guard next.play(move) else { return nil }
        if next.result.isFinished { return .finished(next.result) }
        if let forced = next.forcedBoard { return .forced(forced) }
        return .freeChoice(next.legalBoards)
    }

    /// Macro-board line, distinct from the winning squares inside a mini-board.
    var macroWinningLine: [Int]? {
        let owners: [Mark?] = boardResults.map {
            if case .won(let mark) = $0 { return mark }
            return nil
        }
        return Self.winningLine(in: owners)
    }

    /// First actual forced-to-free transition in a replay, not an AI guess.
    var firstReleasedTurn: Int? {
        var replay = UltimateGame()
        for (index, move) in moves.enumerated() {
            let wasForced = replay.forcedBoard != nil
            guard replay.play(move) else { return nil }
            if wasForced && replay.forcedBoard == nil && !replay.result.isFinished {
                return index + 1
            }
        }
        return nil
    }
}

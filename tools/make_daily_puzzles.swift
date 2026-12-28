// Makes Sources/UltimateTTTCore/DailyPuzzleList.swift. Same seed, same list.
//   swiftc -O -wmo -parse-as-library Sources/UltimateTTTCore/*.swift tools/make_daily_puzzles.swift -o /tmp/puzzles
//   /tmp/puzzles 104 > /tmp/list.swift && mv /tmp/list.swift Sources/UltimateTTTCore/DailyPuzzleList.swift
//
// Changing the seed, the order or the length changes which puzzle people see on
// a given day, so add new puzzles at the end once a version is public.
import Foundation

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// How long the quickest win is, and whether it starts by taking a small board.
private struct Kind: Hashable {
    let winIn: Int
    let takesBoard: Bool
}

@main
private struct MakeDailyPuzzles {
    /// In a new order every week, so the day never gives anything away.
    static let week = [
        Kind(winIn: 2, takesBoard: false), Kind(winIn: 2, takesBoard: false), Kind(winIn: 2, takesBoard: true),
        Kind(winIn: 3, takesBoard: false), Kind(winIn: 3, takesBoard: false), Kind(winIn: 3, takesBoard: false),
        Kind(winIn: 3, takesBoard: true)
    ]

    static func main() {
        let weeks = Int(CommandLine.arguments.dropFirst().first ?? "") ?? 104
        var random = SeededGenerator(state: 20_261_228)
        let days = (0..<weeks).flatMap { _ in week.shuffled(using: &random) }
        let wanted = Dictionary(grouping: days) { $0 }.mapValues(\.count)
        var found: [Kind: [String]] = [:]
        while wanted.contains(where: { found[$0.key, default: []].count < $0.value }) {
            // At most one puzzle from a game, so no two look alike.
            if let (kind, digits) = puzzle(from: &random, needing: { found[$0, default: []].count < wanted[$0, default: 0] }) {
                found[kind, default: []].append(digits)
            }
        }
        print("/// Made by tools/make_daily_puzzles.swift, one line a day. Do not reorder.\n/// The first digit is the fewest moves to win; then a board and a square per move.")
        print("enum DailyPuzzleList {\n    static let games = text.split(separator: \"\\n\")\n\n    private static let text = \"\"\"")
        for kind in days { print("        \(kind.winIn)" + found[kind]!.removeFirst()) }
        print("        \"\"\"\n}")
    }

    /// Plays one believable game and looks for a good position in it.
    private static func puzzle(
        from random: inout SeededGenerator, needing isNeeded: (Kind) -> Bool
    ) -> (Kind, String)? {
        var game = UltimateGame()
        while !game.result.isFinished {
            if game.currentPlayer == .x, (20...44).contains(game.moves.count),
               let kind = goodKind(of: game), isNeeded(kind) {
                return (kind, game.moves.map { "\($0.board)\($0.cell)" }.joined())
            }
            game.play(believableMove(in: game, using: &random))
        }
        return nil
    }

    private static func goodKind(of game: UltimateGame) -> Kind? {
        let position = ForcedWin(game)
        let legal = position.legalMoves
        guard legal.count >= 7, let winIn = (1...3).first(where: { position.canForce(within: $0) }), winIn > 1
        else { return nil }
        let right = legal.filter { position.wins(playing: $0, within: winIn) }
        // O must have a real choice, or the puzzle plays itself.
        guard right.count == 1, position.playing(right[0]).legalMoves.count >= 3 else { return nil }
        // Taking a small board is what people try first, so there is always
        // one to take that isn't the quickest win.
        let boards = game.boardResults
        func takesBoard(_ move: Move) -> Bool {
            var next = game
            next.play(move)
            return next.boardResults != boards
        }
        guard legal.contains(where: { $0 != right[0] && takesBoard($0) }) else { return nil }
        return Kind(winIn: winIn, takesBoard: takesBoard(right[0]))
    }

    /// Usually takes or blocks a small board, otherwise plays anywhere.
    private static func believableMove(in game: UltimateGame, using random: inout SeededGenerator) -> Move {
        let legal = game.legalMoves
        if Double.random(in: 0..<1, using: &random) < 0.75 {
            for mark in [game.currentPlayer, game.currentPlayer.opponent] {
                let completing = legal.filter { move in
                    var cells = game.cells[move.board]
                    cells[move.cell] = mark
                    return UltimateGame.winningLine(in: cells) != nil
                }
                if let move = completing.randomElement(using: &random) { return move }
            }
        }
        return legal.randomElement(using: &random)!
    }
}

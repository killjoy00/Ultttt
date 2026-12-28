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

@main
private struct MakeDailyPuzzles {
    static func main() {
        let weeks = Int(CommandLine.arguments.dropFirst().first ?? "") ?? 104
        var random = SeededGenerator(state: 20_261_228)
        var found: [Int: [String]] = [2: [], 3: []]
        let wanted = [2: weeks * 5, 3: weeks * 2]
        while wanted.contains(where: { found[$0.key]!.count < $0.value }) {
            // At most one puzzle from a game, so no two look alike.
            if let (winIn, digits) = puzzle(from: &random, needing: { found[$0]!.count < wanted[$0]! }) {
                found[winIn]!.append(digits)
            }
        }
        print("/// Made by tools/make_daily_puzzles.swift. Five two-move wins, then two\n/// three-move wins, for each week. Do not reorder.")
        print("enum DailyPuzzleList {\n    static let games = text.split(separator: \"\\n\")\n\n    private static let text = \"\"\"")
        for week in 0..<weeks {
            found[2]![(week * 5)..<(week * 5 + 5)].forEach { print("        " + $0) }
            found[3]![(week * 2)..<(week * 2 + 2)].forEach { print("        " + $0) }
        }
        print("        \"\"\"\n}")
    }

    /// Plays one believable game and looks for a good position in it.
    private static func puzzle(
        from random: inout SeededGenerator, needing isNeeded: (Int) -> Bool
    ) -> (Int, String)? {
        var game = UltimateGame()
        while !game.result.isFinished {
            if game.currentPlayer == .x, (20...44).contains(game.moves.count) {
                for winIn in 2...3 where isNeeded(winIn) && isGood(game, winIn: winIn) {
                    return (winIn, game.moves.map { "\($0.board)\($0.cell)" }.joined())
                }
            }
            game.play(believableMove(in: game, using: &random))
        }
        return nil
    }

    private static func isGood(_ game: UltimateGame, winIn: Int) -> Bool {
        let position = ForcedWin(game)
        let legal = position.legalMoves
        guard legal.count >= 7, !position.canForce(within: winIn - 1) else { return false }
        let right = legal.filter { position.wins(playing: $0, within: winIn) }
        guard right.count == 1 else { return false }
        // O must have a real choice, or the puzzle plays itself.
        guard position.playing(right[0]).legalMoves.count >= 3 else { return false }
        // Taking a small board is what people try first, so it should be on
        // offer and wrong.
        let boards = game.boardResults
        func takesBoard(_ move: Move) -> Bool {
            var next = game
            next.play(move)
            return next.boardResults != boards
        }
        return !takesBoard(right[0]) && legal.contains(where: takesBoard)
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

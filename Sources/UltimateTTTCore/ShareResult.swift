import Foundation

/// The one-line summary a player shares. It never names an
/// opponent: a Game Center alias is someone else's to share.
public enum ShareResult {
    public enum Mode: Equatable, Sendable {
        case computer(Difficulty)
        case passAndPlay
        case online(localMark: Mark)
    }

    /// The whole message: the line, then the link on its own line.
    public static func message(line: String, link: URL) -> String {
        "\(line)\n\(link.absoluteString)"
    }

    /// Never gives away the answer, or how many moves the quickest win takes.
    public static func line(for puzzle: DailyPuzzle, moves: Int) -> String {
        "I won daily puzzle #\(puzzle.number) in \(moves) moves. How many do you need?"
    }

    /// Nil until the game is finished. The link's preview shows the game's name.
    public static func line(for game: UltimateGame, mode: Mode) -> String? {
        let moves = "\(game.moves.count) moves"
        switch (game.result, mode) {
        case (.ongoing, _):
            return nil
        case (.won(.x), .computer(let difficulty)):
            return "I beat the \(difficulty.label) computer in \(moves). Can you?"
        case (.won(.o), .computer(let difficulty)):
            return "The \(difficulty.label) computer beat me in \(moves). Can you do better?"
        case (.drawn, .computer(let difficulty)):
            return "I drew with the \(difficulty.label) computer. Can you beat it?"
        case (.won(let mark), .passAndPlay):
            return "\(mark.symbol) beat \(mark.opponent.symbol) in \(moves). Who's next?"
        case (.won(let mark), .online(let local)):
            return mark == local
                ? "I won an online match in \(moves). Want to play me?"
                : "I lost an online match in \(moves). Think you can beat me too?"
        case (.drawn, .passAndPlay), (.drawn, .online):
            return "We drew after \(moves). Who can break the tie?"
        }
    }
}

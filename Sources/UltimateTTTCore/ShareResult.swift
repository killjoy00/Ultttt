import Foundation

/// The one-line summary that goes with a shared board. It never names an
/// opponent: a Game Center alias is someone else's to share.
public enum ShareResult {
    public enum Mode: Equatable, Sendable {
        case computer(Difficulty)
        case passAndPlay
        case online(localMark: Mark)
    }

    /// Goes with a picture of the starting position, so it never gives away the
    /// answer, or how many moves the quickest win takes.
    public static func line(for puzzle: DailyPuzzle, moves: Int, tries: Int, streak: Int) -> String {
        let onTry = tries == 1 ? "" : ", on try \(tries)"
        let run = streak > 1 ? " That's \(streak) days in a row." : ""
        return "I won daily puzzle #\(puzzle.number) in \(moves) moves\(onTry).\(run) How many do you need?"
    }

    /// Nil until the game is finished. The app passes the name the player knows
    /// the game by, which differs in the UK.
    public static func line(
        for game: UltimateGame, mode: Mode, title: String = "Ultimate Tic Tac Toe"
    ) -> String? {
        let moves = "\(game.moves.count) moves"
        switch (game.result, mode) {
        case (.ongoing, _):
            return nil
        case (.won(.x), .computer(let difficulty)):
            return "I beat the \(difficulty.label) computer at \(title) in \(moves). Can you?"
        case (.won(.o), .computer(let difficulty)):
            return "The \(difficulty.label) computer beat me at \(title) in \(moves). Can you do better?"
        case (.drawn, .computer(let difficulty)):
            return "I drew with the \(difficulty.label) computer at \(title). Can you beat it?"
        case (.won(let mark), .passAndPlay):
            return "\(mark.symbol) beat \(mark.opponent.symbol) at \(title) in \(moves). Who's next?"
        case (.won(let mark), .online(let local)):
            return mark == local
                ? "I won an online match of \(title) in \(moves). Want to play me?"
                : "I lost an online match of \(title) in \(moves). Think you can beat me too?"
        case (.drawn, .passAndPlay), (.drawn, .online):
            return "We drew at \(title) after \(moves). Who can break the tie?"
        }
    }
}

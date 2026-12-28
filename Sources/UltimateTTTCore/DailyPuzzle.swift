import Foundation

/// One position a day: X to move, with one first move that wins the quickest.
public struct DailyPuzzle: Equatable, Sendable {
    /// Days since the first puzzle, which is number 1.
    public let number: Int
    /// A legal game up to the point where the puzzle starts.
    public let start: UltimateGame
    /// The fewest X moves that win against the best defence.
    public let winIn: Int

    /// 28 December 2026.
    static let firstDay = DateComponents(year: 2026, month: 12, day: 28)

    /// The date on the player's own calendar decides the puzzle, so everyone
    /// gets the same one on the same date.
    public static func number(on date: Date, timeZone: TimeZone = .current) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let first = calendar.date(from: firstDay) else { return 1 }
        let days = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: date)).day ?? 0
        return days + 1
    }

    /// The list starts again when it runs out.
    public static func puzzle(number: Int) -> DailyPuzzle {
        let count = DailyPuzzleList.games.count
        let line = DailyPuzzleList.games[((number - 1) % count + count) % count]
        return DailyPuzzle(number: number, start: replay(line.dropFirst()), winIn: Int(line.prefix(1))!)
    }

    /// Each move is two digits: the board, then the square.
    static func replay(_ digits: Substring) -> UltimateGame {
        let values = digits.utf8.map { Int($0) - 48 }
        var game = UltimateGame()
        for index in stride(from: 0, to: values.count - 1, by: 2) {
            let played = game.play(Move(board: values[index], cell: values[index + 1]))
            assert(played, "The puzzle list contains an illegal move")
        }
        return game
    }
}

/// A player working on a puzzle: play on until someone wins, in as few moves as
/// possible. O always gives its best defence, the same one for everybody.
public struct PuzzleAttempt: Equatable, Sendable {
    public let puzzle: DailyPuzzle
    public private(set) var game: UltimateGame

    /// `moves` are the ones already played from the puzzle's start.
    public init(puzzle: DailyPuzzle, moves: [Move] = []) {
        self.puzzle = puzzle
        game = puzzle.start
        for move in moves { game.play(move) }
    }

    /// Both players' moves since the start.
    public var moves: [Move] { Array(game.moves.dropFirst(puzzle.start.moves.count)) }
    /// The player's own moves: the score, once the game is won.
    public var moveCount: Int { (moves.count + 1) / 2 }
    public var isWon: Bool { game.result == .won(.x) }
    public var isFinished: Bool { game.result.isFinished }
    public var isPlayersTurn: Bool { !isFinished && game.currentPlayer == .x }
    public var isBest: Bool { isWon && moveCount == puzzle.winIn }

    /// False if the move is not legal now. O's answer is a separate step.
    @discardableResult
    public mutating func play(_ move: Move) -> Bool {
        isPlayersTurn && game.play(move)
    }

    public mutating func playReply() {
        guard !isFinished, game.currentPlayer == .o else { return }
        game.play(bestReply())
    }

    /// The next move of the quickest win, while it is still on.
    public var solutionMove: Move? {
        guard isPlayersTurn else { return nil }
        let position = ForcedWin(game), left = puzzle.winIn - moveCount
        return position.legalMoves.first { position.wins(playing: $0, within: left) }
    }

    /// O wins if it can. If X has a quick win coming, O holds out as long as
    /// possible, then leaves X the fewest right answers. Otherwise it plays as
    /// the Hard computer does, which never varies.
    private func bestReply() -> Move {
        let position = ForcedWin(game), longestWin = 3
        let ranked = position.legalMoves.map { move -> (move: Move, xNeeds: Int, ways: Int) in
            let next = position.playing(move)
            if next.isOver { return (move, next.oWon ? .max : longestWin + 1, 0) }
            guard let needs = (1...longestWin).first(where: { next.canForce(within: $0) }) else {
                return (move, longestWin + 1, 0)
            }
            return (move, needs, next.legalMoves.filter { next.wins(playing: $0, within: needs) }.count)
        }
        let best = ranked.min { ($1.xNeeds, $0.ways) < ($0.xNeeds, $1.ways) }!
        if best.xNeeds == longestWin + 1,
           let choice = ComputerOpponent.chooseMove(in: game, difficulty: .hard),
           ranked.contains(where: { $0.move == choice && $0.xNeeds == best.xNeeds }) {
            return choice
        }
        return best.move
    }
}

/// The day's result and the streak. Stored on its own: puzzles never touch
/// saved games, statistics, achievements or online matches.
public struct PuzzleProgress: Codable, Equatable, Sendable {
    /// The first win ends the puzzle and is the day's score.
    public enum Ending: String, Codable, Sendable { case solved, revealed }

    /// The latest puzzle the player opened, and how it went.
    public private(set) var number: Int?
    private var restarts = 0
    private var moves: [Move] = []
    private var ending: Ending?

    public private(set) var solvedCount = 0
    public private(set) var bestStreak = 0
    private var streak = 0
    private var lastSolved: Int?

    public init() {}

    /// Alive until a whole day goes by without a solved puzzle.
    public func currentStreak(today: Int) -> Int {
        guard let lastSolved, lastSolved == today || lastSolved == today - 1 else { return 0 }
        return streak
    }

    /// Counts from 1.
    public func tries(on number: Int) -> Int { self.number == number ? restarts + 1 : 1 }
    public func moves(on number: Int) -> [Move] { self.number == number ? moves : [] }
    public func ending(on number: Int) -> Ending? { self.number == number ? ending : nil }

    /// Saved after every move, so leaving halfway neither loses the game nor
    /// hides a try.
    public mutating func record(_ attempt: PuzzleAttempt) {
        let number = attempt.puzzle.number
        guard open(number) else { return }
        moves = attempt.moves
        guard attempt.isWon else { return }
        ending = .solved
        solvedCount += 1
        streak = lastSolved == number - 1 ? streak + 1 : 1
        bestStreak = max(bestStreak, streak)
        lastSolved = number
    }

    public mutating func recordRestart(on number: Int) {
        guard open(number) else { return }
        restarts += 1
        moves = []
    }

    /// Seeing the solution first ends the puzzle without adding to the streak.
    public mutating func recordRevealed(_ number: Int) {
        guard open(number) else { return }
        ending = .revealed
        moves = []
    }

    /// False once the puzzle has ended, and for a day before the latest one,
    /// so turning the clock back cannot rewrite the streak.
    private mutating func open(_ number: Int) -> Bool {
        if let latest = self.number, number < latest { return false }
        if self.number != number {
            self.number = number
            restarts = 0
            moves = []
            ending = nil
        }
        return ending == nil
    }
}

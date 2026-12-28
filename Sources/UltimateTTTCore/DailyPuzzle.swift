import Foundation

/// One position a day: X to move, with a forced win and one right first move.
public struct DailyPuzzle: Equatable, Sendable {
    /// Days since the first puzzle, which is number 1.
    public let number: Int
    /// A legal game up to the point where the puzzle starts.
    public let start: UltimateGame
    /// X moves needed when both sides play well.
    public let winIn: Int

    /// 28 December 2026, a Monday. Weekdays are two-move wins, weekends three.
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
        let index = ((number - 1) % count + count) % count
        return DailyPuzzle(number: number, start: replay(DailyPuzzleList.games[index]),
                           winIn: winIn(number: number))
    }

    public static func winIn(number: Int) -> Int {
        ((number - 1) % 7 + 7) % 7 < 5 ? 2 : 3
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

/// A player working on a puzzle. O always answers with its best defence.
public struct PuzzleAttempt: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        /// The win is still forced. O has replied.
        case onTrack
        case solved
        /// The win got away. O's reply, if it has one, shows why.
        case wrong
    }

    public let puzzle: DailyPuzzle
    public private(set) var game: UltimateGame
    public private(set) var wrongTries = 0
    /// Set after a wrong move until the player takes it back.
    public private(set) var beforeMistake: UltimateGame?

    public init(puzzle: DailyPuzzle, wrongTries: Int = 0) {
        self.puzzle = puzzle
        self.wrongTries = wrongTries
        game = puzzle.start
    }

    public var isSolved: Bool { game.result == .won(.x) }
    public var canPlay: Bool { beforeMistake == nil && !game.result.isFinished }
    /// X moves still available, counting the next one.
    public var movesLeft: Int { puzzle.winIn - (game.moves.count - puzzle.start.moves.count) / 2 }

    /// Nil if the move is not legal now.
    public mutating func play(_ move: Move) -> Outcome? {
        guard canPlay, game.canPlay(move) else { return nil }
        let before = game, left = movesLeft
        let isRight = ForcedWin(game).wins(playing: move, within: left)
        game.play(move)
        if isSolved { return .solved }
        if !game.result.isFinished { game.play(reply(xMovesLeft: left - 1)) }
        if isRight { return .onTrack }
        wrongTries += 1
        beforeMistake = before
        return .wrong
    }

    public mutating func takeBackMistake() {
        guard let beforeMistake else { return }
        game = beforeMistake
        self.beforeMistake = nil
    }

    /// Plays one right X move and O's answer, for showing the solution.
    public mutating func playSolutionMove() {
        takeBackMistake()
        guard canPlay, let move = solutionMove else { return }
        let left = movesLeft
        game.play(move)
        if !game.result.isFinished { game.play(reply(xMovesLeft: left - 1)) }
    }

    public var solutionMove: Move? {
        guard canPlay else { return nil }
        let position = ForcedWin(game), left = movesLeft
        return position.legalMoves.first { position.wins(playing: $0, within: left) }
    }

    /// O's best defence: win or escape if it can, otherwise hold out as long as
    /// possible, then leave X the fewest right answers.
    private func reply(xMovesLeft: Int) -> Move {
        let position = ForcedWin(game)
        let ranked = position.legalMoves.map { move -> (move: Move, xNeeds: Int, ways: Int) in
            let next = position.playing(move)
            if next.isOver { return (move, .max, 0) }
            guard let needs = (1...max(1, xMovesLeft)).first(where: { next.canForce(within: $0) }) else {
                return (move, .max, 1)
            }
            return (move, needs, next.legalMoves.filter { next.wins(playing: $0, within: xMovesLeft) }.count)
        }
        return ranked.min { ($1.xNeeds, $0.ways) < ($0.xNeeds, $1.ways) }!.move
    }
}

/// Solved days and the streak. Stored on its own: puzzles never touch saved
/// games, statistics, achievements or online matches.
public struct PuzzleProgress: Codable, Equatable, Sendable {
    public enum Ending: String, Codable, Sendable { case solved, revealed }

    /// The latest puzzle the player tried, and how it went.
    public private(set) var number: Int?
    public private(set) var wrongTries = 0
    public private(set) var ending: Ending?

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

    public func wrongTries(on number: Int) -> Int { self.number == number ? wrongTries : 0 }
    public func ending(on number: Int) -> Ending? { self.number == number ? ending : nil }

    public mutating func recordWrongTry(on number: Int) {
        guard open(number) else { return }
        wrongTries += 1
    }

    /// Any number of tries counts, as long as the player found it.
    public mutating func recordSolved(_ number: Int) {
        guard open(number) else { return }
        ending = .solved
        solvedCount += 1
        streak = lastSolved == number - 1 ? streak + 1 : 1
        bestStreak = max(bestStreak, streak)
        lastSolved = number
    }

    /// Seeing the solution ends the puzzle without adding to the streak.
    public mutating func recordRevealed(_ number: Int) {
        guard open(number) else { return }
        ending = .revealed
    }

    /// False once the puzzle has ended, and for a day before the latest one,
    /// so turning the clock back cannot rewrite the streak.
    private mutating func open(_ number: Int) -> Bool {
        if let latest = self.number, number < latest { return false }
        if self.number != number {
            self.number = number
            wrongTries = 0
            ending = nil
        }
        return ending == nil
    }
}

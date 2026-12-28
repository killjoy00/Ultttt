import SwiftUI
import UltimateTTTCore

/// Today's puzzle and the player's streak. Has its own storage key: a puzzle
/// never touches the saved game, statistics, achievements or ad pacing.
@MainActor
final class DailyPuzzleStore: ObservableObject {
    private static let key = "ultttt.daily-puzzle.v1"
    /// The solution is offered only after this many wrong tries.
    static let triesBeforeSolution = 3
    private static let replyDelay = Duration.milliseconds(650)

    @Published private(set) var progress: PuzzleProgress
    @Published private(set) var attempt: PuzzleAttempt
    /// The board on screen. It lags the attempt while O "thinks".
    @Published private(set) var board: UltimateGame
    /// Showing O's reply or the solution, so the board can't be played.
    @Published private(set) var isBusy = false
    @Published private(set) var today: Int

    private let storage: UserDefaults
    private let now: () -> Date

    init(storage: UserDefaults = .standard, now: @escaping () -> Date = { Date() }) {
        self.storage = storage
        self.now = now
        let saved = storage.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(PuzzleProgress.self, from: $0) } ?? PuzzleProgress()
        let number = DailyPuzzle.number(on: now())
        let first = PuzzleAttempt(puzzle: .puzzle(number: number), wrongTries: saved.wrongTries(on: number))
        progress = saved
        today = number
        attempt = first
        board = first.game
    }

    var puzzle: DailyPuzzle { attempt.puzzle }
    var ending: PuzzleProgress.Ending? { progress.ending(on: puzzle.number) }
    var streak: Int { progress.currentStreak(today: today) }
    var isWaiting: Bool { progress.ending(on: today) == nil }
    var isMistake: Bool { attempt.beforeMistake != nil }
    var canPlay: Bool { !isBusy && ending == nil && attempt.canPlay }
    var canShowSolution: Bool {
        !isBusy && ending == nil && attempt.wrongTries >= Self.triesBeforeSolution
    }

    func checkDate() {
        let number = DailyPuzzle.number(on: now())
        if number != today { today = number }
    }

    /// Someone still playing at midnight keeps that puzzle until it is reopened.
    func openToday() {
        checkDate()
        guard !isBusy, puzzle.number != today || (ending != nil && !attempt.isSolved) else { return }
        attempt = PuzzleAttempt(puzzle: .puzzle(number: today), wrongTries: progress.wrongTries(on: today))
        // A finished puzzle reopens on its winning board.
        if ending != nil {
            for _ in 0..<puzzle.winIn where !attempt.isSolved { attempt.playSolutionMove() }
        }
        board = attempt.game
    }

    func play(board boardIndex: Int, cell: Int) {
        guard canPlay, let outcome = attempt.play(Move(board: boardIndex, cell: cell)) else { return }
        // Recorded at once, so closing the screen during O's reply loses nothing.
        switch outcome {
        case .onTrack: break
        case .wrong: progress.recordWrongTry(on: puzzle.number); save()
        case .solved: progress.recordSolved(puzzle.number); save()
        }
        GameFeedback.shared.play(outcome == .solved ? .gameWon : .move)
        // Set before the task starts, so a quick second tap can't slip in.
        isBusy = oHasReplied
        Task { await showLatestMoves() }
    }

    func takeBackMistake() {
        guard !isBusy else { return }
        attempt.takeBackMistake()
        board = attempt.game
    }

    func showSolution() {
        guard canShowSolution else { return }
        progress.recordRevealed(puzzle.number)
        save()
        attempt = PuzzleAttempt(puzzle: puzzle, wrongTries: attempt.wrongTries)
        board = attempt.game
        isBusy = true
        Task {
            for _ in 0..<puzzle.winIn where !attempt.isSolved {
                try? await Task.sleep(for: Self.replyDelay)
                attempt.playSolutionMove()
                GameFeedback.shared.play(attempt.isSolved ? .gameWon : .move)
                await showLatestMoves()
            }
        }
    }

    private var oHasReplied: Bool { attempt.game.moves.count - board.moves.count == 2 }

    /// Shows X's move first, then O's reply a moment later.
    private func showLatestMoves() async {
        let final = attempt.game
        if oHasReplied {
            isBusy = true
            var afterX = final
            afterX.undo()
            board = afterX
            try? await Task.sleep(for: Self.replyDelay)
        }
        board = final
        isBusy = ending == .revealed && !attempt.isSolved
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(progress) else { return }
        storage.set(data, forKey: Self.key)
    }

    #if DEBUG
    /// Puzzle 1 on its own day, after some solved ones. For tests and store pictures.
    static func staged(storage: UserDefaults, solvedDaysBefore days: Int) -> DailyPuzzleStore {
        if days > 0, storage.data(forKey: key) == nil {
            var progress = PuzzleProgress()
            for number in (1 - days)...0 { progress.recordSolved(number) }
            storage.set(try? JSONEncoder().encode(progress), forKey: key)
        }
        let noon = Calendar(identifier: .gregorian)
            .date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12))!
        return DailyPuzzleStore(storage: storage, now: { noon })
    }
    #endif
}

import SwiftUI
import UltimateTTTCore

/// Today's puzzle and the player's streak. Has its own storage key: a puzzle
/// never touches the saved game, statistics, achievements or ad pacing.
@MainActor
final class DailyPuzzleStore: ObservableObject {
    private static let key = "ultttt.daily-puzzle.v1"
    /// The solution is offered only after this many restarts, or after a win.
    static let restartsBeforeSolution = 3
    private static let replyDelay = Duration.milliseconds(650)

    @Published private(set) var progress: PuzzleProgress
    @Published private(set) var attempt: PuzzleAttempt
    /// O is choosing its reply or the solution is playing, so X must wait.
    @Published private(set) var isBusy = false
    /// The quickest win is on the board instead of the player's own game.
    @Published private(set) var isShowingSolution = false
    @Published private(set) var today: Int

    private let storage: UserDefaults
    private let now: () -> Date

    init(storage: UserDefaults = .standard, now: @escaping () -> Date = { Date() }) {
        self.storage = storage
        self.now = now
        let saved = storage.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(PuzzleProgress.self, from: $0) } ?? PuzzleProgress()
        let number = DailyPuzzle.number(on: now())
        progress = saved
        today = number
        attempt = PuzzleAttempt(puzzle: .puzzle(number: number))
        load(number)
    }

    var puzzle: DailyPuzzle { attempt.puzzle }
    var board: UltimateGame { attempt.game }
    var ending: PuzzleProgress.Ending? { progress.ending(on: puzzle.number) }
    var tries: Int { progress.tries(on: puzzle.number) }
    /// The moves the player's own win took, whatever is on the board now.
    var score: Int? {
        ending == .solved ? PuzzleAttempt(puzzle: puzzle, moves: progress.moves(on: puzzle.number)).moveCount : nil
    }
    var streak: Int { progress.currentStreak(today: today) }
    var isWaiting: Bool { progress.ending(on: today) == nil }
    var canPlay: Bool { !isBusy && ending == nil && attempt.isPlayersTurn }
    var canStartAgain: Bool { !isBusy && ending == nil && !attempt.moves.isEmpty }
    var canShowSolution: Bool {
        guard !isBusy, !isShowingSolution else { return false }
        return score.map { $0 > puzzle.winIn } ?? (tries > Self.restartsBeforeSolution)
    }

    func checkDate() {
        let number = DailyPuzzle.number(on: now())
        if number != today { today = number }
    }

    /// Someone still playing at midnight keeps that puzzle until it is reopened.
    func openToday() {
        checkDate()
        guard !isBusy, puzzle.number != today || ending != nil else { return }
        load(today)
    }

    private func load(_ number: Int) {
        attempt = PuzzleAttempt(puzzle: .puzzle(number: number), moves: progress.moves(on: number))
        attempt.playReply() // Only if the app was closed before O could answer.
        isShowingSolution = ending == .revealed
        while isShowingSolution, let move = attempt.solutionMove {
            attempt.play(move)
            attempt.playReply()
        }
    }

    func play(board: Int, cell: Int) {
        guard canPlay, attempt.play(Move(board: board, cell: cell)) else { return }
        moved()
        guard !attempt.isFinished else { return }
        // Set before the task starts, so a quick second tap can't slip in.
        isBusy = true
        let asked = attempt
        let earliest = ContinuousClock.now + Self.replyDelay
        Task {
            let answered = await Task.detached {
                var next = asked
                next.playReply()
                return next
            }.value
            try? await Task.sleep(until: earliest, clock: .continuous)
            attempt = answered
            isBusy = false
            moved()
        }
    }

    private func moved() {
        progress.record(attempt)
        save()
        GameFeedback.shared.play(attempt.isFinished ? .gameWon : .move)
    }

    func startAgain() {
        guard canStartAgain else { return }
        progress.recordRestart(on: puzzle.number)
        save()
        attempt = PuzzleAttempt(puzzle: puzzle)
    }

    func showSolution() {
        guard canShowSolution else { return }
        progress.recordRevealed(puzzle.number) // Changes nothing after a win.
        save()
        attempt = PuzzleAttempt(puzzle: puzzle)
        isShowingSolution = true
        isBusy = true
        Task {
            while let move = attempt.solutionMove {
                try? await Task.sleep(for: Self.replyDelay)
                attempt.play(move)
                GameFeedback.shared.play(attempt.isFinished ? .gameWon : .move)
                guard !attempt.isFinished else { break }
                try? await Task.sleep(for: Self.replyDelay)
                attempt.playReply()
                GameFeedback.shared.play(.move)
            }
            isBusy = false
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(progress) else { return }
        storage.set(data, forKey: Self.key)
    }

    #if DEBUG
    /// A puzzle on its own day, after some solved ones. For tests and store pictures.
    static func staged(storage: UserDefaults, number: Int = 1, solvedDaysBefore days: Int) -> DailyPuzzleStore {
        if days > 0, storage.data(forKey: key) == nil {
            var progress = PuzzleProgress()
            for earlier in (number - days)..<number {
                var attempt = PuzzleAttempt(puzzle: .puzzle(number: earlier))
                while let move = attempt.solutionMove {
                    attempt.play(move)
                    attempt.playReply()
                }
                progress.record(attempt)
            }
            storage.set(try? JSONEncoder().encode(progress), forKey: key)
        }
        let noon = Calendar(identifier: .gregorian)
            .date(from: DateComponents(year: 2026, month: 12, day: 27 + number, hour: 12))!
        return DailyPuzzleStore(storage: storage, now: { noon })
    }
    #endif
}

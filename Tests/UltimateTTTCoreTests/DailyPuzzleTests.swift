import XCTest
@testable import UltimateTTTCore

final class DailyPuzzleTests: XCTestCase {
    private var everyPuzzle: [DailyPuzzle] {
        (1...DailyPuzzleList.games.count).map(DailyPuzzle.puzzle(number:))
    }

    // MARK: The list

    func testEveryPuzzleIsLegalAndHasExactlyOneRightFirstMove() {
        XCTAssertEqual(everyPuzzle.count, 728)
        XCTAssertEqual(Set(DailyPuzzleList.games).count, 728)
        for puzzle in everyPuzzle {
            let game = puzzle.start
            XCTAssertEqual(game.moves.count * 2, DailyPuzzleList.games[puzzle.number - 1].count)
            XCTAssertEqual(game.result, .ongoing)
            XCTAssertEqual(game.currentPlayer, .x)
            let position = ForcedWin(game)
            XCTAssertEqual(Set(position.legalMoves), Set(game.legalMoves))
            XCTAssertFalse(position.canForce(within: puzzle.winIn - 1), "#\(puzzle.number) is shorter than it says")
            let right = game.legalMoves.filter { position.wins(playing: $0, within: puzzle.winIn) }
            XCTAssertEqual(right.count, 1, "#\(puzzle.number)")
        }
    }

    /// A second solver written only with the game's own rules, so the fast one
    /// is not just agreeing with itself.
    func testTheFastSolverAgreesWithPlainRules() {
        func wins(_ game: UltimateGame, _ move: Move, _ moves: Int) -> Bool {
            var next = game
            next.play(move)
            if next.result == .won(.x) { return true }
            guard moves > 1, next.result == .ongoing else { return false }
            return next.legalMoves.allSatisfy { reply in
                var answered = next
                answered.play(reply)
                return answered.result == .ongoing
                    && answered.legalMoves.contains { wins(answered, $0, moves - 1) }
            }
        }
        for puzzle in everyPuzzle.filter({ $0.winIn == 2 }).prefix(60) + everyPuzzle.filter({ $0.winIn == 3 }).prefix(3) {
            for move in puzzle.start.legalMoves {
                XCTAssertEqual(ForcedWin(puzzle.start).wins(playing: move, within: puzzle.winIn),
                               wins(puzzle.start, move, puzzle.winIn), "#\(puzzle.number) \(move)")
            }
        }
    }

    func testShowingTheSolutionAlwaysWinsInTheStatedMoves() {
        for puzzle in everyPuzzle {
            var attempt = PuzzleAttempt(puzzle: puzzle)
            for _ in 0..<puzzle.winIn {
                XCTAssertFalse(attempt.isSolved, "#\(puzzle.number) O's defence should last")
                attempt.playSolutionMove()
            }
            XCTAssertTrue(attempt.isSolved, "#\(puzzle.number)")
            XCTAssertEqual(attempt.wrongTries, 0)
        }
    }

    // MARK: Days

    func testTheSameDateGivesTheSamePuzzleEverywhere() throws {
        for name in ["Pacific/Auckland", "Europe/London", "America/New_York", "Pacific/Honolulu"] {
            let zone = try XCTUnwrap(TimeZone(identifier: name))
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            func number(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) throws -> Int {
                let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: 59)
                return DailyPuzzle.number(on: try XCTUnwrap(calendar.date(from: parts)), timeZone: zone)
            }
            XCTAssertEqual(try number(2026, 12, 28, 0), 1)
            XCTAssertEqual(try number(2026, 12, 28, 23), 1)
            XCTAssertEqual(try number(2026, 12, 29, 0), 2)
            // Either side of clock changes in both hemispheres.
            XCTAssertEqual(try number(2027, 3, 15, 0), 78)
            XCTAssertEqual(try number(2027, 11, 8, 0), 316)
        }
    }

    func testWeekdaysAreTwoMovesAndWeekendsThree() {
        XCTAssertEqual((1...14).map(DailyPuzzle.winIn(number:)), [2, 2, 2, 2, 2, 3, 3, 2, 2, 2, 2, 2, 3, 3])
    }

    func testTheListRepeatsInsteadOfRunningOut() {
        XCTAssertEqual(DailyPuzzle.puzzle(number: 729).start, DailyPuzzle.puzzle(number: 1).start)
        XCTAssertEqual(DailyPuzzle.puzzle(number: 0).start, DailyPuzzle.puzzle(number: 728).start)
        XCTAssertEqual(DailyPuzzle.puzzle(number: 0).winIn, 3)
    }

    // MARK: Playing

    func testAWrongMoveShowsAReplyAndCanBeTakenBack() throws {
        let puzzle = DailyPuzzle.puzzle(number: 1)
        var attempt = PuzzleAttempt(puzzle: puzzle)
        let right = try XCTUnwrap(attempt.solutionMove)
        let wrong = try XCTUnwrap(puzzle.start.legalMoves.first { $0 != right })
        XCTAssertEqual(attempt.play(wrong), .wrong)
        XCTAssertEqual(attempt.wrongTries, 1)
        XCTAssertEqual(attempt.game.moves.count, puzzle.start.moves.count + 2)
        XCTAssertNil(attempt.play(right), "The board waits until the mistake is taken back")
        attempt.takeBackMistake()
        XCTAssertEqual(attempt.game, puzzle.start)
        XCTAssertEqual(attempt.play(right), .onTrack)
        XCTAssertEqual(attempt.play(try XCTUnwrap(attempt.solutionMove)), .solved)
        XCTAssertEqual(attempt.wrongTries, 1)
    }

    /// After any wrong first move, O's reply must really stop the win in time.
    func testTheReplyToAWrongMoveReallyEscapes() {
        for puzzle in everyPuzzle.prefix(70) {
            for move in puzzle.start.legalMoves {
                var attempt = PuzzleAttempt(puzzle: puzzle)
                guard attempt.play(move) == .wrong, attempt.game.result == .ongoing else { continue }
                XCTAssertFalse(ForcedWin(attempt.game).canForce(within: puzzle.winIn - 1), "#\(puzzle.number) \(move)")
            }
        }
    }

    func testAnIllegalMoveCostsNothing() {
        var attempt = PuzzleAttempt(puzzle: .puzzle(number: 1))
        XCTAssertNil(attempt.play(attempt.puzzle.start.moves[0]))
        XCTAssertEqual(attempt.wrongTries, 0)
    }

    // MARK: Streaks

    func testAStreakGrowsDailyAndEndsAfterAMissedDay() {
        var progress = PuzzleProgress()
        for day in 10...12 { progress.recordSolved(day) }
        XCTAssertEqual(progress.currentStreak(today: 12), 3)
        XCTAssertEqual(progress.currentStreak(today: 13), 3, "Still alive before today's puzzle is solved")
        XCTAssertEqual(progress.currentStreak(today: 14), 0)
        progress.recordSolved(14)
        XCTAssertEqual(progress.currentStreak(today: 14), 1)
        XCTAssertEqual(progress.bestStreak, 3)
        XCTAssertEqual(progress.solvedCount, 4)
    }

    func testWrongTriesStillCountButShowingTheSolutionDoesNot() {
        var progress = PuzzleProgress()
        progress.recordSolved(1)
        progress.recordWrongTry(on: 2)
        progress.recordWrongTry(on: 2)
        XCTAssertEqual(progress.wrongTries(on: 2), 2)
        progress.recordSolved(2)
        XCTAssertEqual(progress.currentStreak(today: 2), 2)
        progress.recordRevealed(3)
        progress.recordSolved(3)
        XCTAssertEqual(progress.ending(on: 3), .revealed)
        XCTAssertEqual(progress.solvedCount, 2)
        progress.recordSolved(4)
        XCTAssertEqual(progress.currentStreak(today: 4), 1)
    }

    func testSolvingTwiceOrTurningTheClockBackChangesNothing() {
        var progress = PuzzleProgress()
        progress.recordSolved(5)
        let after = progress
        progress.recordSolved(5)
        progress.recordSolved(4)
        progress.recordWrongTry(on: 5)
        XCTAssertEqual(progress, after)
    }

    func testTheSharedLineSaysHowItWentWithoutTheAnswer() {
        XCTAssertEqual(ShareResult.line(for: .puzzle(number: 12), wrongTries: 0, streak: 5),
                       "Daily puzzle #12: X to move and win in 2. I got it on my first try. 5 days in a row. Can you?")
        XCTAssertEqual(ShareResult.line(for: .puzzle(number: 13), wrongTries: 2, streak: 1),
                       "Daily puzzle #13: X to move and win in 3. I got it in 3 tries. Can you?")
    }

    func testProgressSurvivesSaving() throws {
        var progress = PuzzleProgress()
        progress.recordSolved(7)
        progress.recordWrongTry(on: 8)
        let saved = try JSONEncoder().encode(progress)
        XCTAssertEqual(try JSONDecoder().decode(PuzzleProgress.self, from: saved), progress)
    }
}

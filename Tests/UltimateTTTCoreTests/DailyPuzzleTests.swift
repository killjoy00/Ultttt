import XCTest
@testable import UltimateTTTCore

final class DailyPuzzleTests: XCTestCase {
    private var everyPuzzle: [DailyPuzzle] {
        (1...DailyPuzzleList.games.count).map(DailyPuzzle.puzzle(number:))
    }

    // MARK: The list

    func testEveryPuzzleIsLegalAndHasExactlyOneRightFirstMove() {
        XCTAssertEqual(everyPuzzle.count, 728)
        XCTAssertEqual(Set(DailyPuzzleList.games.map { $0.dropFirst() }).count, 728)
        for puzzle in everyPuzzle {
            let game = puzzle.start
            XCTAssertEqual(game.moves.count * 2 + 1, DailyPuzzleList.games[puzzle.number - 1].count)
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

    private func solved(_ number: Int) -> PuzzleAttempt {
        var attempt = PuzzleAttempt(puzzle: .puzzle(number: number))
        while let move = attempt.solutionMove {
            attempt.play(move)
            attempt.playReply()
        }
        return attempt
    }

    func testTheSolutionAlwaysWinsInTheStatedMoves() {
        for puzzle in everyPuzzle {
            let attempt = solved(puzzle.number)
            XCTAssertTrue(attempt.isWon, "#\(puzzle.number)")
            XCTAssertEqual(attempt.moveCount, puzzle.winIn, "#\(puzzle.number) O's defence should last")
            XCTAssertTrue(attempt.isBest)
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

    func testEveryWeekMixesLengthsAndKindsInNoFixedOrder() throws {
        let all = everyPuzzle
        var orders = Set<[Int]>()
        for week in 0..<104 {
            let puzzles = all[(week * 7)..<(week * 7 + 7)]
            orders.insert(puzzles.map(\.winIn))
            XCTAssertEqual(puzzles.map(\.winIn).sorted(), [2, 2, 2, 3, 3, 3, 3], "Week \(week)")
            let startsByTakingABoard = try puzzles.filter { puzzle in
                var game = puzzle.start
                game.play(try XCTUnwrap(PuzzleAttempt(puzzle: puzzle).solutionMove))
                return game.boardResults != puzzle.start.boardResults
            }
            XCTAssertEqual(startsByTakingABoard.count, 2, "Week \(week)")
        }
        XCTAssertGreaterThan(orders.count, 20)
    }

    func testTheListRepeatsInsteadOfRunningOut() {
        XCTAssertEqual(DailyPuzzle.puzzle(number: 729).start, DailyPuzzle.puzzle(number: 1).start)
        XCTAssertEqual(DailyPuzzle.puzzle(number: 0).start, DailyPuzzle.puzzle(number: 728).start)
    }

    // MARK: Playing

    func testOtherFirstMovesPlayOnAndNeverBeatTheBest() {
        for puzzle in everyPuzzle.prefix(7) {
            for (index, first) in puzzle.start.legalMoves.enumerated() where index.isMultiple(of: 4) {
                var attempt = PuzzleAttempt(puzzle: puzzle)
                let isRight = first == attempt.solutionMove
                XCTAssertTrue(attempt.play(first))
                XCTAssertFalse(attempt.isPlayersTurn)
                attempt.playReply()
                // Any legal moves will do: this is about reaching a proper end.
                while attempt.isPlayersTurn {
                    let position = ForcedWin(attempt.game), legal = position.legalMoves
                    attempt.play(legal.first { position.wins(playing: $0, within: 1) } ?? legal[index % legal.count])
                    attempt.playReply()
                }
                XCTAssertTrue(attempt.isFinished)
                guard attempt.isWon else { continue }
                XCTAssertGreaterThanOrEqual(attempt.moveCount, isRight ? puzzle.winIn : puzzle.winIn + 1, "#\(puzzle.number) \(first)")
            }
        }
    }

    /// The two games the UI tests play.
    func testASlowerWinAndALossBothEndThePuzzleOnePlayAtATime() {
        func play(_ moves: [(Int, Int)]) -> PuzzleAttempt {
            var attempt = PuzzleAttempt(puzzle: .puzzle(number: 1))
            for (board, cell) in moves {
                XCTAssertTrue(attempt.play(Move(board: board, cell: cell)))
                attempt.playReply()
            }
            return attempt
        }
        let slower = play([(3, 3), (8, 3), (8, 5)])
        XCTAssertTrue(slower.isWon)
        XCTAssertEqual(slower.moveCount, 3)
        XCTAssertFalse(slower.isBest)
        XCTAssertEqual(play([(3, 3), (7, 4), (3, 2)]).game.result, .won(.o))
    }

    func testOAlwaysAnswersTheSameWay() {
        for puzzle in everyPuzzle.prefix(4) {
            for move in puzzle.start.legalMoves.prefix(4) {
                var first = PuzzleAttempt(puzzle: puzzle), second = first
                first.play(move); first.playReply()
                second.play(move); second.playReply()
                XCTAssertEqual(first, second)
            }
        }
    }

    func testMovesOutOfTurnOrOnATakenSquareAreRefused() throws {
        var attempt = PuzzleAttempt(puzzle: .puzzle(number: 1))
        XCTAssertFalse(attempt.play(attempt.puzzle.start.moves[0]))
        attempt.playReply()
        XCTAssertEqual(attempt.moveCount, 0, "O never moves first")
        XCTAssertTrue(attempt.play(try XCTUnwrap(attempt.solutionMove)))
        XCTAssertFalse(attempt.play(attempt.game.legalMoves[0]), "O's move is not the player's to make")
        XCTAssertEqual(attempt.moveCount, 1)
    }

    // MARK: Streaks

    func testAStreakGrowsDailyAndEndsAfterAMissedDay() {
        var progress = PuzzleProgress()
        for day in 10...12 { progress.record(solved(day)) }
        XCTAssertEqual(progress.currentStreak(today: 12), 3)
        XCTAssertEqual(progress.currentStreak(today: 13), 3, "Still alive before today's puzzle is solved")
        XCTAssertEqual(progress.currentStreak(today: 14), 0)
        progress.record(solved(14))
        XCTAssertEqual(progress.currentStreak(today: 14), 1)
        XCTAssertEqual(progress.bestStreak, 3)
        XCTAssertEqual(progress.solvedCount, 4)
    }

    func testRestartsAreCountedAndAWinStillCounts() {
        var progress = PuzzleProgress()
        XCTAssertEqual(progress.tries(on: 2), 1)
        progress.record(solved(1))
        var attempt = PuzzleAttempt(puzzle: .puzzle(number: 2))
        attempt.play(attempt.game.legalMoves[0])
        progress.record(attempt)
        XCTAssertEqual(progress.moves(on: 2), attempt.moves)
        progress.recordRestart(on: 2)
        XCTAssertEqual(progress.tries(on: 2), 2)
        XCTAssertEqual(progress.moves(on: 2), [])
        progress.record(solved(2))
        XCTAssertEqual(progress.tries(on: 2), 2)
        XCTAssertEqual(progress.currentStreak(today: 2), 2)
    }

    func testShowingTheSolutionFirstDoesNotCount() {
        var progress = PuzzleProgress()
        progress.record(solved(2))
        progress.recordRevealed(3)
        progress.record(solved(3))
        XCTAssertEqual(progress.ending(on: 3), .revealed)
        XCTAssertEqual(progress.solvedCount, 1)
        progress.record(solved(4))
        XCTAssertEqual(progress.currentStreak(today: 4), 1)
    }

    func testTheFirstWinStandsAndTurningTheClockBackChangesNothing() {
        var progress = PuzzleProgress()
        progress.record(solved(5))
        let after = progress
        progress.record(solved(5))
        progress.record(solved(4))
        progress.recordRestart(on: 5)
        progress.recordRevealed(5)
        XCTAssertEqual(progress, after)
    }

    func testTheSharedLineSaysTheMovesButNotTheAnswer() {
        XCTAssertEqual(ShareResult.line(for: .puzzle(number: 12), moves: 2, tries: 1, streak: 5),
                       "I won daily puzzle #12 in 2 moves. That's 5 days in a row. How many do you need?")
        XCTAssertEqual(ShareResult.line(for: .puzzle(number: 13), moves: 6, tries: 3, streak: 1),
                       "I won daily puzzle #13 in 6 moves, on try 3. How many do you need?")
    }

    /// Closing the app halfway brings the same game back.
    func testAGameInProgressSurvivesSaving() throws {
        var attempt = PuzzleAttempt(puzzle: .puzzle(number: 8))
        attempt.play(attempt.game.legalMoves[0])
        attempt.playReply()
        var progress = PuzzleProgress()
        progress.record(solved(7))
        progress.recordRestart(on: 8)
        progress.record(attempt)
        let restored = try JSONDecoder().decode(PuzzleProgress.self, from: JSONEncoder().encode(progress))
        XCTAssertEqual(restored, progress)
        XCTAssertEqual(PuzzleAttempt(puzzle: .puzzle(number: 8), moves: restored.moves(on: 8)), attempt)
    }
}

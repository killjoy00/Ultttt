import XCTest
@testable import UltimateTTTCore

final class MovePreviewTests: XCTestCase {
    func testOpeningPreviewIsPureAndMatchesRealMove() {
        let original = UltimateGame()
        for move in original.legalMoves {
            XCTAssertEqual(original.destination(after: move), .forced(move.cell))
            var copy = original
            XCTAssertTrue(copy.play(move))
            XCTAssertEqual(copy.legalBoards, [move.cell])
        }
        XCTAssertEqual(original, UltimateGame())
        XCTAssertNil(original.destination(after: Move(board: -1, cell: 0)))
    }

    func testSelfClosingBoardReleasesOpponent() {
        var cells = UltimateGame().cells
        cells[2][0] = .x; cells[2][1] = .x
        let game = UltimateGame(cells: cells, forcedBoard: 2)
        XCTAssertEqual(game.destination(after: Move(board: 2, cell: 2)),
                       .freeChoice([0, 1, 3, 4, 5, 6, 7, 8]))
        XCTAssertNil(game.destination(after: Move(board: 1, cell: 2)))
        XCTAssertNil(game.destination(after: Move(board: 2, cell: 1)))
        XCTAssertEqual(game.cells, cells)
    }

    func testReachableLessonHistoriesMatchAndroid() {
        var game = UltimateGame()
        for move in [Move(board: 6, cell: 7), Move(board: 7, cell: 1), Move(board: 1, cell: 7), Move(board: 7, cell: 4), Move(board: 4, cell: 7)] {
            XCTAssertTrue(game.play(move))
        }
        XCTAssertEqual(game.legalBoards, [7])
        XCTAssertEqual(game.destination(after: Move(board: 7, cell: 7)),
                       .freeChoice([0, 1, 2, 3, 4, 5, 6, 8]))
        XCTAssertTrue(game.play(Move(board: 7, cell: 7)))
        XCTAssertEqual(game.boardResults[7], .won(.o))
        XCTAssertEqual(game.firstReleasedTurn, 6)

        game = UltimateGame()
        for move in [Move(board: 2, cell: 2), Move(board: 2, cell: 4), Move(board: 4, cell: 6), Move(board: 6, cell: 2), Move(board: 2, cell: 1), Move(board: 1, cell: 5), Move(board: 5, cell: 0), Move(board: 0, cell: 8), Move(board: 8, cell: 2), Move(board: 2, cell: 8), Move(board: 8, cell: 6), Move(board: 6, cell: 0), Move(board: 0, cell: 4), Move(board: 4, cell: 5), Move(board: 5, cell: 6), Move(board: 6, cell: 3), Move(board: 3, cell: 4), Move(board: 4, cell: 3), Move(board: 3, cell: 1), Move(board: 1, cell: 0), Move(board: 0, cell: 6), Move(board: 6, cell: 1), Move(board: 1, cell: 4), Move(board: 4, cell: 4), Move(board: 1, cell: 2), Move(board: 2, cell: 7), Move(board: 7, cell: 2)] {
            XCTAssertTrue(game.play(move))
        }
        XCTAssertEqual(game.result, .ongoing)
        XCTAssertEqual(game.destination(after: Move(board: 2, cell: 6)), .finished(.won(.o)))
        XCTAssertTrue(game.play(Move(board: 2, cell: 6)))
        XCTAssertEqual(game.macroWinningLine, [2, 4, 6])
    }

    func testDrawnDestinationAndFinalDraw() {
        let draw: [Mark?] = [.x, .o, .x, .x, .o, .o, .o, .x, .x]
        var cells = UltimateGame().cells
        cells[4] = draw
        let free = UltimateGame(cells: cells, forcedBoard: 0)
        XCTAssertEqual(free.destination(after: Move(board: 0, cell: 4)),
                       .freeChoice([0, 1, 2, 3, 5, 6, 7, 8]))
        cells = Array(repeating: draw, count: 9)
        cells[8][8] = nil
        let almostDrawn = UltimateGame(cells: cells, forcedBoard: 8)
        XCTAssertEqual(almostDrawn.destination(after: Move(board: 8, cell: 8)), .finished(.drawn))
        XCTAssertNil(almostDrawn.macroWinningLine)
    }

    func testMacroWinOverridesDestination() {
        var cells = UltimateGame().cells
        for board in [0, 1] {
            cells[board][0] = .x; cells[board][1] = .x; cells[board][2] = .x
        }
        cells[2][0] = .x; cells[2][1] = .x
        var game = UltimateGame(cells: cells, forcedBoard: 2)
        XCTAssertEqual(game.destination(after: Move(board: 2, cell: 2)), .finished(.won(.x)))
        XCTAssertNil(game.macroWinningLine)
        XCTAssertTrue(game.play(Move(board: 2, cell: 2)))
        XCTAssertEqual(game.macroWinningLine, [0, 1, 2])
        XCTAssertNil(game.destination(after: Move(board: 3, cell: 4)))
    }
}

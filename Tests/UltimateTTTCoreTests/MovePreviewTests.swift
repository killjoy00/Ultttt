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

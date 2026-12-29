import XCTest
@testable import UltimateTTTCore

final class ShareResultTests: XCTestCase {
    private func won(by mark: Mark) -> UltimateGame {
        var cells = [[Mark?]](repeating: [Mark?](repeating: nil, count: 9), count: 9)
        for board in 0..<3 { for cell in 0..<3 { cells[board][cell] = mark } }
        return UltimateGame(cells: cells)
    }

    private var drawn: UltimateGame {
        let full: [Mark?] = [.x, .o, .x, .x, .o, .o, .o, .x, .x]
        return UltimateGame(cells: Array(repeating: full, count: 9))
    }

    func testUnfinishedGameHasNothingToShare() {
        XCTAssertNil(ShareResult.line(for: UltimateGame(), mode: .passAndPlay))
    }

    func testComputerLinesNameTheDifficultyAndTheRightWinner() throws {
        let win = try XCTUnwrap(ShareResult.line(for: won(by: .x), mode: .computer(.hard)))
        XCTAssertTrue(win.hasPrefix("I beat the Hard computer"))
        let loss = try XCTUnwrap(ShareResult.line(for: won(by: .o), mode: .computer(.easy)))
        XCTAssertTrue(loss.hasPrefix("The Easy computer beat me"))
        let draw = try XCTUnwrap(ShareResult.line(for: drawn, mode: .computer(.medium)))
        XCTAssertTrue(draw.hasPrefix("I drew with the Medium computer"))
    }

    func testOnlineLineFollowsTheLocalPlayersMark() throws {
        let asX = try XCTUnwrap(ShareResult.line(for: won(by: .o), mode: .online(localMark: .x)))
        XCTAssertTrue(asX.hasPrefix("I lost"))
        let asO = try XCTUnwrap(ShareResult.line(for: won(by: .o), mode: .online(localMark: .o)))
        XCTAssertTrue(asO.hasPrefix("I won"))
    }

    func testPassAndPlayNamesMarksOnly() throws {
        let line = try XCTUnwrap(ShareResult.line(for: won(by: .o), mode: .passAndPlay))
        XCTAssertTrue(line.hasPrefix("O beat X"))
        XCTAssertTrue(try XCTUnwrap(ShareResult.line(for: drawn, mode: .passAndPlay)).hasPrefix("We drew"))
    }

    func testTheMessageIsTheLineThenTheLink() throws {
        let link = try XCTUnwrap(URL(string: "https://example.com/game/"))
        XCTAssertEqual(ShareResult.message(line: "I won.", link: link), "I won.\nhttps://example.com/game/")
    }

    /// The link's preview shows the name under the line.
    func testEveryLineIsShortAndLeavesOutTheName() throws {
        let modes: [ShareResult.Mode] = [.computer(.medium), .passAndPlay, .online(localMark: .x), .online(localMark: .o)]
        for game in [won(by: .x), won(by: .o), drawn] {
            for mode in modes {
                let line = try XCTUnwrap(ShareResult.line(for: game, mode: mode))
                XCTAssertLessThanOrEqual(line.count, 75, line)
                XCTAssertFalse(line.contains("Tic Tac Toe"), line)
            }
        }
    }
}

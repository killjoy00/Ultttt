import XCTest
@testable import UltimateTTTCore

final class BoardLayoutTests: XCTestCase {
    func testEveryPortraitIPhoneKeepsTheExistingColumn() {
        for (width, height) in [(320.0, 568.0), (375, 647), (393, 759), (440, 860)] {
            XCTAssertEqual(BoardLayout.choose(width: width, height: height), .column(maxWidth: 520))
        }
    }

    func testPortraitIPadGrowsTheBoardButLeavesRoomAroundIt() {
        for (width, height) in [(744.0, 1089.0), (834, 1166), (1032, 1332)] {
            guard case .column(let column) = BoardLayout.choose(width: width, height: height) else {
                return XCTFail("Portrait stays in one column")
            }
            XCTAssertGreaterThan(column, 650)
            XCTAssertLessThanOrEqual(column, width - 40)
            XCTAssertLessThanOrEqual(column + 370, max(height, 520 + 370))
        }
    }

    func testLandscapeIPadPutsALargeBoardBesideThePanel() {
        for (width, height) in [(1133.0, 700.0), (1210, 790), (1376, 988)] {
            guard case .sideBySide(let panel) = BoardLayout.choose(width: width, height: height) else {
                return XCTFail("Landscape uses both sides")
            }
            // 102 points: the smaller anchored banner and its padding.
            let side = BoardLayout.boardSide(width: width, height: height - 102, panelWidth: panel)
            XCTAssertGreaterThanOrEqual(side, 550)
            XCTAssertLessThanOrEqual(side + panel + 60, width)
        }
    }

    func testNarrowSplitViewFallsBackToThePhoneColumn() {
        XCTAssertEqual(BoardLayout.choose(width: 375, height: 1089), .column(maxWidth: 520))
        XCTAssertEqual(BoardLayout.choose(width: 507, height: 790), .column(maxWidth: 520))
        XCTAssertEqual(BoardLayout.choose(width: 640, height: 500), .column(maxWidth: 520))
    }

    func testBoardSideIsNeverNegative() {
        XCTAssertEqual(BoardLayout.boardSide(width: 100, height: 20, panelWidth: 300), 0)
    }
}

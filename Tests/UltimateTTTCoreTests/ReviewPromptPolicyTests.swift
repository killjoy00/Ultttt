import XCTest
@testable import UltimateTTTCore

final class ReviewPromptPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func asks(
        win: ReviewPromptPolicy.Win? = .computer(.medium), games: Int = 5,
        version: String = "1.1", lastVersion: String? = nil, daysAgo: Double? = nil
    ) -> Bool {
        ReviewPromptPolicy.shouldAsk(.init(
            win: win, finishedGames: games, currentVersion: version,
            lastPromptedVersion: lastVersion,
            lastPromptedAt: daysAgo.map { now.addingTimeInterval(-$0 * 86_400) }, now: now
        ))
    }

    func testAsksOnlyAfterAQualifyingWin() {
        XCTAssertTrue(asks(win: .computer(.medium)))
        XCTAssertTrue(asks(win: .computer(.hard)))
        XCTAssertTrue(asks(win: .online))
        XCTAssertFalse(asks(win: .computer(.easy)))
        XCTAssertFalse(asks(win: nil), "Losses, draws and pass-and-play never ask")
    }

    func testNeedsFiveFinishedGames() {
        XCTAssertFalse(asks(games: 0))
        XCTAssertFalse(asks(games: 4))
        XCTAssertTrue(asks(games: 5))
        XCTAssertTrue(asks(games: 500))
    }

    func testAsksOncePerVersionEvenAfterTheWait() {
        XCTAssertFalse(asks(version: "1.1", lastVersion: "1.1", daysAgo: 400))
        XCTAssertTrue(asks(version: "1.2", lastVersion: "1.1", daysAgo: 400))
    }

    func testWaits120DaysAcrossVersions() {
        XCTAssertFalse(asks(version: "1.2", lastVersion: "1.1", daysAgo: 0))
        XCTAssertFalse(asks(version: "1.2", lastVersion: "1.1", daysAgo: 119.9))
        XCTAssertTrue(asks(version: "1.2", lastVersion: "1.1", daysAgo: 120))
    }

    func testClockSetBackwardsDoesNotAsk() {
        XCTAssertFalse(asks(version: "1.2", lastVersion: "1.1", daysAgo: -30))
    }
}

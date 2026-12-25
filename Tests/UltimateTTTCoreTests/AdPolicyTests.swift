import XCTest
@testable import UltimateTTTCore

final class AdPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func shows(
        finished: Bool = true, games: Int = 10, gamesAtLastAd: Int? = nil,
        secondsSinceAd: TimeInterval? = nil, reviewed: Bool = false
    ) -> Bool {
        InterstitialPolicy.mayShow(.init(
            previousGameFinished: finished, finishedGames: games,
            finishedGamesAtLastAd: gamesAtLastAd,
            lastShownAt: secondsSinceAd.map { now.addingTimeInterval(-$0) },
            reviewRequestedAfterPreviousGame: reviewed, now: now
        ))
    }

    func testNeverAfterAnAbandonedGame() {
        XCTAssertTrue(shows())
        XCTAssertFalse(shows(finished: false))
    }

    func testFirstThreeFinishedGamesAreFree() {
        for games in 0...3 { XCTAssertFalse(shows(games: games)) }
        XCTAssertTrue(shows(games: 4))
    }

    func testAtMostOneAdEveryThreeGames() {
        XCTAssertFalse(shows(games: 6, gamesAtLastAd: 4, secondsSinceAd: 9_999))
        XCTAssertTrue(shows(games: 7, gamesAtLastAd: 4, secondsSinceAd: 9_999))
    }

    func testAtMostOneAdEveryFiveMinutes() {
        XCTAssertFalse(shows(games: 20, gamesAtLastAd: 4, secondsSinceAd: 299))
        XCTAssertTrue(shows(games: 20, gamesAtLastAd: 4, secondsSinceAd: 300))
        XCTAssertFalse(shows(games: 20, gamesAtLastAd: 4, secondsSinceAd: -60))
    }

    func testNeverAroundTheSameGameAsARatingRequest() {
        XCTAssertFalse(shows(reviewed: true))
    }

    func testBannerMustLeaveTheWholeBoardVisible() {
        XCTAssertTrue(BannerPolicy.fits(bannerHeight: 150, contentHeight: 759, boardBottom: 590))
        XCTAssertFalse(BannerPolicy.fits(bannerHeight: 133, contentHeight: 647, boardBottom: 567))
        XCTAssertTrue(BannerPolicy.fits(bannerHeight: 58, contentHeight: 647, boardBottom: 567))
    }

    /// Plays 30 quick games, two minutes apart, through the real rules.
    func testPacingOverALongSession() {
        var shownAt: [Int] = []
        var lastTime: Date?
        for game in 1...30 {
            let time = now.addingTimeInterval(Double(game) * 120)
            let may = InterstitialPolicy.mayShow(.init(
                previousGameFinished: true, finishedGames: game,
                finishedGamesAtLastAd: shownAt.last, lastShownAt: lastTime,
                reviewRequestedAfterPreviousGame: false, now: time
            ))
            if may { shownAt.append(game); lastTime = time }
        }
        XCTAssertEqual(shownAt, [4, 7, 10, 13, 16, 19, 22, 25, 28])
    }
}

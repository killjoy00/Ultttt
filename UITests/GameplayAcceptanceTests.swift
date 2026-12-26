import XCTest

final class GameplayAcceptanceTests: XCTestCase {
    private func launch(dark: Bool = false, largeText: Bool = false, resume: Bool = false,
                        extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UltimateGameplayQA"] +
            (dark ? ["-UltimateQADark"] : []) +
            (largeText ? ["-UltimateQALargeText"] : []) +
            (resume ? ["-UltimateQAResume"] : []) + extra
        app.launch()
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<9 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable, "Unreachable control: \(element)")
    }

    private func cell(_ app: XCUIApplication, _ board: Int, _ square: Int) -> XCUIElement {
        app.buttons["board-\(board)-cell-\(square)"].firstMatch
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func winFromNearWin(_ app: XCUIApplication) {
        let winning = cell(app, 6, 6)
        XCTAssertTrue(winning.waitForExistence(timeout: 10))
        reveal(winning, in: app)
        winning.tap()
        let status = app.descendants(matching: .any)["turn-status"].firstMatch
        let won = NSPredicate(format: "label CONTAINS 'You win!'")
        wait(for: [expectation(for: won, evaluatedWith: status)], timeout: 5)
    }

    func testFifthGameMediumWinRequestsReview() {
        continueAfterFailure = false
        let app = launch(extra: ["-UltimateQANearWinMedium", "-UltimateQAFourFinishedGames"])
        winFromNearWin(app)
        XCTAssertTrue(app.staticTexts["qa-review-requested"].waitForExistence(timeout: 8))
        capture(app, "Rating-request-after-medium-win")
    }

    func testEasyWinAndEarlyWinDoNotRequestReview() {
        continueAfterFailure = false
        let easy = launch(extra: ["-UltimateQANearWinEasy", "-UltimateQAFourFinishedGames"])
        winFromNearWin(easy)
        XCTAssertFalse(easy.staticTexts["qa-review-requested"].waitForExistence(timeout: 4))
        easy.terminate()
        let early = launch(extra: ["-UltimateQANearWinMedium"])
        winFromNearWin(early)
        XCTAssertFalse(early.staticTexts["qa-review-requested"].waitForExistence(timeout: 4),
                       "The first finished game must not ask")
    }

    func testFinishedGameCanBeShared() {
        continueAfterFailure = false
        let app = launch(extra: ["-UltimateQANearWinEasy"])
        XCTAssertTrue(cell(app, 6, 6).waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["share-result"].exists, "Nothing to share mid-game")
        winFromNearWin(app)
        let share = app.buttons["share-result"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        reveal(share, in: app)
        capture(app, "Finished-game-actions")
        share.tap()
        let sheet = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 4) // Its icons and preview load after it opens.
        capture(app, "Share-sheet")
    }

    /// The five proposed App Store scenes, captured from the running app.
    func testStoreScenesRender() {
        continueAfterFailure = false
        for (scene, expected) in [("nearwin", "Your move"), ("board", "turn"), ("online", "Your turn"),
                                  ("computer", "Your move"), ("tutorial", "")] {
            let app = XCUIApplication()
            app.launchArguments = ["-UltimateStoreScreenshot", scene]
            app.launch()
            if expected.isEmpty {
                XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 10))
            } else {
                let status = app.descendants(matching: .any)["turn-status"].firstMatch
                XCTAssertTrue(status.waitForExistence(timeout: 10))
                XCTAssertTrue(status.label.contains(expected), "\(scene): \(status.label)")
            }
            capture(app, "Store-scene-\(scene)")
            app.terminate()
        }
    }

    func testShareImageShowsTheFinalBoard() {
        continueAfterFailure = false
        for dark in [false, true] {
            let app = XCUIApplication()
            app.launchArguments = ["-UltimateStoreScreenshot", "sharecard"] +
                (dark ? ["-UltimateScreenshotDark"] : [])
            app.launch()
            XCTAssertTrue(app.images["share-card-image"].waitForExistence(timeout: 10))
            capture(app, dark ? "Share-image-dark" : "Share-image-light")
            app.terminate()
        }
    }

    func testChallengeAFriendIsEasyToFind() {
        continueAfterFailure = false
        let app = launch()
        XCTAssertTrue(app.buttons["More options"].waitForExistence(timeout: 10))
        app.buttons["More options"].tap()
        XCTAssertTrue(app.buttons["Challenge a friend"].waitForExistence(timeout: 5))
        capture(app, "More-menu-challenge")
        app.terminate()
        let again = launch()
        let newGame = again.buttons["New game"].firstMatch
        XCTAssertTrue(newGame.waitForExistence(timeout: 10))
        reveal(newGame, in: again)
        newGame.tap()
        let challenge = again.buttons["challenge-friend"].firstMatch
        XCTAssertTrue(challenge.waitForExistence(timeout: 5))
        XCTAssertTrue(challenge.isHittable, "Must be visible without scrolling")
        capture(again, "New-game-challenge")
    }

    private func startNewGame(_ app: XCUIApplication) {
        let newGame = app.buttons["New game"].firstMatch
        reveal(newGame, in: app)
        newGame.tap()
        let start = app.buttons["Start game"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
    }

    /// Also run on the smallest supported iPhone; see board-contrast-qa.yml.
    func testBannerLeavesTheWholeBoardVisible() {
        continueAfterFailure = false
        let app = launch(extra: ["-UltimateQAAds"])
        let banner = app.descendants(matching: .any)["qa-banner"].firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        capture(app, "Adaptive-banner-\(Int(app.frame.width))x\(Int(app.frame.height))")
        let lastRow = (6...8).map { cell(app, 8, $0).frame.maxY }.max() ?? .infinity
        XCTAssertLessThanOrEqual(lastRow, banner.frame.minY, "The banner must not cover the board")
        XCTAssertGreaterThanOrEqual(cell(app, 0, 0).frame.minY, 0)
        XCTAssertGreaterThanOrEqual(banner.frame.height, 50)
        XCTAssertLessThanOrEqual(banner.frame.height, 150)
        XCTAssertLessThanOrEqual(banner.frame.width, app.frame.width)
    }

    func testFullScreenAdOnlyBetweenGames() {
        continueAfterFailure = false
        let app = launch(extra: ["-UltimateQAAds", "-UltimateQANearWinEasy", "-UltimateQAFourFinishedGames"])
        let shown = app.staticTexts["qa-interstitials"].firstMatch
        winFromNearWin(app)
        XCTAssertFalse(shown.waitForExistence(timeout: 2), "Never on the result itself")
        startNewGame(app)
        XCTAssertTrue(shown.waitForExistence(timeout: 5))
        XCTAssertEqual(shown.label, "Full-screen ads: 1")
        startNewGame(app) // The unfinished game is abandoned.
        XCTAssertFalse(app.staticTexts["Full-screen ads: 2"].waitForExistence(timeout: 2))
    }

    func testNoFullScreenAdEarlyOrAfterARatingRequest() {
        continueAfterFailure = false
        let early = launch(extra: ["-UltimateQAAds", "-UltimateQANearWinEasy"])
        winFromNearWin(early)
        startNewGame(early)
        XCTAssertFalse(early.staticTexts["qa-interstitials"].waitForExistence(timeout: 3))
        early.terminate()
        let rated = launch(extra: ["-UltimateQAAds", "-UltimateQANearWinMedium", "-UltimateQAFourFinishedGames"])
        winFromNearWin(rated)
        XCTAssertTrue(rated.staticTexts["qa-review-requested"].waitForExistence(timeout: 8))
        dismissRatingSheetIfShown(rated)
        startNewGame(rated)
        XCTAssertFalse(rated.staticTexts["qa-interstitials"].waitForExistence(timeout: 3))
    }

    /// Simulators show the system sheet for Debug builds; its wording is Apple's.
    private func dismissRatingSheetIfShown(_ app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for host in [app, springboard] {
            let notNow = host.buttons["Not Now"].firstMatch
            if notNow.waitForExistence(timeout: 3) { notNow.tap(); return }
        }
    }

    func testSettingsOffersRateLink() {
        continueAfterFailure = false
        let app = launch()
        XCTAssertTrue(app.buttons["More options"].waitForExistence(timeout: 10))
        app.buttons["More options"].tap()
        app.buttons["Settings"].tap()
        let rate = app.descendants(matching: .any)["rate-this-app"].firstMatch
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        reveal(rate, in: app)
        capture(app, "Settings-rate-link")
    }

    func testSettingsListsOnlyReleasedOtherGames() {
        continueAfterFailure = false
        let app = launch()
        XCTAssertTrue(app.buttons["More options"].waitForExistence(timeout: 10))
        app.buttons["More options"].tap()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        for id in ["6804526553", "6834231994"] {
            reveal(app.descendants(matching: .any)["other-game-\(id)"].firstMatch, in: app)
        }
        XCTAssertFalse(app.descendants(matching: .any)["other-game-6843517985"].exists,
                       "Pop Legends waits for its 1.1 release")
        capture(app, "Settings-more-games")
    }

    func testPreviewCommitDirectMoveAndSavedResume() {
        continueAfterFailure = false
        let app = launch()
        let opening = cell(app, 0, 4)
        XCTAssertTrue(opening.waitForExistence(timeout: 10))
        XCTAssertTrue(opening.label.contains("empty"))
        let toggle = app.buttons["move-focus-toggle"]
        reveal(toggle, in: app)
        toggle.tap()
        let preview = app.buttons["focus-0-4"]
        reveal(preview, in: app)
        preview.tap()
        XCTAssertTrue(opening.label.contains("empty"), "Preview must not place a mark")
        let destination = app.staticTexts["focus-destination"]
        reveal(destination, in: app)
        XCTAssertTrue(destination.label.localizedCaseInsensitiveContains("center"))
        capture(app, "Focus-light-preview")
        let commit = app.buttons["focus-commit"]
        reveal(commit, in: app)
        commit.tap()
        XCTAssertFalse(commit.exists, "Selection must clear after committing")
        for _ in 0..<5 { app.swipeDown() }
        XCTAssertTrue(opening.label.contains(", X"))
        let next = cell(app, 4, 0)
        XCTAssertTrue(next.isHittable)
        XCTAssertTrue(next.isEnabled)
        XCTAssertFalse(cell(app, 1, 0).isEnabled, "Forced board must be enforced")
        next.tap() // Regular overview remains one-tap.
        XCTAssertTrue(next.label.contains(", O"))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(next.label.contains(", O"))
        app.terminate()
        let resumed = launch(resume: true)
        XCTAssertTrue(cell(resumed, 4, 0).waitForExistence(timeout: 10))
        XCTAssertTrue(cell(resumed, 0, 4).label.contains(", X"))
        XCTAssertTrue(cell(resumed, 4, 0).label.contains(", O"))
    }

    func testDarkLargeTextFocusControlsReachableAndPreviewCanBeCancelled() {
        continueAfterFailure = false
        let app = launch(dark: true, largeText: true)
        let opening = cell(app, 0, 4)
        XCTAssertTrue(opening.waitForExistence(timeout: 10))
        let toggle = app.buttons["move-focus-toggle"]
        reveal(toggle, in: app)
        toggle.tap()
        let preview = app.buttons["focus-0-4"]
        reveal(preview, in: app)
        preview.tap()
        let commit = app.buttons["focus-commit"]
        reveal(commit, in: app)
        XCTAssertTrue(commit.isEnabled)
        capture(app, "Focus-dark-large-text")
        for _ in 0..<7 {
            if toggle.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(toggle.isHittable)
        toggle.tap()
        XCTAssertFalse(commit.exists)
        for _ in 0..<4 { app.swipeDown() }
        XCTAssertTrue(opening.label.contains("empty"), "Closing Focus must not commit")
    }
}

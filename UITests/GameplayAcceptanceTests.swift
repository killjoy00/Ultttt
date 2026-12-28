import XCTest

final class GameplayAcceptanceTests: XCTestCase {
    private func launch(dark: Bool = false, largeText: Bool = false, resume: Bool = false,
                        extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UltimateGameplayQA"] +
            (dark ? ["-UltimateQADark"] : []) +
            // The second pair sets the system's own text size, which sheets follow too.
            (largeText ? ["-UltimateQALargeText", "-UIPreferredContentSizeCategoryName",
                          "UICTContentSizeCategoryAccessibilityXL"] : []) +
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
        // The last match is on top when a puzzle covers the game's board.
        let matches = app.buttons.matching(identifier: "board-\(board)-cell-\(square)")
        return matches.allElementsBoundByIndex.last ?? matches.firstMatch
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

    /// The App Store scenes, captured from the running app.
    func testStoreScenesRender() {
        continueAfterFailure = false
        for (scene, expected) in [("nearwin", "Your move"), ("board", "turn"), ("online", "Your turn"),
                                  ("computer", "Your move"), ("tutorial", ""), ("puzzle", "")] {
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
            let card = app.images["share-card-image"].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 10))
            XCTAssertLessThan(card.frame.height, card.frame.width / 2, "It must stay small in a chat")
            capture(app, dark ? "Share-image-dark" : "Share-image-light")
            app.terminate()
        }
    }

    /// UK players know the game as noughts and crosses, and spell it "centre".
    func testUKWording() {
        continueAfterFailure = false
        func launchUK(_ scene: String) -> XCUIApplication {
            let app = XCUIApplication()
            app.launchArguments = ["-UltimateStoreScreenshot", scene,
                                   "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB"]
            app.launch()
            return app
        }
        func text(_ app: XCUIApplication, containing words: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        }

        let share = launchUK("sharecard")
        let card = share.images["share-card-image"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(card.label.hasPrefix("Ultimate Noughts & Crosses."), card.label)
        capture(share, "UK-share-image")
        share.terminate()

        let app = launchUK("tutorial")
        XCTAssertTrue(text(app, containing: "It's noughts and crosses with a twist").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["ULTIMATE NOUGHTS & CROSSES"].exists)
        capture(app, "UK-tutorial")
        app.buttons["tutorial-primary"].firstMatch.tap()
        // The old page's sample board has the same squares until it slides away.
        XCTAssertTrue(text(app, containing: "An illustrated").waitForNonExistence(timeout: 5))
        let center = app.buttons["board-4-cell-4"].firstMatch
        XCTAssertTrue(center.waitForExistence(timeout: 5))
        reveal(center, in: app)
        center.tap() // Sends O to the center board.
        XCTAssertTrue(text(app, containing: "O must play in the centre board").waitForExistence(timeout: 5))
        capture(app, "UK-tutorial-next-board")
        let reply = app.buttons["board-4-cell-0"].firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        reveal(reply, in: app)
        reply.tap()
        XCTAssertTrue(text(app, containing: "the centre board has already been won").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["CENTRE BOARD IS ALREADY WON"].waitForExistence(timeout: 5))
        capture(app, "UK-tutorial-free-turn")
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

    private func waitFor(_ text: String, in element: XCUIElement) {
        let shown = NSPredicate(format: "label CONTAINS %@", text)
        wait(for: [expectation(for: shown, evaluatedWith: element)], timeout: 8)
    }

    private func openPuzzle(_ app: XCUIApplication) -> XCUIElement {
        let open = app.buttons["daily-puzzle"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        let status = app.descendants(matching: .any)["puzzle-status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        return status
    }

    private func value(_ app: XCUIApplication, _ id: String) -> String? {
        app.descendants(matching: .any)[id].firstMatch.value as? String
    }

    /// Puzzle 1 is won in two by the left board's left square, then the
    /// lower-right board's lower-left. O always answers the same way.
    func testDailyPuzzleLossThenWin() {
        continueAfterFailure = false
        let app = launch(extra: ["-UltimateQAPuzzleStreak"])
        XCTAssertTrue(app.buttons["daily-puzzle"].waitForExistence(timeout: 10))
        XCTAssertEqual(value(app, "daily-puzzle"), "Today's puzzle is waiting")
        capture(app, "Puzzle-entry")
        let status = openPuzzle(app)
        XCTAssertTrue(status.label.contains("Your move"))
        XCTAssertEqual(value(app, "puzzle-streak"), "2")
        XCTAssertFalse(app.buttons["puzzle-start-again"].exists)
        capture(app, "Puzzle-start")
        let last = cell(app, 8, 8).frame
        XCTAssertLessThanOrEqual(last.maxY, app.frame.maxY, "Whole board visible without scrolling")

        cell(app, 3, 3).tap()
        waitFor("1 move so far", in: status)
        capture(app, "Puzzle-playing")
        cell(app, 7, 4).tap()
        waitFor("2 moves so far", in: status)
        cell(app, 3, 2).tap()
        waitFor("O won this one", in: status)
        XCTAssertFalse(app.buttons["share-result"].exists)
        XCTAssertFalse(app.buttons["puzzle-show-solution"].exists)
        let again = app.buttons["puzzle-start-again"].firstMatch
        reveal(again, in: app)
        capture(app, "Puzzle-lost")
        again.tap()
        waitFor("Your move", in: status)
        XCTAssertTrue(cell(app, 3, 3).label.contains("empty"))

        cell(app, 3, 3).tap()
        waitFor("1 move so far", in: status)
        cell(app, 8, 3).tap()
        waitFor("2 moves so far", in: status)
        cell(app, 8, 5).tap()
        waitFor("You won in 3 moves!", in: status)
        XCTAssertTrue(status.label.contains("It can be done in 2"))
        XCTAssertEqual(value(app, "puzzle-streak"), "3")
        reveal(app.buttons["share-result"].firstMatch, in: app)
        capture(app, "Puzzle-won")
        let quickest = app.buttons["puzzle-show-solution"].firstMatch
        reveal(quickest, in: app)
        quickest.tap()
        waitFor("The quickest win", in: status)
        XCTAssertTrue(cell(app, 8, 6).label.contains(", X"))
        capture(app, "Puzzle-quickest")

        app.buttons["puzzle-done"].firstMatch.tap()
        let entry = app.buttons["daily-puzzle"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertEqual(value(app, "daily-puzzle"), "Done for today")
        XCTAssertTrue(cell(app, 3, 3).label.contains("empty"), "The player's own game is untouched")

        app.terminate()
        let relaunched = launch(resume: true)
        let reopened = openPuzzle(relaunched)
        XCTAssertTrue(reopened.label.contains("You won in 3 moves!"), "The player's own win is what's kept")
        XCTAssertTrue(cell(relaunched, 8, 5).label.contains(", X"))
        XCTAssertEqual(value(relaunched, "puzzle-streak"), "3")
    }

    func testDailyPuzzleSolutionInDarkLargeText() {
        continueAfterFailure = false
        let app = launch(dark: true, largeText: true, extra: ["-UltimateQAPuzzleStreak"])
        let status = openPuzzle(app)
        capture(app, "Puzzle-dark-large-text")
        // About 75 points at the usual size.
        let goal = app.descendants(matching: .any)["puzzle-goal"].firstMatch
        XCTAssertGreaterThan(goal.frame.height, 150, "Large text must reach the puzzle screen")
        for attempt in 1...3 {
            XCTAssertFalse(app.buttons["puzzle-show-solution"].exists, "Too early after \(attempt - 1) restarts")
            let square = cell(app, 3, 4)
            for _ in 0..<5 where !square.isHittable { app.swipeUp() }
            square.tap()
            waitFor("1 move so far", in: status)
            if attempt == 1 { capture(app, "Puzzle-playing-large-text") }
            let again = app.buttons["puzzle-start-again"].firstMatch
            reveal(again, in: app)
            again.tap()
            for _ in 0..<5 { app.swipeDown() }
        }
        let show = app.buttons["puzzle-show-solution"].firstMatch
        reveal(show, in: app)
        capture(app, "Puzzle-offer-solution")
        show.tap()
        let confirm = app.alerts.buttons["Show it"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        capture(app, "Puzzle-confirm-solution")
        confirm.tap()
        waitFor("The quickest win", in: status)
        XCTAssertTrue(cell(app, 8, 6).label.contains(", X"))
        XCTAssertEqual(value(app, "puzzle-solved"), "2", "Not counted as solved")
        XCTAssertFalse(app.buttons["share-result"].exists)
        for _ in 0..<5 { app.swipeDown() }
        capture(app, "Puzzle-solution-shown")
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

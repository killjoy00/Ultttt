import XCTest

/// iPad only. Run by the iPad job in board-contrast-qa.yml; iPhones have their
/// own suite and stay portrait.
final class IPadAcceptanceTests: XCTestCase {
    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad layout suite")
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UltimateGameplayQA"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["board-0-cell-0"].firstMatch.waitForExistence(timeout: 15))
        return app
    }

    @MainActor
    private func rotate(_ app: XCUIApplication, landscape: Bool) {
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        let settled = NSPredicate { _, _ in
            MainActor.assumeIsolated { (app.frame.width > app.frame.height) == landscape }
        }
        wait(for: [expectation(for: settled, evaluatedWith: nil)], timeout: 10)
        _ = app.buttons["board-0-cell-0"].firstMatch.waitForExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        // The whole screen: an app screenshot is cropped in landscape.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "iPad-\(Int(app.frame.width))x\(Int(app.frame.height))-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func boardFrame(_ app: XCUIApplication) -> CGRect {
        square(app, "board-0-cell-0").frame.union(square(app, "board-8-cell-8").frame)
    }

    /// The last match is on top when a puzzle covers the game's board.
    @MainActor
    private func square(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id)
        return matches.allElementsBoundByIndex.last ?? matches.firstMatch
    }

    @MainActor
    func testLargeWholeBoardWithBannerInBothOrientations() {
        let app = launch(["-UltimateQAAds"])
        let banner = app.descendants(matching: .any)["qa-banner"].firstMatch
        let status = app.descendants(matching: .any)["turn-status"].firstMatch
        for landscape in [false, true, false] {
            rotate(app, landscape: landscape)
            XCTAssertTrue(banner.waitForExistence(timeout: 5))
            capture(app, "board")
            let board = boardFrame(app)
            XCTAssertTrue(app.frame.contains(board), "Whole board on screen")
            XCTAssertLessThanOrEqual(board.maxY, banner.frame.minY, "Banner must not cover the board")
            XCTAssertGreaterThanOrEqual(board.width, 500, "Large enough for two people to share")
            XCTAssertEqual(board.width, board.height, accuracy: 3)
            XCTAssertTrue(status.isHittable)
            if landscape {
                XCTAssertGreaterThanOrEqual(status.frame.minX, board.maxX, "Controls beside the board")
                XCTAssertGreaterThanOrEqual(board.height, banner.frame.minY * 0.8, "Fills the height above the banner")
            } else {
                XCTAssertLessThanOrEqual(status.frame.maxY, board.minY, "Controls above the board")
                XCTAssertGreaterThanOrEqual(board.width, app.frame.width * 0.8, "Portrait uses the full width")
            }
        }
    }

    /// A tap can return before the move is drawn, so give it a moment. A lost
    /// tap fails with a picture, and says whether tapping again works.
    @MainActor
    private func play(_ mark: String, on cell: String, in app: XCUIApplication) {
        let played = app.buttons.matching(identifier: cell)
            .matching(NSPredicate(format: "label CONTAINS %@", ", " + mark)).firstMatch
        square(app, cell).tap()
        guard !played.waitForExistence(timeout: 5) else { return }
        capture(app, "missing-\(mark)-\(cell)")
        square(app, cell).tap()
        XCTFail("\(mark) never appeared on \(cell). A second tap worked: \(played.waitForExistence(timeout: 5))")
    }

    @MainActor
    func testPassAndPlaySurvivesRotation() {
        let app = launch()
        let newGame = app.buttons["New game"].firstMatch
        XCTAssertTrue(app.frame.contains(newGame.frame), "Main buttons visible without scrolling")
        // A tap was once lost after rotating, so play in both orientations, repeatedly.
        let moves = [("X", "board-0-cell-4"), ("O", "board-4-cell-0"), ("X", "board-0-cell-0"),
                     ("O", "board-0-cell-1"), ("X", "board-1-cell-4"), ("O", "board-4-cell-1")]
        for (index, move) in moves.enumerated() {
            play(move.0, on: move.1, in: app)
            rotate(app, landscape: index.isMultiple(of: 2))
        }
        for (mark, cell) in moves {
            XCTAssertTrue(app.buttons[cell].firstMatch.label.contains(", " + mark), "\(cell) kept its move")
        }
    }

    @MainActor
    private func openAndCloseEverySheet(_ app: XCUIApplication, name: String, largeText: Bool = false) {
        for item in ["Interactive tutorial", "Quick rules", "Statistics", "Remove Ads", "Settings"] {
            app.buttons["More options"].firstMatch.tap()
            let entry = app.buttons[item].firstMatch
            XCTAssertTrue(entry.waitForExistence(timeout: 5), item)
            entry.tap()
            let close = item == "Interactive tutorial"
                ? app.buttons["tutorial-skip"].firstMatch : app.buttons["Done"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 5), item)
            XCTAssertTrue(close.isHittable, item)
            capture(app, "\(name)-\(item)")
            if largeText && item == "Quick rules" {
                // About 20 points at the usual size.
                XCTAssertGreaterThan(app.staticTexts["Play in a small board"].firstMatch.frame.height, 35,
                                     "Large text must reach the sheets")
            }
            close.tap()
            XCTAssertTrue(close.waitForNonExistence(timeout: 5), item)
        }
        let newGame = app.buttons["New game"].firstMatch
        for _ in 0..<6 where !newGame.isHittable { app.swipeUp() }
        newGame.tap()
        let start = app.buttons["Start game"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        capture(app, "\(name)-New game")
        let challenge = app.buttons["challenge-friend"].firstMatch
        if largeText {
            for _ in 0..<4 where !challenge.isHittable { app.swipeUp() }
        }
        XCTAssertTrue(challenge.isHittable, "Not cut off by the sheet")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testEverySheetInPortraitLight() {
        openAndCloseEverySheet(launch(), name: "light")
    }

    @MainActor
    func testEverySheetInLandscapeDark() {
        let app = launch(["-UltimateQADark"])
        rotate(app, landscape: true)
        openAndCloseEverySheet(app, name: "dark")
    }

    /// Sheets follow the system's text size, not the one the QA host sets.
    @MainActor
    func testEverySheetInLandscapeDarkWithLargeText() {
        let app = launch(["-UltimateQADark", "-UltimateQALargeText",
                          "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        rotate(app, landscape: true)
        capture(app, "dark-large-text-board")
        openAndCloseEverySheet(app, name: "dark-large-text", largeText: true)
    }

    @MainActor
    func testFinishedGameShareAndReplay() {
        let app = launch(["-UltimateQANearWinEasy"])
        rotate(app, landscape: true)
        app.buttons["board-6-cell-6"].firstMatch.tap()
        let share = app.buttons["share-result"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        for _ in 0..<6 where !share.isHittable { app.swipeUp() }
        capture(app, "finished")
        app.buttons["watch-replay"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Game replay"].waitForExistence(timeout: 5))
        capture(app, "replay")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: 15))
        // The popover opens empty and fills in, so wait for one of its actions.
        let copy = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Copy'")).firstMatch
        let filled = copy.waitForExistence(timeout: 20)
        capture(app, "share-popover")
        XCTAssertTrue(filled, "The share popover stayed empty")
    }

    // TEMPORARY experiment, removed before merge: how often is a tap lost, and
    // does the scroll view matter? Alternates between the two on one machine.
    @MainActor
    func testCountLostTaps() {
        continueAfterFailure = true
        var tally: [String: (taps: Int, lost: Int)] = [:]
        func attempt(_ name: String, _ app: XCUIApplication, tap: XCUIElement, expect: XCUIElement) -> Bool {
            tally[name, default: (0, 0)].taps += 1
            tap.tap()
            if expect.waitForExistence(timeout: 10) { return true }
            tally[name, default: (0, 0)].lost += 1
            capture(app, "lost-\(name)")
            tap.tap()
            let again = expect.waitForExistence(timeout: 10)
            XCTFail("LOST \(name); second tap worked: \(again)")
            return again
        }
        let end = Date().addingTimeInterval(24 * 60)
        var round = 0
        while Date() < end {
            let still = !round.isMultiple(of: 2)
            let kind = still ? "noscroll" : "scroll"
            let app = launch(["-UltimateQANearWinEasy"] + (still ? ["-UltimateQANoScroll"] : []))
            rotate(app, landscape: true)
            let share = app.buttons["share-result"].firstMatch
            let replay = app.navigationBars["Game replay"]
            let panel = app.otherElements["ActivityListView"].firstMatch
            if attempt("\(kind)-move", app, tap: app.buttons["board-6-cell-6"].firstMatch, expect: share),
               attempt("\(kind)-replay", app, tap: app.buttons["watch-replay"].firstMatch, expect: replay) {
                app.buttons["Done"].firstMatch.tap()
                _ = replay.waitForNonExistence(timeout: 5)
                _ = attempt("\(kind)-share", app, tap: share, expect: panel)
            }
            round += 1
            let summary = tally.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.lost)/\($0.value.taps)" }
            XCTContext.runActivity(named: "TALLY " + summary.joined(separator: ", ")) { _ in }
        }
    }

    @MainActor
    func testDailyPuzzleInBothOrientations() throws {
        let app = launch()
        app.buttons["daily-puzzle"].firstMatch.tap()
        let status = app.descendants(matching: .any)["puzzle-status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        for landscape in [false, true, false] {
            rotate(app, landscape: landscape)
            let board = boardFrame(app)
            capture(app, "puzzle")
            XCTAssertTrue(app.frame.contains(board), "Whole board on screen")
            XCTAssertGreaterThanOrEqual(board.width, 500)
            XCTAssertTrue(status.isHittable)
            XCTAssertTrue(app.frame.contains(app.descendants(matching: .any)["puzzle-streak"].firstMatch.frame))
        }
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
        rotate(app, landscape: true)
        play("X", on: "board-3-cell-3", in: app)
        XCTAssertTrue(app.buttons.matching(identifier: "board-3-cell-0")
            .matching(NSPredicate(format: "label CONTAINS ', O'")).firstMatch.waitForExistence(timeout: 5))
        rotate(app, landscape: false)
        play("X", on: "board-8-cell-6", in: app)
        XCTAssertTrue(app.buttons["share-result"].firstMatch.waitForExistence(timeout: 5))
        capture(app, "puzzle-solved")
    }

    /// What VoiceOver depends on: every element found, described and reachable.
    /// It does not replace listening to VoiceOver on a real iPad.
    @MainActor
    func testVoiceOverDescriptionsAudit() throws {
        continueAfterFailure = true // List every problem in one run.
        let app = launch()
        for landscape in [false, true] {
            rotate(app, landscape: landscape)
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
        }
    }
}

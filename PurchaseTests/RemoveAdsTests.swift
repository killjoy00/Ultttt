import Foundation
import XCTest
import StoreKitTest

final class RemoveAdsTests: XCTestCase {
    private let sku = "com.killjoy00.ultttt.remove_ads"

    private func checkpoint(_ message: String) {
        FileHandle.standardError.write(Data("[RemoveAds StoreKit QA] \(message)\n".utf8))
    }

    @MainActor
    private func openShop(_ app: XCUIApplication) throws {
        let more = app.buttons["More options"].firstMatch
        guard more.waitForExistence(timeout: 15) else {
            throw QAError.missing("More options")
        }
        more.tap()
        let entry = app.buttons["remove-ads-menu"].firstMatch
        let menuItem = entry.exists ? entry : app.buttons["Remove Ads"].firstMatch
        guard menuItem.waitForExistence(timeout: 10) else {
            throw QAError.missing("Remove Ads menu")
        }
        menuItem.tap()
    }

    private enum QAError: Error { case missing(String) }

    @MainActor
    func testVerifiedPurchasePersistenceRestoreAndRefund() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "RemoveAds", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        let app = XCUIApplication()
        app.launchArguments = ["-UltimatePurchaseQA", "-ultttt.first-launch-tutorial.acknowledged.v1", "YES"]
        defer {
            app.terminate()
            session.clearTransactions()
            session.resetToDefaultState()
        }

        checkpoint("Launch the real app and open the Remove Ads sheet")
        app.launch()
        try openShop(app)
        let buy = app.buttons["remove-ads-buy"].firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 20))
        XCTAssertTrue(buy.isEnabled)
        XCTAssertTrue(buy.label.contains("$1.23"), "Local QA price missing; never tap the storefront product")
        XCTAssertTrue(session.allTransactions().isEmpty)

        // Only the real button can create this transaction. No fixture buy or
        // fake entitlement is used, and dialogs are disabled only in the local store.
        checkpoint("Tap the actual Remove Ads purchase button")
        buy.tap()
        let owned = app.staticTexts["Ads removed"].firstMatch
        if !owned.waitForExistence(timeout: 25) {
            let evidence = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            evidence.name = "StoreKit foreground after attempted purchase"
            evidence.lifetime = .keepAlways
            add(evidence)
            XCTFail("Purchase did not complete in the foreground")
            return
        }
        XCTAssertFalse(buy.exists)
        let transactions = session.allTransactions()
        XCTAssertEqual(transactions.count, 1)
        let transaction = try XCTUnwrap(transactions.first)
        XCTAssertEqual(transaction.productIdentifier, sku)

        checkpoint("Relaunch and verify ownership from StoreKit")
        app.terminate()
        app.launch()
        try openShop(app)
        XCTAssertTrue(owned.waitForExistence(timeout: 20))
        XCTAssertFalse(buy.exists)

        checkpoint("Tap Restore Purchases and verify that no second transaction is created")
        let restore = app.buttons["remove-ads-restore"].firstMatch
        if !restore.isHittable { app.swipeUp() }
        XCTAssertTrue(restore.isHittable)
        restore.tap()
        XCTAssertTrue(app.staticTexts["Purchase restored."].firstMatch.waitForExistence(timeout: 25))
        XCTAssertEqual(session.allTransactions().count, 1)

        checkpoint("Refund the local transaction and resume the app")
        XCUIDevice.shared.press(.home)
        try session.refundTransaction(identifier: transaction.identifier)
        app.activate()
        XCTAssertTrue(buy.waitForExistence(timeout: 25))
        XCTAssertTrue(buy.isEnabled)
        XCTAssertFalse(owned.exists)
    }
}

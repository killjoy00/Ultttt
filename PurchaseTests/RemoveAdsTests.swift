import Foundation
import XCTest
import StoreKit
import StoreKitTest
@testable import UltimateTTT

final class RemoveAdsTests: XCTestCase {
    private func checkpoint(_ message: String) {
        FileHandle.standardError.write(Data("[RemoveAds StoreKit QA] \(message)\n".utf8))
    }

    @MainActor
    func testVerifiedPurchasePersistenceRestoreAndRefund() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "RemoveAds", withExtension: "storekit"))
        checkpoint("Configure the test StoreKit session")
        let session = try SKTestSession(contentsOf: url)
        checkpoint("Reset local StoreKit settings")
        session.resetToDefaultState()
        session.disableDialogs = true
        checkpoint("Clear local transactions")
        session.clearTransactions()
        defer {
            checkpoint("Clear the test session after assertions")
            session.clearTransactions()
            session.resetToDefaultState()
            checkpoint("StoreKit test cleanup finished")
        }

        XCTAssertTrue(AppFeatureFlags.removeAdsAvailable)
        let manager = PurchaseManager()
        XCTAssertFalse(manager.mayRequestAds, "Do not request ads before checking entitlement")
        checkpoint("Look up the initial entitlement and product")
        await manager.prepare()
        XCTAssertFalse(manager.adsRemoved)
        XCTAssertTrue(manager.mayRequestAds)
        let product = try XCTUnwrap(manager.product)
        XCTAssertEqual(product.id, PurchaseManager.removeAdsProductID)
        XCTAssertEqual(product.type, .nonConsumable)
        XCTAssertEqual(product.price, Decimal(string: "1.99")!)

        // Exercise the shipping StoreKit purchase path, not a fabricated grant.
        checkpoint("Purchase through the app")
        await manager.buyRemoveAds()
        XCTAssertTrue(manager.adsRemoved, manager.errorMessage ?? "Expected verified entitlement")
        XCTAssertFalse(manager.mayRequestAds)

        // A second launch should discover ownership without another purchase.
        let reopened = PurchaseManager()
        checkpoint("Check ownership on a new manager")
        await reopened.prepare()
        XCTAssertTrue(reopened.adsRemoved)
        XCTAssertFalse(reopened.mayRequestAds)
        checkpoint("Restore through the app")
        await reopened.restorePurchases()
        XCTAssertNil(reopened.errorMessage)
        XCTAssertTrue(reopened.adsRemoved)
        XCTAssertFalse(reopened.mayRequestAds)
        checkpoint("Try to buy again while owned")
        await reopened.buyRemoveAds() // Already owned: must not create another transaction.
        checkpoint("Read the fixture transactions")
        let transactions = session.allTransactions()
        XCTAssertEqual(transactions.count, 1)
        let transaction = try XCTUnwrap(transactions.first)
        checkpoint("Refund through the local StoreKit session")
        try session.refundTransaction(identifier: transaction.identifier)
        // Wait for the test environment to propagate the revocation, then
        // exercise the foreground entitlement reconciliation.
        checkpoint("Wait for entitlement revocation")
        for _ in 0..<30 {
            await reopened.refreshEntitlement()
            if !reopened.adsRemoved { break }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        XCTAssertFalse(reopened.adsRemoved)
        XCTAssertTrue(reopened.mayRequestAds)
    }
}

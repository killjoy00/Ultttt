import XCTest
import StoreKit
import StoreKitTest
@testable import UltimateTTT

final class RemoveAdsTests: XCTestCase {
    @MainActor
    func testVerifiedPurchasePersistenceRestoreAndRefund() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "RemoveAds", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions(); session.resetToDefaultState() }

        XCTAssertTrue(AppFeatureFlags.removeAdsAvailable)
        let manager = PurchaseManager()
        XCTAssertFalse(manager.mayRequestAds, "Do not request ads before checking entitlement")
        await manager.prepare()
        XCTAssertFalse(manager.adsRemoved)
        XCTAssertTrue(manager.mayRequestAds)
        let product = try XCTUnwrap(manager.product)
        XCTAssertEqual(product.id, PurchaseManager.removeAdsProductID)
        XCTAssertEqual(product.type, .nonConsumable)
        XCTAssertEqual(product.price, Decimal(string: "1.99")!)

        // Exercise the shipping StoreKit purchase path, not a fabricated grant.
        await manager.buyRemoveAds()
        XCTAssertTrue(manager.adsRemoved, manager.errorMessage ?? "Expected verified entitlement")
        XCTAssertFalse(manager.mayRequestAds)

        // A second launch should discover ownership without another purchase.
        let reopened = PurchaseManager()
        await reopened.prepare()
        XCTAssertTrue(reopened.adsRemoved)
        XCTAssertFalse(reopened.mayRequestAds)
        await reopened.restorePurchases()
        XCTAssertNil(reopened.errorMessage)
        XCTAssertTrue(reopened.adsRemoved)
        XCTAssertFalse(reopened.mayRequestAds)
        await reopened.buyRemoveAds() // Already owned: must not create another transaction.
        let transactions = session.allTransactions()
        XCTAssertEqual(transactions.count, 1)
        let transaction = try XCTUnwrap(transactions.first)
        try session.refundTransaction(identifier: transaction.identifier)
        // Wait for the test environment to propagate the revocation, then
        // exercise the foreground entitlement reconciliation.
        for _ in 0..<30 {
            await reopened.refreshEntitlement()
            if !reopened.adsRemoved { break }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        XCTAssertFalse(reopened.adsRemoved)
        XCTAssertTrue(reopened.mayRequestAds)
    }
}

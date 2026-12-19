import Combine
import Foundation
import StoreKit

@MainActor
final class PurchaseManager: ObservableObject {
    // Existing App Store Connect non-consumable; never create a second SKU.
    static let removeAdsProductID = "com.killjoy00.ultttt.remove_ads"

    enum Entitlement: Equatable {
        case checking, notOwned, owned
    }

    @Published private(set) var entitlement: Entitlement = .checking
    @Published private(set) var product: Product?
    @Published private(set) var isLoadingProduct = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var isRestoring = false
    @Published private(set) var statusMessage: String?
    @Published var errorMessage: String?

    var adsRemoved: Bool { entitlement == .owned }
    // No banner request before the initial entitlement check finishes.
    var mayRequestAds: Bool { entitlement == .notOwned }
    var isBusy: Bool { isPurchasing || isRestoring }

    private var transactionUpdates: Task<Void, Never>?
    private var refreshGeneration = 0

    init() {
        transactionUpdates = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                // Ignore other products, and never finish unverified transactions.
                guard case .verified(let transaction) = result,
                      transaction.productID == Self.removeAdsProductID,
                      transaction.productType == .nonConsumable else { continue }
                await self.accept(transaction)
            }
        }
    }

    deinit { transactionUpdates?.cancel() }

    func prepare() async {
        await refreshEntitlement()
        await loadProduct()
    }

    func loadProduct() async {
        guard !isLoadingProduct, !isBusy else { return }
        isLoadingProduct = true
        defer { isLoadingProduct = false }
        errorMessage = nil
        do {
            product = try await Product.products(for: [Self.removeAdsProductID])
                .first { $0.id == Self.removeAdsProductID && $0.type == .nonConsumable }
        } catch {
            product = nil
            errorMessage = "Couldn't load the App Store purchase. Please try again."
        }
    }

    func refreshEntitlement() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        var owned = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == Self.removeAdsProductID,
               transaction.productType == .nonConsumable,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        // A delayed foreground check must not overwrite a newer purchase/refund.
        guard generation == refreshGeneration else { return }
        entitlement = owned ? .owned : .notOwned
    }

    private func accept(_ transaction: Transaction) async {
        // Invalidate in-flight snapshots and deliver a verified purchase before
        // finishing it. Refunds are rechecked against current entitlements.
        refreshGeneration += 1
        if transaction.revocationDate == nil {
            entitlement = .owned
            statusMessage = nil
        }
        await transaction.finish()
        await refreshEntitlement()
    }

    func buyRemoveAds() async {
        guard let product, product.id == Self.removeAdsProductID,
              product.type == .nonConsumable, entitlement == .notOwned, !isBusy else { return }
        isPurchasing = true
        errorMessage = nil
        statusMessage = nil
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification,
                      transaction.productID == Self.removeAdsProductID,
                      transaction.productType == .nonConsumable else {
                    errorMessage = "The App Store couldn't verify this purchase."
                    return
                }
                await accept(transaction)
            case .pending:
                statusMessage = "Purchase pending. Ads will be removed after Apple approves it."
            case .userCancelled:
                break
            @unknown default:
                errorMessage = "Purchase not completed. Please try again."
            }
        } catch {
            errorMessage = "Couldn't complete the purchase. Please try again."
        }
    }

    func restorePurchases() async {
        guard !isBusy else { return }
        isRestoring = true
        errorMessage = nil
        statusMessage = nil
        defer { isRestoring = false }
        do {
            try await AppStore.sync() // Only in response to the player's explicit tap.
            await refreshEntitlement()
            statusMessage = adsRemoved ? "Purchase restored." : "No previous Remove Ads purchase was found."
        } catch {
            errorMessage = "Couldn't restore purchases. Please try again."
        }
    }
}

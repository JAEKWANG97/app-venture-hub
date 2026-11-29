import Foundation
import Observation
import StoreKit

/// StoreKit 2 manager for the single one-time **Non-Consumable** Pro unlock.
///
/// - No subscriptions, no server, no receipt-validation backend: entitlements are read from
///   `Transaction.currentEntitlements`, whose JWS signatures StoreKit verifies on-device
///   (works offline from the cached, signed transaction store).
/// - Listens to `Transaction.updates` for purchases made on other devices, Ask to Buy
///   approvals, refunds and revocations.
@MainActor
@Observable
final class StoreManager {
    static let proProductID = "com.jaekwang.tradeinvoice.pro"
    /// Shown only while the localized StoreKit price is loading.
    static let fallbackDisplayPrice = "$19.99"
    private static let cachedProKey = "store.cachedIsPro"

    enum PurchaseState: Equatable {
        case idle
        case purchasing
        case pending          // Ask to Buy / SCA
        case purchased
        case failed(String)
    }

    private(set) var proProduct: Product?
    private(set) var isPro: Bool
    private(set) var purchaseState: PurchaseState = .idle
    private(set) var isRestoring = false
    private(set) var lastMessage: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults

    /// Localized price from StoreKit, e.g. "$19.99", "₩6,600".
    var displayPrice: String { proProduct?.displayPrice ?? Self.fallbackDisplayPrice }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Optimistic cache for instant UI on cold start; the verified entitlement check below
        // is authoritative and corrects it within milliseconds.
        self.isPro = defaults.bool(forKey: Self.cachedProKey)
        updatesTask = listenForTransactionUpdates()
        Task { await self.bootstrap() }
    }

    func bootstrap() async {
        await loadProducts()
        await refreshEntitlements()
    }

    func loadProducts() async {
        do {
            let products = try await Product.products(for: [Self.proProductID])
            proProduct = products.first { $0.id == Self.proProductID }
        } catch {
            // Offline or StoreKit unavailable: keep the fallback price silently.
            // Entitlements still resolve offline from the signed local transaction cache.
        }
    }

    /// Recomputes `isPro` from verified, non-revoked current entitlements.
    func refreshEntitlements() async {
        var entitled = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == Self.proProductID, transaction.revocationDate == nil {
                entitled = true
            }
        }
        setPro(entitled)
    }

    /// Starts the one-time purchase. Returns `true` when Pro is unlocked.
    @discardableResult
    func purchase() async -> Bool {
        if proProduct == nil { await loadProducts() }
        guard let product = proProduct else {
            purchaseState = .failed(String(localized: "The App Store is unavailable. Please try again later."))
            return false
        }
        purchaseState = .purchasing
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await transaction.finish()
                await refreshEntitlements()
                purchaseState = isPro ? .purchased : .idle
                return isPro
            case .pending:
                purchaseState = .pending
                return false
            case .userCancelled:
                purchaseState = .idle
                return false
            @unknown default:
                purchaseState = .idle
                return false
            }
        } catch {
            purchaseState = .failed(error.localizedDescription)
            return false
        }
    }

    /// "Restore Purchase": syncs with the App Store (may prompt for sign-in), then re-reads entitlements.
    func restorePurchases() async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
        } catch {
            lastMessage = error.localizedDescription
        }
        await refreshEntitlements()
        lastMessage = isPro
            ? String(localized: "Pro restored. Thank you!")
            : String(localized: "No previous purchase was found for this Apple ID.")
    }

    func clearMessage() {
        lastMessage = nil
        if case .failed = purchaseState { purchaseState = .idle }
    }

    // MARK: - Private

    private func listenForTransactionUpdates() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self.refreshEntitlements()
            }
        }
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value):
            return value
        case .unverified(_, let error):
            throw error
        }
    }

    private func setPro(_ value: Bool) {
        isPro = value
        defaults.set(value, forKey: Self.cachedProKey)
    }
}

import Combine
import LightMeterCore
import StoreKit

/// Purchase state derived from StoreKit, never from a persisted app flag.
@MainActor
final class ProStore: ObservableObject {
    static let productID = ProAccess.productID

    @Published private(set) var hasPro = false
    @Published private(set) var product: Product?
    @Published private(set) var isBusy = false
    @Published private(set) var hasLoaded = false
    @Published private(set) var message: String?

    private var updates: Task<Void, Never>?
    private var entitlementRevision: UInt = 0

    init(observeTransactions: Bool = true) {
        guard observeTransactions else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled else { return }
                guard let self else { return }
                await self.processUpdate(result)
            }
        }
    }

    deinit {
        updates?.cancel()
    }

    func load() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        message = nil
        await refreshEntitlements()
        do {
            let products = try await Product.products(for: [Self.productID])
            guard !Task.isCancelled else { return }
            product = products.first { $0.id == Self.productID && $0.type == .nonConsumable }
            hasLoaded = true
        } catch {
            guard !Task.isCancelled else { return }
            product = nil
            hasLoaded = true
        }
    }

    func purchase() async {
        guard ProAccess.canPurchase(hasPro: hasPro, productAvailable: product != nil, busy: isBusy),
              let product else { return }
        isBusy = true
        defer { isBusy = false }
        message = nil

        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result,
                      Self.isProTransaction(transaction) else {
                    message = "The purchase could not be verified."
                    return
                }
                await refreshEntitlements()
                await transaction.finish()
                message = hasPro ? "Pro is unlocked." : "Pro is not available for this transaction."
            case .pending:
                message = "The purchase is pending approval."
            case .userCancelled:
                break
            @unknown default:
                message = "The purchase did not complete."
            }
        } catch {
            guard !Task.isCancelled else { return }
            message = "The purchase did not complete. Try again."
        }
    }

    /// Only invoke from an explicit Restore Purchases action because sync may prompt for sign-in.
    func restore() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        message = nil

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            message = hasPro ? "Pro was restored." : "No Pro purchase was found."
        } catch {
            guard !Task.isCancelled else { return }
            message = "Purchases could not be restored. Try again."
        }
    }

    func refreshEntitlements() async {
        entitlementRevision &+= 1
        let revision = entitlementRevision
        var entitled = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               ProAccess.grantsAccess(productID: transaction.productID,
                                      nonConsumable: transaction.productType == .nonConsumable,
                                      verified: true, revoked: transaction.revocationDate != nil) {
                entitled = true
                break
            }
        }
        // A refund or other subsequent transaction refresh must win over an older snapshot.
        guard !Task.isCancelled, revision == entitlementRevision else { return }
        hasPro = entitled
    }

    private func processUpdate(_ result: VerificationResult<Transaction>) async {
        // Nothing is granted or finished if the transaction cannot be verified.
        guard case .verified(let transaction) = result,
              Self.isProTransaction(transaction) else { return }
        if transaction.revocationDate != nil {
            hasPro = false
            message = nil
        }
        await refreshEntitlements()
        await transaction.finish()
    }

    private static func isProTransaction(_ transaction: Transaction) -> Bool {
        transaction.productID == productID && transaction.productType == .nonConsumable
    }
}

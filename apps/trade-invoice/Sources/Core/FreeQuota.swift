import Foundation

/// Free tier: the first `limit` created documents (estimates or invoices) are free.
/// Converting an estimate into its invoice is free (same job). Deleting does not refund.
public struct FreeQuota: Equatable, Sendable {
    public static let defaultLimit = 5
    public let limit: Int
    public private(set) var used: Int

    public init(used: Int, limit: Int = FreeQuota.defaultLimit) {
        self.limit = limit
        self.used = max(0, used)
    }

    public var remaining: Int { max(0, limit - used) }

    public func canCreate(isPro: Bool) -> Bool { isPro || used < limit }

    /// Records a newly created document. Returns false (and records nothing) when blocked.
    @discardableResult
    public mutating func recordCreation(isPro: Bool) -> Bool {
        guard canCreate(isPro: isPro) else { return false }
        if !isPro { used += 1 }
        return true
    }
}

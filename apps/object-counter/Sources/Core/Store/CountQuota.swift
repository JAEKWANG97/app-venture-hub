import Foundation

/// What the one-time Pro purchase unlocks.
public enum ProFeature: String, CaseIterable, Identifiable, Sendable {
    case unlimitedCounts
    case csvExport

    public var id: String { rawValue }
}

public enum PaywallPolicy {
    /// Returns the feature to sell when an action is blocked, or `nil` when allowed.
    public static func gate(_ feature: ProFeature, isPro: Bool, remainingFreeCounts: Int) -> ProFeature? {
        if isPro { return nil }
        switch feature {
        case .unlimitedCounts: return remainingFreeCounts > 0 ? nil : .unlimitedCounts
        case .csvExport: return .csvExport
        }
    }
}

/// Lifetime free allowance: 10 saved photo counts. Built-in sample photos never count.
/// Persists in `UserDefaults`; plain class (no Observation) so it also runs on Linux.
public final class CountQuota {
    public static let freeLimit = 10
    public static let usedKey = "quota.countsUsed"

    private let defaults: UserDefaults
    public let limit: Int
    public private(set) var used: Int

    public init(defaults: UserDefaults = .standard, limit: Int = CountQuota.freeLimit) {
        self.defaults = defaults
        self.limit = max(0, limit)
        self.used = max(0, defaults.integer(forKey: Self.usedKey))
    }

    public var remaining: Int { max(0, limit - used) }

    public func canSaveCount(isPro: Bool, isSample: Bool) -> Bool {
        isPro || isSample || remaining > 0
    }

    /// Records one saved count. Returns `false` when blocked (show the paywall).
    @discardableResult
    public func recordSavedCount(isPro: Bool, isSample: Bool) -> Bool {
        if isPro || isSample { return true }
        guard remaining > 0 else { return false }
        used += 1
        defaults.set(used, forKey: Self.usedKey)
        return true
    }

    public func reset() {
        used = 0
        defaults.removeObject(forKey: Self.usedKey)
    }
}

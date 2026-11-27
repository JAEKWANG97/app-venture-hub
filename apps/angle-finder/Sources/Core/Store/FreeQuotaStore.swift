import Foundation
import Observation

/// Tracks the 3 free gallery photo measurements. The 4th import triggers the paywall.
///
/// The built-in sample photo never consumes quota, so App Review can test measuring
/// without granting photo-library access or paying.
@Observable
public final class FreeQuotaStore {
    public static let freeLimit = 3
    public static let usedCountKey = "quota.photoMeasurementsUsed"

    @ObservationIgnored private let defaults: UserDefaults
    public let limit: Int
    public private(set) var usedCount: Int

    public init(defaults: UserDefaults = .standard, limit: Int = FreeQuotaStore.freeLimit) {
        self.defaults = defaults
        self.limit = max(0, limit)
        self.usedCount = max(0, defaults.integer(forKey: Self.usedCountKey))
    }

    public var remainingFreeCount: Int { max(0, limit - usedCount) }

    public func canMeasurePhoto(isPro: Bool) -> Bool {
        isPro || remainingFreeCount > 0
    }

    /// Records a new gallery photo measurement. Pro users never consume quota.
    /// - Returns: `false` when the free quota is exhausted (caller should show the paywall).
    @discardableResult
    public func recordPhotoMeasurement(isPro: Bool) -> Bool {
        if isPro { return true }
        guard remainingFreeCount > 0 else { return false }
        usedCount += 1
        defaults.set(usedCount, forKey: Self.usedCountKey)
        return true
    }

    /// Debug / test helper.
    public func reset() {
        usedCount = 0
        defaults.removeObject(forKey: Self.usedCountKey)
    }
}

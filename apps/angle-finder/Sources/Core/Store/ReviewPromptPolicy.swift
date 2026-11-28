import Foundation
import Observation

/// Decides when to call SwiftUI's native `requestReview`.
///
/// Rules: never on launch; only after ≥ 2 completed measurements; at most once per
/// app version and at most once per session. (iOS additionally caps prompts to 3/year.)
@Observable
public final class ReviewPromptPolicy {
    public static let minimumCompletedMeasurements = 2

    public enum Keys {
        public static let completedMeasurements = "review.completedMeasurements"
        public static let lastPromptedVersion = "review.lastPromptedVersion"
    }

    @ObservationIgnored private let defaults: UserDefaults
    public let appVersion: String
    public private(set) var completedMeasurements: Int
    public private(set) var hasPromptedThisSession = false

    public init(defaults: UserDefaults = .standard, appVersion: String) {
        self.defaults = defaults
        self.appVersion = appVersion
        self.completedMeasurements = max(0, defaults.integer(forKey: Keys.completedMeasurements))
    }

    public var lastPromptedVersion: String? {
        defaults.string(forKey: Keys.lastPromptedVersion)
    }

    public var isEligible: Bool {
        completedMeasurements >= Self.minimumCompletedMeasurements
            && !hasPromptedThisSession
            && lastPromptedVersion != appVersion
    }

    public func recordCompletedMeasurement() {
        completedMeasurements += 1
        defaults.set(completedMeasurements, forKey: Keys.completedMeasurements)
    }

    public func markPrompted() {
        hasPromptedThisSession = true
        defaults.set(appVersion, forKey: Keys.lastPromptedVersion)
    }

    /// Records a completed measurement and returns `true` exactly when the caller should
    /// invoke `requestReview()` now (and marks it as prompted).
    @discardableResult
    public func recordMeasurementAndCheckEligibility() -> Bool {
        recordCompletedMeasurement()
        guard isEligible else { return false }
        markPrompted()
        return true
    }
}

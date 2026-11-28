import Foundation
import Observation

/// Remembers whether the first-run welcome tour has been completed.
///
/// The stored value is the *tour version* the user finished. Bumping
/// `currentVersion` (only when the tour content changes materially) shows the tour once
/// more; leaving it alone keeps returning users out of the way.
@Observable
public final class OnboardingStore {
    public static let currentVersion = 1
    public static let completedVersionKey = "onboarding.completedVersion"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let requiredVersion: Int
    public private(set) var completedVersion: Int

    public init(
        defaults: UserDefaults = .standard,
        requiredVersion: Int = OnboardingStore.currentVersion
    ) {
        self.defaults = defaults
        self.requiredVersion = requiredVersion
        self.completedVersion = max(0, defaults.integer(forKey: Self.completedVersionKey))
    }

    /// `true` once the user finished (or skipped) the tour for the required version.
    public var hasCompleted: Bool { completedVersion >= requiredVersion }

    /// Marks the tour as done (called for both "Get Started" and "Skip").
    public func complete() {
        completedVersion = requiredVersion
        defaults.set(completedVersion, forKey: Self.completedVersionKey)
    }

    /// Shows the tour again (Settings → Show Welcome Tour).
    public func reset() {
        completedVersion = 0
        defaults.removeObject(forKey: Self.completedVersionKey)
    }
}

/// Page navigation for the welcome tour (pure logic, no UI).
public struct OnboardingFlow: Equatable {
    public let pageCount: Int
    public private(set) var index: Int

    public init(pageCount: Int, startIndex: Int = 0) {
        self.pageCount = max(1, pageCount)
        self.index = min(max(0, startIndex), self.pageCount - 1)
    }

    public var isFirstPage: Bool { index == 0 }
    public var isLastPage: Bool { index == pageCount - 1 }

    /// Moves forward. Returns `true` when already on the last page, i.e. the tour is finished.
    @discardableResult
    public mutating func advance() -> Bool {
        if isLastPage { return true }
        index += 1
        return false
    }

    public mutating func goBack() {
        index = max(0, index - 1)
    }

    /// Follows a swipe/selection binding while keeping the index in range.
    public mutating func select(_ newIndex: Int) {
        index = min(max(0, newIndex), pageCount - 1)
    }
}

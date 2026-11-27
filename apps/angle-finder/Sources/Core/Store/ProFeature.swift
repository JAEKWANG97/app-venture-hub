import Foundation

/// Every capability gated behind the single $4.99 one-time Pro unlock.
///
/// Always free (never gated): live camera protractor, degree (°) readout, freeze frame,
/// inclinometer / bubble level with haptics, and the first 3 gallery photo measurements.
public enum ProFeature: String, CaseIterable, Identifiable, Codable, Sendable {
    /// 4th and later gallery photo measurements.
    case unlimitedPhotoMeasurements
    /// Saving / applying a zero-calibration reference.
    case zeroCalibration
    /// Radians and % slope units.
    case advancedUnits
    /// Reflex angle (360° − θ).
    case reflexAngle
    /// High-resolution, watermark-free annotated image save/share.
    case export

    public var id: String { rawValue }

    /// Whether the feature is available for the given entitlement state.
    public func isUnlocked(isPro: Bool) -> Bool { isPro }

    /// The feature required to display a unit, or `nil` when the unit is free (degrees).
    public static func required(for unit: AngleUnit) -> ProFeature? {
        unit.requiresPro ? .advancedUnits : nil
    }
}

/// Central place for "should the paywall appear?" decisions.
/// The paywall is contextual only — it is never shown on launch.
public enum PaywallPolicy {
    /// Returns the feature that should trigger the paywall, or `nil` if the action may proceed.
    public static func gate(_ feature: ProFeature, isPro: Bool) -> ProFeature? {
        feature.isUnlocked(isPro: isPro) ? nil : feature
    }

    /// Effective unit to display: free users always see degrees.
    public static func effectiveUnit(preferred: AngleUnit, isPro: Bool) -> AngleUnit {
        preferred.requiresPro && !isPro ? .degrees : preferred
    }
}

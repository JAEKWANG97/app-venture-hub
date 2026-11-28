import Foundation
import Observation

/// Persists the user's "Zero Calibration" reference (Pro feature).
///
/// Calibrating stores the *current* raw reading as the offset, so the same physical
/// orientation reads 0° afterwards (e.g. calibrating on a slightly uneven workbench).
@Observable
public final class CalibrationStore {
    public enum Keys {
        public static let rollOffset = "calibration.rollOffset"
        public static let pitchOffset = "calibration.pitchOffset"
        public static let isCalibrated = "calibration.isCalibrated"
    }

    @ObservationIgnored private let defaults: UserDefaults

    public private(set) var rollOffset: Double
    public private(set) var pitchOffset: Double
    public private(set) var isCalibrated: Bool

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.rollOffset = defaults.double(forKey: Keys.rollOffset)
        self.pitchOffset = defaults.double(forKey: Keys.pitchOffset)
        self.isCalibrated = defaults.bool(forKey: Keys.isCalibrated)
    }

    /// Saves the current raw roll/pitch (degrees) as the new zero reference.
    public func calibrate(currentRoll: Double, currentPitch: Double) {
        guard currentRoll.isFinite, currentPitch.isFinite else { return }
        rollOffset = AngleMath.signedNormalized(degrees: currentRoll)
        pitchOffset = AngleMath.signedNormalized(degrees: currentPitch)
        isCalibrated = true
        persist()
    }

    /// Applies the stored offsets to a raw reading. Results are wrapped to `(-180, 180]`.
    public func apply(roll: Double, pitch: Double) -> (roll: Double, pitch: Double) {
        guard isCalibrated else { return (roll, pitch) }
        return (
            AngleMath.signedNormalized(degrees: roll - rollOffset),
            AngleMath.signedNormalized(degrees: pitch - pitchOffset)
        )
    }

    /// Clears calibration (always free).
    public func reset() {
        rollOffset = 0
        pitchOffset = 0
        isCalibrated = false
        defaults.removeObject(forKey: Keys.rollOffset)
        defaults.removeObject(forKey: Keys.pitchOffset)
        defaults.removeObject(forKey: Keys.isCalibrated)
    }

    private func persist() {
        defaults.set(rollOffset, forKey: Keys.rollOffset)
        defaults.set(pitchOffset, forKey: Keys.pitchOffset)
        defaults.set(isCalibrated, forKey: Keys.isCalibrated)
    }
}

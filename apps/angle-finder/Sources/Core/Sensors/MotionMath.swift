import Foundation

/// Gravity vector in device coordinates (units of g), as reported by `CMDeviceMotion.gravity`.
/// Device axes: +X right, +Y toward the top edge, +Z out of the screen.
public struct GravityVector: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public var magnitude: Double { (x * x + y * y + z * z).squareRoot() }
}

/// Exponential-moving-average low-pass filter: `y += α · (x − y)`.
/// `α = 0.18` at 60 Hz removes hand jitter while staying responsive (~90 ms time constant).
public struct LowPassFilter: Equatable, Sendable {
    public static let defaultAlpha: Double = 0.18

    public let alpha: Double
    public private(set) var value: Double?

    public init(alpha: Double = LowPassFilter.defaultAlpha) {
        self.alpha = min(1, max(0, alpha))
    }

    @discardableResult
    public mutating func update(_ sample: Double) -> Double {
        guard sample.isFinite else { return value ?? 0 }
        guard let current = value else {
            value = sample
            return sample
        }
        let next = current + alpha * (sample - current)
        value = next
        return next
    }

    /// Angle-aware update that filters across the ±180° seam without spinning.
    @discardableResult
    public mutating func updateAngle(_ degrees: Double) -> Double {
        guard let current = value else { return update(degrees) }
        let delta = AngleMath.signedNormalized(degrees: degrees - current)
        let next = AngleMath.signedNormalized(degrees: current + alpha * delta)
        value = next
        return next
    }

    public mutating func reset() { value = nil }
}

/// Pure tilt math derived from gravity.
public enum TiltMath {
    /// Device is considered lying flat when gravity is mostly along Z.
    public static let flatThreshold: Double = 0.8

    public static func isFlat(_ g: GravityVector) -> Bool {
        let m = g.magnitude
        guard m > 0 else { return false }
        return abs(g.z / m) >= flatThreshold
    }

    /// Roll & pitch in degrees.
    ///
    /// - Upright (side tilt / edge level): `roll` is the in-plane rotation of the device
    ///   (0° when held perfectly upright in portrait, ±90° in landscape); `pitch` is the
    ///   forward/back lean of the screen.
    /// - Flat (bubble level): `roll` is the tilt around the Y axis, `pitch` around X.
    public static func rollPitch(from g: GravityVector) -> (roll: Double, pitch: Double) {
        let m = g.magnitude
        guard m > 0 else { return (0, 0) }
        let x = g.x / m, y = g.y / m, z = g.z / m
        if isFlat(g) {
            return (
                AngleMath.degrees(fromRadians: asin(max(-1, min(1, x)))),
                AngleMath.degrees(fromRadians: asin(max(-1, min(1, y))))
            )
        }
        return (
            AngleMath.degrees(fromRadians: atan2(x, -y)),
            AngleMath.degrees(fromRadians: asin(max(-1, min(1, -z))))
        )
    }

    /// Bubble offset (`-1...1` per axis) for a flat bubble level with a given full-scale tilt.
    public static func bubbleOffset(roll: Double, pitch: Double, fullScaleDegrees: Double = 15) -> (x: Double, y: Double) {
        let s = max(0.001, fullScaleDegrees)
        // Bubble floats opposite to gravity: tilt right → bubble moves left.
        return (max(-1, min(1, -roll / s)), max(-1, min(1, pitch / s)))
    }
}

/// Fires once when an angle *enters* a detent (0°/45°/90°…) and re-arms after it leaves
/// by more than the hysteresis band, so haptics never buzz continuously.
public struct DetentTracker: Equatable, Sendable {
    public static let defaultDetents: [Double] = [-180, -135, -90, -45, 0, 45, 90, 135, 180]

    public let detents: [Double]
    public let enterTolerance: Double
    public let exitTolerance: Double
    public private(set) var activeDetent: Double?

    public init(detents: [Double] = DetentTracker.defaultDetents, enterTolerance: Double = 0.5, exitTolerance: Double = 1.5) {
        self.detents = detents
        self.enterTolerance = enterTolerance
        self.exitTolerance = max(enterTolerance, exitTolerance)
    }

    /// Returns the detent that was just entered (fire a haptic), otherwise `nil`.
    public mutating func update(_ angle: Double) -> Double? {
        if let active = activeDetent {
            if abs(angle - active) <= exitTolerance { return nil }
            activeDetent = nil
        }
        if let hit = AngleMath.nearestDetent(to: angle, targets: detents, tolerance: enterTolerance) {
            activeDetent = hit
            return hit
        }
        return nil
    }
}

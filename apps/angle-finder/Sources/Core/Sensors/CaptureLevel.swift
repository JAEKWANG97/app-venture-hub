import Foundation

/// How far the phone is from level, expressed as a single deviation plus its components.
///
/// "Level" depends on how the phone is held:
/// - **Upright** (camera aimed at a wall / object): the in-plane roll should be a multiple of 90°
///   (portrait or landscape) and the screen should be vertical (pitch 0°).
/// - **Flat** (camera aimed straight down at a table / floor): both axis tilts should be 0°.
public struct DeviceTilt: Equatable, Sendable {
    /// Roll error in degrees, relative to the nearest 90° orientation (−45…45).
    public let rollError: Double
    /// Pitch error in degrees (forward/back lean when upright, X-axis tilt when flat).
    public let pitchError: Double
    public let isFlat: Bool

    public init(rollError: Double, pitchError: Double, isFlat: Bool) {
        self.rollError = rollError
        self.pitchError = pitchError
        self.isFlat = isFlat
    }

    /// Combined deviation from level in degrees (always ≥ 0).
    public var total: Double { (rollError * rollError + pitchError * pitchError).squareRoot() }

    public var status: LevelStatus { LevelStatus(deviation: total) }
}

public enum LevelStatus: Equatable, Sendable {
    /// Within `CaptureLevel.levelThreshold` of level (green).
    case level
    /// Slightly off, but measurements are still trustworthy (yellow).
    case slight
    /// Beyond `CaptureLevel.warningThreshold`: measured angles may be skewed (orange/red).
    case skewed

    public init(deviation: Double) {
        if deviation <= CaptureLevel.levelThreshold {
            self = .level
        } else if deviation <= CaptureLevel.warningThreshold {
            self = .slight
        } else {
            self = .skewed
        }
    }
}

/// Pure logic behind the capture-time level indicator and the tilt badge.
public enum CaptureLevel {
    /// Deviation (°) at or below which the phone counts as level (indicator turns green).
    public static let levelThreshold: Double = 0.5
    /// Deviation (°) above which a measurement may be skewed (warning shown).
    public static let warningThreshold: Double = 2.0
    /// Once level, the indicator only leaves "level" beyond this deviation (prevents flicker).
    public static let releaseThreshold: Double = 0.8

    /// Builds a `DeviceTilt` from (calibrated) roll/pitch as produced by `TiltMath.rollPitch`.
    public static func tilt(roll: Double, pitch: Double, isFlat: Bool) -> DeviceTilt {
        let safeRoll = roll.isFinite ? roll : 0
        let safePitch = pitch.isFinite ? pitch : 0
        let rollError: Double
        if isFlat {
            rollError = safeRoll
        } else {
            // Portrait (0°), landscape (±90°) and upside-down (180°) are all valid "level" holds.
            let folded = safeRoll - 90 * (safeRoll / 90).rounded()
            rollError = folded
        }
        return DeviceTilt(rollError: rollError, pitchError: safePitch, isFlat: isFlat)
    }

    /// Whether a measurement taken at this tilt may be skewed.
    public static func shouldWarn(deviation: Double) -> Bool {
        deviation.isFinite && deviation > warningThreshold
    }

    /// Short tilt text such as `1.2°` (one decimal, never `-0.0°`).
    public static func formatDegrees(_ value: Double) -> String {
        let magnitude = abs(value.isFinite ? value : 0)
        let rounded = (magnitude * 10).rounded() / 10
        return String(format: "%.1f°", rounded)
    }

    /// Signed variant for per-axis readouts, e.g. `+1.2°`, `−0.4°`, `0.0°`.
    public static func formatSigned(_ value: Double) -> String {
        let v = value.isFinite ? value : 0
        let rounded = (abs(v) * 10).rounded() / 10
        if rounded == 0 { return "0.0°" }
        return (v < 0 ? "−" : "+") + String(format: "%.1f°", rounded)
    }
}

/// Latches "level" with hysteresis: enters at ≤ 0.5°, leaves only beyond 0.8°.
/// `update` returns `true` exactly when the state *changes to level* (for a single haptic tick).
public struct LevelLatch: Equatable, Sendable {
    public private(set) var isLevel = false

    public init() {}

    @discardableResult
    public mutating func update(deviation: Double) -> Bool {
        guard deviation.isFinite else {
            isLevel = false
            return false
        }
        if isLevel {
            if deviation > CaptureLevel.releaseThreshold { isLevel = false }
            return false
        }
        if deviation <= CaptureLevel.levelThreshold {
            isLevel = true
            return true
        }
        return false
    }

    public mutating func reset() { isLevel = false }
}

/// Where a Photo-tab image came from, and whether a capture-time tilt is available.
public enum PhotoOrigin: Equatable, Sendable {
    /// Imported from the photo library — never has capture-time tilt.
    case library
    /// Built-in sample photo — badge only when a screenshot/demo override is supplied.
    case sample
    /// Still captured with the in-app camera (Camera-tab freeze or another in-app shutter).
    /// `tiltDeviation` is `nil` when motion was unavailable at capture (e.g. Simulator).
    case camera(tiltDeviation: Double?)

    /// Deviation to show on the tilt badge, or `nil` to hide it.
    ///
    /// Library imports never show a badge. Sample photos show one only with a demo override
    /// (Debug screenshot scenes). Camera captures show the recorded tilt, including `0.0°`.
    public func badgeDeviation(sampleDemoOverride: Double? = nil) -> Double? {
        switch self {
        case .library:
            return nil
        case .sample:
            return sampleDemoOverride
        case .camera(let tilt):
            return tilt
        }
    }

    /// Only gallery imports consume the 3 free photo measurements.
    public var consumesGalleryQuota: Bool {
        if case .library = self { return true }
        return false
    }
}

/// Geometry helpers for the on-screen capture-level HUD (pure numbers; no UIKit).
///
/// The HUD is a fixed center reticle. When the phone is upright, a horizon line
/// is counter-rotated by the roll error (so it stays world-horizontal) and lifted
/// by the pitch error. When the phone is flat, `TiltMath.bubbleOffset` is used instead.
public enum CaptureLevelDisplay {
    /// Pitch (°) that maps to a full-radius horizon lift (or bubble travel).
    public static let pitchFullScaleDegrees: Double = 15
    /// Horizon rotation is 1:1 with roll, then clamped so a wild reading can't flip the line.
    public static let maxHorizonRotationDegrees: Double = 45

    /// SwiftUI/UIKit rotation (degrees, clockwise-positive) that keeps the horizon world-level.
    /// Positive roll (right edge down) produces a counterclockwise (negative) rotation.
    public static func horizonRotation(rollError: Double) -> Double {
        if rollError.isNaN { return 0 }
        let rotation = -rollError
        if rotation.isInfinite {
            return rotation > 0 ? maxHorizonRotationDegrees : -maxHorizonRotationDegrees
        }
        return max(-maxHorizonRotationDegrees, min(maxHorizonRotationDegrees, rotation))
    }

    /// Vertical lift of the horizon as a fraction of the reticle radius, in `-1...1`.
    /// Positive pitch raises the line on screen (the caller applies `-fraction * radius` in SwiftUI).
    public static func horizonLiftFraction(
        pitchError: Double,
        fullScaleDegrees: Double = CaptureLevelDisplay.pitchFullScaleDegrees
    ) -> Double {
        let scale = max(0.001, fullScaleDegrees)
        let pitch = pitchError.isFinite ? pitchError : 0
        return max(-1, min(1, pitch / scale))
    }
}

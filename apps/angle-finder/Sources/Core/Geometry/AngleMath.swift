import Foundation

// MARK: - Primitive types (Foundation-only so they build on Linux, macOS and iOS)

/// A 2D point. Used for normalized image coordinates (`0...1`), view points and pixels.
public struct Point2D: Equatable, Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Point2D(x: 0, y: 0)

    public func distance(to other: Point2D) -> Double {
        Vector2D(from: self, to: other).length
    }

    public static func + (lhs: Point2D, rhs: Vector2D) -> Point2D {
        Point2D(x: lhs.x + rhs.dx, y: lhs.y + rhs.dy)
    }

    public static func - (lhs: Point2D, rhs: Point2D) -> Vector2D {
        Vector2D(dx: lhs.x - rhs.x, dy: lhs.y - rhs.y)
    }
}

/// A 2D displacement vector.
public struct Vector2D: Equatable, Hashable, Codable, Sendable {
    public var dx: Double
    public var dy: Double

    public init(dx: Double, dy: Double) {
        self.dx = dx
        self.dy = dy
    }

    public init(from start: Point2D, to end: Point2D) {
        self.init(dx: end.x - start.x, dy: end.y - start.y)
    }

    public var length: Double { (dx * dx + dy * dy).squareRoot() }

    public func dot(_ other: Vector2D) -> Double { dx * other.dx + dy * other.dy }

    /// Z component of the 3D cross product (signed parallelogram area).
    public func cross(_ other: Vector2D) -> Double { dx * other.dy - dy * other.dx }

    public static func * (lhs: Vector2D, rhs: Double) -> Vector2D {
        Vector2D(dx: lhs.dx * rhs, dy: lhs.dy * rhs)
    }
}

// MARK: - Units & snapping

/// Display units for an angle. Degrees are always free; the rest are Pro.
public enum AngleUnit: String, CaseIterable, Codable, Identifiable, Sendable {
    case degrees
    case radians
    case slopePercent

    public var id: String { rawValue }

    /// Degrees (`°`) are never locked behind the paywall.
    public var requiresPro: Bool { self != .degrees }

    public var symbol: String {
        switch self {
        case .degrees: return "°"
        case .radians: return "rad"
        case .slopePercent: return "%"
        }
    }
}

/// Axis an arm snapped to when it is within the snap tolerance.
public enum SnapAxis: String, Equatable, Sendable {
    case horizontal
    case vertical
}

// MARK: - Angle math

public enum AngleMath {
    /// Arms within ±1.5° of horizontal/vertical snap to the axis.
    public static let snapTolerance: Double = 1.5

    /// Below this length (in the input coordinate space) an arm is considered degenerate.
    public static let degenerateLength: Double = 1e-9

    public static func degrees(fromRadians radians: Double) -> Double { radians * 180 / .pi }
    public static func radians(fromDegrees degrees: Double) -> Double { degrees * .pi / 180 }

    /// Normalizes any angle to `[0, 360)`.
    public static func normalized(degrees: Double) -> Double {
        let r = degrees.truncatingRemainder(dividingBy: 360)
        let v = r < 0 ? r + 360 : r
        return v >= 360 ? 0 : v
    }

    /// Normalizes any angle to `(-180, 180]`.
    public static func signedNormalized(degrees: Double) -> Double {
        let v = normalized(degrees: degrees)
        return v > 180 ? v - 360 : v
    }

    /// Interior angle (0°...180°) at `vertex` between the rays towards `armA` and `armB`.
    /// Returns `nil` when either arm has (near) zero length.
    ///
    /// Uses `atan2(|a×b|, a·b)` which is numerically stable near 0° and 180°.
    public static func interiorAngle(vertex: Point2D, armA: Point2D, armB: Point2D) -> Double? {
        let a = Vector2D(from: vertex, to: armA)
        let b = Vector2D(from: vertex, to: armB)
        guard a.length > degenerateLength, b.length > degenerateLength else { return nil }
        let radians = atan2(abs(a.cross(b)), a.dot(b))
        return min(180, max(0, degrees(fromRadians: radians)))
    }

    /// Reflex (outer) angle: `360° − θ`.
    public static func reflexAngle(interior: Double) -> Double {
        360 - interior
    }

    /// Direction of the ray `vertex → arm` in degrees `[0, 360)`, measured counter-clockwise
    /// from +X **as seen on screen** (screen Y grows downward, so Y is flipped).
    public static func direction(from vertex: Point2D, to arm: Point2D) -> Double? {
        let v = Vector2D(from: vertex, to: arm)
        guard v.length > degenerateLength else { return nil }
        return normalized(degrees: degrees(fromRadians: atan2(-v.dy, v.dx)))
    }

    /// Returns the axis the ray `vertex → arm` is within `tolerance` degrees of, if any.
    public static func snapAxis(vertex: Point2D, arm: Point2D, tolerance: Double = snapTolerance) -> SnapAxis? {
        guard let dir = direction(from: vertex, to: arm) else { return nil }
        for target in [0.0, 180.0, 360.0] where abs(dir - target) <= tolerance {
            return .horizontal
        }
        for target in [90.0, 270.0] where abs(dir - target) <= tolerance {
            return .vertical
        }
        return nil
    }

    /// Projects `arm` onto the horizontal/vertical axis through `vertex` when it is within
    /// `tolerance`, preserving the arm length. Must be called in an isotropic space
    /// (view points or image pixels — not normalized coordinates of a non-square image).
    public static func snapped(arm: Point2D, around vertex: Point2D, tolerance: Double = snapTolerance) -> (point: Point2D, axis: SnapAxis?) {
        guard let axis = snapAxis(vertex: vertex, arm: arm, tolerance: tolerance) else {
            return (arm, nil)
        }
        let v = Vector2D(from: vertex, to: arm)
        let length = v.length
        switch axis {
        case .horizontal:
            return (Point2D(x: vertex.x + (v.dx >= 0 ? length : -length), y: vertex.y), .horizontal)
        case .vertical:
            return (Point2D(x: vertex.x, y: vertex.y + (v.dy >= 0 ? length : -length)), .vertical)
        }
    }

    /// Returns the first target angle `value` is within `tolerance` of (used for 0°/45°/90° detents).
    public static func nearestDetent(to value: Double, targets: [Double], tolerance: Double) -> Double? {
        targets.first { abs(value - $0) <= tolerance }
    }

    /// Slope (grade) in percent: `tan θ × 100`, e.g. 45° → 100%, 135° → −100%.
    /// Returns `nil` at/near vertical (±90°) where slope is undefined.
    public static func slopePercent(degrees value: Double) -> Double? {
        var v = signedNormalized(degrees: value)          // (-180, 180]
        if v > 90 { v -= 180 } else if v < -90 { v += 180 } // fold to [-90, 90]
        guard abs(v) < 89.99 else { return nil }
        return tan(radians(fromDegrees: v)) * 100
    }

    /// Converts degrees to the numeric value for a unit (slope may be `nil`).
    public static func value(degrees: Double, in unit: AngleUnit) -> Double? {
        switch unit {
        case .degrees: return degrees
        case .radians: return radians(fromDegrees: degrees)
        case .slopePercent: return slopePercent(degrees: degrees)
        }
    }

    /// Locale-independent formatting, e.g. `"45.0°"`, `"0.785 rad"`, `"100.0%"`, `"∞%"`.
    public static func format(degrees: Double, unit: AngleUnit, fractionDigits: Int? = nil) -> String {
        switch unit {
        case .degrees:
            return fixed(degrees, digits: fractionDigits ?? 1) + "°"
        case .radians:
            return fixed(radians(fromDegrees: degrees), digits: fractionDigits ?? 3) + " rad"
        case .slopePercent:
            guard let slope = slopePercent(degrees: degrees) else { return "∞%" }
            return fixed(slope, digits: fractionDigits ?? 1) + "%"
        }
    }

    /// `String(format:)` with negative-zero suppression (never prints `-0.0`).
    static func fixed(_ value: Double, digits: Int) -> String {
        let scale = pow(10, Double(max(0, digits)))
        var rounded = (value * scale).rounded() / scale
        if rounded == 0 { rounded = 0 } // collapses -0.0
        return String(format: "%.\(max(0, digits))f", rounded)
    }
}

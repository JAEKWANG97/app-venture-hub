import XCTest
import TrueAngleCore

final class MotionMathTests: XCTestCase {
    func testLowPassFilterFirstSampleAndConvergence() {
        var f = LowPassFilter()
        XCTAssertEqual(f.alpha, 0.18)
        XCTAssertEqual(f.update(10), 10)
        XCTAssertEqual(f.update(20), 11.8, accuracy: 1e-12)
        for _ in 0..<200 { f.update(20) }
        XCTAssertEqual(f.value ?? 0, 20, accuracy: 1e-6)
    }

    func testLowPassFilterAngleSeam() {
        var f = LowPassFilter(alpha: 0.5)
        f.updateAngle(179)
        let next = f.updateAngle(-179) // 2° apart across the seam, not 358°
        XCTAssertEqual(abs(next), 180, accuracy: 1e-9)
    }

    func testLowPassIgnoresNaN() {
        var f = LowPassFilter()
        f.update(5)
        XCTAssertEqual(f.update(.nan), 5)
        f.reset()
        XCTAssertNil(f.value)
    }

    func testUprightPortraitIsZeroRoll() {
        let r = TiltMath.rollPitch(from: GravityVector(x: 0, y: -1, z: 0))
        XCTAssertEqual(r.roll, 0, accuracy: 1e-9)
        XCTAssertEqual(r.pitch, 0, accuracy: 1e-9)
        XCTAssertFalse(TiltMath.isFlat(GravityVector(x: 0, y: -1, z: 0)))
    }

    func testUprightTiltedThirtyDegrees() {
        let rad = 30.0 * .pi / 180
        let r = TiltMath.rollPitch(from: GravityVector(x: sin(rad), y: -cos(rad), z: 0))
        XCTAssertEqual(r.roll, 30, accuracy: 1e-9)
    }

    func testFlatDevice() {
        let g = GravityVector(x: 0, y: 0, z: -1)
        XCTAssertTrue(TiltMath.isFlat(g))
        let r = TiltMath.rollPitch(from: g)
        XCTAssertEqual(r.roll, 0, accuracy: 1e-9)
        XCTAssertEqual(r.pitch, 0, accuracy: 1e-9)
        let rad = 5.0 * .pi / 180
        let tilted = TiltMath.rollPitch(from: GravityVector(x: sin(rad), y: 0, z: -cos(rad)))
        XCTAssertEqual(tilted.roll, 5, accuracy: 1e-9)
    }

    func testZeroGravityIsSafe() {
        let r = TiltMath.rollPitch(from: GravityVector(x: 0, y: 0, z: 0))
        XCTAssertEqual(r.roll, 0)
        XCTAssertFalse(TiltMath.isFlat(GravityVector(x: 0, y: 0, z: 0)))
    }

    func testBubbleOffsetClamps() {
        let b = TiltMath.bubbleOffset(roll: 30, pitch: -7.5, fullScaleDegrees: 15)
        XCTAssertEqual(b.x, -1)
        XCTAssertEqual(b.y, -0.5, accuracy: 1e-12)
    }

    func testDetentTrackerFiresOnceWithHysteresis() {
        var t = DetentTracker()
        XCTAssertNil(t.update(10))
        XCTAssertEqual(t.update(44.8), 45)
        XCTAssertNil(t.update(45.2), "Still inside detent: no repeat haptic")
        XCTAssertNil(t.update(46.0), "Inside exit band")
        XCTAssertNil(t.update(50))
        XCTAssertEqual(t.update(45.1), 45, "Re-armed after leaving")
        XCTAssertEqual(t.update(0.3), 0)
        XCTAssertEqual(t.update(89.9), 90)
    }
}

final class ProGatingTests: XCTestCase {
    func testAllProFeaturesLockedForFreeUsers() {
        for feature in ProFeature.allCases {
            XCTAssertFalse(feature.isUnlocked(isPro: false))
            XCTAssertTrue(feature.isUnlocked(isPro: true))
            XCTAssertEqual(PaywallPolicy.gate(feature, isPro: false), feature)
            XCTAssertNil(PaywallPolicy.gate(feature, isPro: true))
        }
    }

    func testDegreesAreAlwaysFree() {
        XCTAssertNil(ProFeature.required(for: .degrees))
        XCTAssertEqual(ProFeature.required(for: .radians), .advancedUnits)
        XCTAssertEqual(PaywallPolicy.effectiveUnit(preferred: .radians, isPro: false), .degrees)
        XCTAssertEqual(PaywallPolicy.effectiveUnit(preferred: .slopePercent, isPro: true), .slopePercent)
        XCTAssertEqual(PaywallPolicy.effectiveUnit(preferred: .degrees, isPro: false), .degrees)
    }
}

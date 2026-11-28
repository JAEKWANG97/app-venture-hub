import XCTest
import TrueAngleCore

final class AngleMathTests: XCTestCase {
    private let accuracy = 1e-9

    // MARK: Interior / reflex

    func testRightAngle() throws {
        let angle = try XCTUnwrap(AngleMath.interiorAngle(vertex: .zero, armA: Point2D(x: 1, y: 0), armB: Point2D(x: 0, y: 1)))
        XCTAssertEqual(angle, 90, accuracy: accuracy)
    }

    func testFortyFiveDegrees() throws {
        let angle = try XCTUnwrap(AngleMath.interiorAngle(vertex: .zero, armA: Point2D(x: 10, y: 0), armB: Point2D(x: 3, y: 3)))
        XCTAssertEqual(angle, 45, accuracy: accuracy)
    }

    func testArmOrderDoesNotMatter() throws {
        let v = Point2D(x: 2, y: 5)
        let a = Point2D(x: 9, y: 1)
        let b = Point2D(x: -4, y: 7)
        let ab = try XCTUnwrap(AngleMath.interiorAngle(vertex: v, armA: a, armB: b))
        let ba = try XCTUnwrap(AngleMath.interiorAngle(vertex: v, armA: b, armB: a))
        XCTAssertEqual(ab, ba, accuracy: accuracy)
    }

    func testStraightAndZeroAngles() throws {
        XCTAssertEqual(try XCTUnwrap(AngleMath.interiorAngle(vertex: .zero, armA: Point2D(x: 1, y: 0), armB: Point2D(x: -3, y: 0))), 180, accuracy: accuracy)
        XCTAssertEqual(try XCTUnwrap(AngleMath.interiorAngle(vertex: .zero, armA: Point2D(x: 1, y: 0), armB: Point2D(x: 5, y: 0))), 0, accuracy: accuracy)
    }

    func testInteriorAngleAlwaysWithinZeroTo180() {
        for i in 0..<360 {
            let rad = Double(i) * .pi / 180
            let angle = AngleMath.interiorAngle(vertex: .zero, armA: Point2D(x: 1, y: 0), armB: Point2D(x: cos(rad), y: sin(rad)))!
            XCTAssertGreaterThanOrEqual(angle, 0)
            XCTAssertLessThanOrEqual(angle, 180)
            let expected = i <= 180 ? Double(i) : Double(360 - i)
            XCTAssertEqual(angle, expected, accuracy: 1e-7, "i=\(i)")
        }
    }

    func testDegenerateArmReturnsNil() {
        XCTAssertNil(AngleMath.interiorAngle(vertex: Point2D(x: 1, y: 1), armA: Point2D(x: 1, y: 1), armB: Point2D(x: 2, y: 2)))
        XCTAssertNil(AngleMath.interiorAngle(vertex: .zero, armA: Point2D(x: 1, y: 0), armB: .zero))
    }

    func testReflexAngle() {
        XCTAssertEqual(AngleMath.reflexAngle(interior: 90), 270, accuracy: accuracy)
        XCTAssertEqual(AngleMath.reflexAngle(interior: 0), 360, accuracy: accuracy)
        XCTAssertEqual(AngleMath.reflexAngle(interior: 180), 180, accuracy: accuracy)
        XCTAssertEqual(AngleMath.reflexAngle(interior: 37.5), 322.5, accuracy: accuracy)
    }

    // MARK: Normalization & direction

    func testNormalization() {
        XCTAssertEqual(AngleMath.normalized(degrees: -90), 270, accuracy: accuracy)
        XCTAssertEqual(AngleMath.normalized(degrees: 720), 0, accuracy: accuracy)
        XCTAssertEqual(AngleMath.normalized(degrees: 361), 1, accuracy: accuracy)
        XCTAssertEqual(AngleMath.signedNormalized(degrees: 270), -90, accuracy: accuracy)
        XCTAssertEqual(AngleMath.signedNormalized(degrees: 180), 180, accuracy: accuracy)
        XCTAssertEqual(AngleMath.signedNormalized(degrees: -181), 179, accuracy: accuracy)
    }

    func testDirectionUsesScreenCoordinates() throws {
        // Screen Y grows downward: a point "above" the vertex has smaller y → 90°.
        XCTAssertEqual(try XCTUnwrap(AngleMath.direction(from: .zero, to: Point2D(x: 0, y: -1))), 90, accuracy: accuracy)
        XCTAssertEqual(try XCTUnwrap(AngleMath.direction(from: .zero, to: Point2D(x: -1, y: 0))), 180, accuracy: accuracy)
        XCTAssertEqual(try XCTUnwrap(AngleMath.direction(from: .zero, to: Point2D(x: 0, y: 1))), 270, accuracy: accuracy)
        XCTAssertNil(AngleMath.direction(from: .zero, to: .zero))
    }

    func testRadianDegreeRoundTrip() {
        XCTAssertEqual(AngleMath.radians(fromDegrees: 180), .pi, accuracy: accuracy)
        XCTAssertEqual(AngleMath.degrees(fromRadians: .pi / 2), 90, accuracy: accuracy)
        XCTAssertEqual(AngleMath.degrees(fromRadians: AngleMath.radians(fromDegrees: 33.3)), 33.3, accuracy: accuracy)
    }

    // MARK: Snapping (±1.5°)

    private func point(atDegrees d: Double, length: Double = 100, from v: Point2D = .zero) -> Point2D {
        let r = d * .pi / 180
        return Point2D(x: v.x + cos(r) * length, y: v.y - sin(r) * length) // screen coords
    }

    func testSnapAxisWithinTolerance() {
        XCTAssertEqual(AngleMath.snapAxis(vertex: .zero, arm: point(atDegrees: 1.4)), .horizontal)
        XCTAssertEqual(AngleMath.snapAxis(vertex: .zero, arm: point(atDegrees: -1.4)), .horizontal)
        XCTAssertEqual(AngleMath.snapAxis(vertex: .zero, arm: point(atDegrees: 178.6)), .horizontal)
        XCTAssertEqual(AngleMath.snapAxis(vertex: .zero, arm: point(atDegrees: 91.2)), .vertical)
        XCTAssertEqual(AngleMath.snapAxis(vertex: .zero, arm: point(atDegrees: 268.7)), .vertical)
    }

    func testNoSnapOutsideTolerance() {
        XCTAssertNil(AngleMath.snapAxis(vertex: .zero, arm: point(atDegrees: 1.6)))
        XCTAssertNil(AngleMath.snapAxis(vertex: .zero, arm: point(atDegrees: 45)))
        XCTAssertNil(AngleMath.snapAxis(vertex: .zero, arm: point(atDegrees: 88.4)))
    }

    func testSnappedPreservesLengthAndAlignsAxis() {
        let v = Point2D(x: 50, y: 80)
        let arm = point(atDegrees: 1.2, length: 120, from: v)
        let result = AngleMath.snapped(arm: arm, around: v)
        XCTAssertEqual(result.axis, .horizontal)
        XCTAssertEqual(result.point.y, v.y, accuracy: accuracy)
        XCTAssertEqual(result.point.distance(to: v), 120, accuracy: 1e-9)

        let vert = AngleMath.snapped(arm: point(atDegrees: 269, length: 40, from: v), around: v)
        XCTAssertEqual(vert.axis, .vertical)
        XCTAssertEqual(vert.point.x, v.x, accuracy: accuracy)
        XCTAssertGreaterThan(vert.point.y, v.y) // pointing down on screen
        XCTAssertEqual(vert.point.distance(to: v), 40, accuracy: 1e-9)
    }

    func testSnappedLeavesFreeArmsUntouched() {
        let arm = point(atDegrees: 30)
        let result = AngleMath.snapped(arm: arm, around: .zero)
        XCTAssertNil(result.axis)
        XCTAssertEqual(result.point, arm)
    }

    func testNearestDetent() {
        XCTAssertEqual(AngleMath.nearestDetent(to: 44.7, targets: [0, 45, 90], tolerance: 0.5), 45)
        XCTAssertNil(AngleMath.nearestDetent(to: 44.0, targets: [0, 45, 90], tolerance: 0.5))
    }

    // MARK: Slope & formatting

    func testSlopePercent() throws {
        XCTAssertEqual(try XCTUnwrap(AngleMath.slopePercent(degrees: 45)), 100, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(AngleMath.slopePercent(degrees: 0)), 0, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(AngleMath.slopePercent(degrees: -45)), -100, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(AngleMath.slopePercent(degrees: 135)), -100, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(AngleMath.slopePercent(degrees: 5.710593137499643)), 10, accuracy: 1e-6)
        XCTAssertNil(AngleMath.slopePercent(degrees: 90))
        XCTAssertNil(AngleMath.slopePercent(degrees: -90))
    }

    func testFormatting() {
        XCTAssertEqual(AngleMath.format(degrees: 45, unit: .degrees), "45.0°")
        XCTAssertEqual(AngleMath.format(degrees: 12.345, unit: .degrees, fractionDigits: 2), "12.35°")
        XCTAssertEqual(AngleMath.format(degrees: 45, unit: .radians), "0.785 rad")
        XCTAssertEqual(AngleMath.format(degrees: 180, unit: .radians), "3.142 rad")
        XCTAssertEqual(AngleMath.format(degrees: 45, unit: .slopePercent), "100.0%")
        XCTAssertEqual(AngleMath.format(degrees: 90, unit: .slopePercent), "∞%")
        XCTAssertEqual(AngleMath.format(degrees: 270, unit: .degrees), "270.0°")
    }

    func testFormattingNeverPrintsNegativeZero() {
        XCTAssertEqual(AngleMath.format(degrees: -0.00001, unit: .degrees), "0.0°")
        XCTAssertEqual(AngleMath.format(degrees: -0.0, unit: .radians), "0.000 rad")
    }

    func testUnitMetadata() {
        XCTAssertFalse(AngleUnit.degrees.requiresPro)
        XCTAssertTrue(AngleUnit.radians.requiresPro)
        XCTAssertTrue(AngleUnit.slopePercent.requiresPro)
        XCTAssertEqual(AngleUnit.degrees.symbol, "°")
        XCTAssertEqual(try XCTUnwrap(AngleMath.value(degrees: 180, in: .radians)), .pi, accuracy: accuracy)
    }
}

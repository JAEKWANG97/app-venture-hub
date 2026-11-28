import XCTest
import TrueAngleCore

final class CoordinateMapperTests: XCTestCase {
    private let acc = 1e-9

    func testAspectFitLandscapeImageInPortraitView() {
        // 2000×1000 image in a 400×800 view → 400×200, centered vertically.
        let r = CoordinateMapper.aspectFitRect(imageSize: Size2D(width: 2000, height: 1000), in: Size2D(width: 400, height: 800))
        XCTAssertEqual(r, Rect2D(x: 0, y: 300, width: 400, height: 200))
    }

    func testAspectFitPortraitImageInLandscapeView() {
        let r = CoordinateMapper.aspectFitRect(imageSize: Size2D(width: 1000, height: 2000), in: Size2D(width: 800, height: 400))
        XCTAssertEqual(r, Rect2D(x: 300, y: 0, width: 200, height: 400))
    }

    func testAspectFitEmptyInputs() {
        XCTAssertEqual(CoordinateMapper.aspectFitRect(imageSize: .zero, in: Size2D(width: 10, height: 10)), .zero)
        XCTAssertEqual(CoordinateMapper.aspectFitRect(imageSize: Size2D(width: 10, height: 10), in: .zero), .zero)
    }

    func testNormalizedToViewAtIdentity() {
        let m = CoordinateMapper(imageSize: Size2D(width: 2000, height: 1000), viewSize: Size2D(width: 400, height: 800))
        XCTAssertEqual(m.viewPoint(fromNormalized: Point2D(x: 0, y: 0)), Point2D(x: 0, y: 300))
        XCTAssertEqual(m.viewPoint(fromNormalized: Point2D(x: 1, y: 1)), Point2D(x: 400, y: 500))
        XCTAssertEqual(m.viewPoint(fromNormalized: Point2D(x: 0.5, y: 0.5)), Point2D(x: 200, y: 400))
    }

    func testRoundTripAcrossZoomAndPan() {
        var m = CoordinateMapper(imageSize: Size2D(width: 4032, height: 3024), viewSize: Size2D(width: 390, height: 600))
        m.setZoom(3.2)
        m.pan(by: Vector2D(dx: 120, dy: -40))
        for p in [Point2D(x: 0.1, y: 0.2), Point2D(x: 0.5, y: 0.5), Point2D(x: 0.93, y: 0.07)] {
            let back = m.normalizedPoint(fromView: m.viewPoint(fromNormalized: p), clamped: false)
            XCTAssertEqual(back.x, p.x, accuracy: acc)
            XCTAssertEqual(back.y, p.y, accuracy: acc)
        }
    }

    func testNormalizedPointIsClampedByDefault() {
        let m = CoordinateMapper(imageSize: Size2D(width: 100, height: 100), viewSize: Size2D(width: 100, height: 200))
        let outside = m.normalizedPoint(fromView: Point2D(x: -50, y: 10))
        XCTAssertEqual(outside, Point2D(x: 0, y: 0))
        let unclamped = m.normalizedPoint(fromView: Point2D(x: -50, y: 10), clamped: false)
        XCTAssertLessThan(unclamped.x, 0)
    }

    func testZoomIsClampedBetween1And5() {
        var m = CoordinateMapper(imageSize: Size2D(width: 100, height: 100), viewSize: Size2D(width: 100, height: 100))
        m.setZoom(10)
        XCTAssertEqual(m.zoom, 5)
        m.setZoom(0.2)
        XCTAssertEqual(m.zoom, 1)
        m.setZoom(.nan)
        XCTAssertEqual(m.zoom, 1)
        XCTAssertEqual(CoordinateMapper(imageSize: Size2D(width: 1, height: 1), viewSize: Size2D(width: 1, height: 1), zoom: 99).zoom, 5)
    }

    func testZoomAboutCenterKeepsCenterFixed() {
        var m = CoordinateMapper(imageSize: Size2D(width: 1000, height: 1000), viewSize: Size2D(width: 300, height: 300))
        m.setZoom(2)
        XCTAssertEqual(m.displayedRect.size.width, 600, accuracy: acc)
        XCTAssertEqual(m.viewPoint(fromNormalized: Point2D(x: 0.5, y: 0.5)), Point2D(x: 150, y: 150))
    }

    func testAnchoredZoomKeepsAnchorFixed() {
        var m = CoordinateMapper(imageSize: Size2D(width: 1000, height: 1000), viewSize: Size2D(width: 300, height: 300))
        let anchor = Point2D(x: 100, y: 120)
        let before = m.normalizedPoint(fromView: anchor)
        m.setZoom(2.5, anchor: anchor)
        let after = m.viewPoint(fromNormalized: before)
        XCTAssertEqual(after.x, anchor.x, accuracy: 1e-9)
        XCTAssertEqual(after.y, anchor.y, accuracy: 1e-9)
    }

    func testPanIsClampedToOverflow() {
        var m = CoordinateMapper(imageSize: Size2D(width: 1000, height: 1000), viewSize: Size2D(width: 300, height: 300))
        m.pan(by: Vector2D(dx: 500, dy: 500))
        XCTAssertEqual(m.pan, Vector2D(dx: 0, dy: 0), "No pan at 1x when the image fits")
        m.setZoom(2) // 600×600 → overflow 300 → max pan 150
        m.pan(by: Vector2D(dx: 1000, dy: -1000))
        XCTAssertEqual(m.pan.dx, 150, accuracy: acc)
        XCTAssertEqual(m.pan.dy, -150, accuracy: acc)
        // Image edge must still cover the view edge.
        XCTAssertEqual(m.displayedRect.minX, 0, accuracy: acc)
        XCTAssertEqual(m.displayedRect.maxY, 300, accuracy: acc)
    }

    func testZoomOutReclampsPan() {
        var m = CoordinateMapper(imageSize: Size2D(width: 1000, height: 1000), viewSize: Size2D(width: 300, height: 300))
        m.setZoom(4)
        m.pan(by: Vector2D(dx: 400, dy: 0))
        m.setZoom(1)
        XCTAssertEqual(m.pan, Vector2D(dx: 0, dy: 0))
        m.setZoom(3)
        m.reset()
        XCTAssertEqual(m.zoom, 1)
    }

    func testViewSizeChangeReclampsPan() {
        var m = CoordinateMapper(imageSize: Size2D(width: 1000, height: 1000), viewSize: Size2D(width: 300, height: 300))
        m.setZoom(2)
        m.pan(by: Vector2D(dx: 150, dy: 0))
        m.viewSize = Size2D(width: 300, height: 150) // fit 150² ×2 = 300 wide → no X overflow
        XCTAssertEqual(m.pan.dx, 0, accuracy: acc)
    }

    func testPixelConversions() {
        let m = CoordinateMapper(imageSize: Size2D(width: 4000, height: 3000), viewSize: Size2D(width: 400, height: 300))
        XCTAssertEqual(m.imagePixelPoint(fromNormalized: Point2D(x: 0.25, y: 0.5)), Point2D(x: 1000, y: 1500))
        XCTAssertEqual(m.normalizedPoint(fromImagePixel: Point2D(x: 1000, y: 1500)), Point2D(x: 0.25, y: 0.5))
        XCTAssertEqual(m.pointsPerPixel, 0.1, accuracy: acc)
    }

    func testAnglesArePreservedBetweenPixelAndViewSpace() throws {
        // Aspect-fit is uniform scaling, so angles measured in view space equal pixel-space angles.
        var m = CoordinateMapper(imageSize: Size2D(width: 3000, height: 2000), viewSize: Size2D(width: 390, height: 700))
        m.setZoom(2.2, anchor: Point2D(x: 200, y: 300))
        let v = Point2D(x: 0.4, y: 0.6), a = Point2D(x: 0.9, y: 0.6), b = Point2D(x: 0.5, y: 0.1)
        let px = try XCTUnwrap(AngleMath.interiorAngle(vertex: m.imagePixelPoint(fromNormalized: v), armA: m.imagePixelPoint(fromNormalized: a), armB: m.imagePixelPoint(fromNormalized: b)))
        let vw = try XCTUnwrap(AngleMath.interiorAngle(vertex: m.viewPoint(fromNormalized: v), armA: m.viewPoint(fromNormalized: a), armB: m.viewPoint(fromNormalized: b)))
        XCTAssertEqual(px, vw, accuracy: 1e-9)
    }
}

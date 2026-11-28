import XCTest
@testable import CounterCore

final class ImagingAndMaskTests: XCTestCase {
    func testRGBDistanceIsZeroForSameColourAndSymmetric() {
        let a = RGB(150, 86, 48), b = RGB(40, 90, 180)
        XCTAssertEqual(a.distance(to: a), 0, accuracy: 1e-9)
        XCTAssertEqual(a.distance(to: b), b.distance(to: a), accuracy: 1e-9)
        XCTAssertGreaterThan(a.distance(to: b), 100)
    }

    func testMedianColourIgnoresOutliers() {
        let m = RGB.median([RGB(10, 10, 10), RGB(12, 12, 12), RGB(11, 11, 11), RGB(255, 255, 255), RGB(11, 11, 11)])
        XCTAssertEqual(m.r, 11, accuracy: 0.5)
    }

    func testCropAndScale() {
        var img = PixelImage(width: 40, height: 20, fill: RGB(0, 0, 0))
        for y in 0..<20 { for x in 20..<40 { img.setColor(x: x, y: y, RGB(200, 200, 200)) } }
        let crop = img.cropped(to: PixelRect(x: 18, y: 5, width: 10, height: 10))
        XCTAssertEqual(crop.width, 10)
        XCTAssertEqual(crop.color(x: 0, y: 0).r, 0, accuracy: 0.5)
        XCTAssertEqual(crop.color(x: 5, y: 0).r, 200, accuracy: 0.5)
        let half = img.scaled(by: 0.5)
        XCTAssertEqual(half.width, 20)
        XCTAssertEqual(half.height, 10)
        XCTAssertEqual(half.color(x: 15, y: 5).r, 200, accuracy: 1)
    }

    func testPixelRectClamping() {
        let r = PixelRect(x: -5, y: 10, width: 50, height: 50).clamped(toWidth: 30, height: 40)
        XCTAssertEqual(r, PixelRect(x: 0, y: 10, width: 30, height: 30))
    }

    func testNormalizedRectFromDrag() {
        let r = Rect.normalized(from: Point(x: 90, y: 80), to: Point(x: 10, y: -20), boundsWidth: 100, boundsHeight: 100)
        XCTAssertEqual(r, Rect(x: 10, y: 0, width: 80, height: 80))
    }

    func testDistanceTransformOfDiscPeaksAtRadius() {
        var mask = BinaryMask(width: 61, height: 61)
        for y in 0..<61 { for x in 0..<61 {
            let dx = Double(x) - 30, dy = Double(y) - 30
            if dx * dx + dy * dy <= 20 * 20 { mask[x, y] = true }
        } }
        let dt = mask.distanceTransform()
        XCTAssertEqual(dt[30 * 61 + 30], 21, accuracy: 1.1)
        XCTAssertEqual(dt[0], 0)
        XCTAssertEqual(dt[30 * 61 + 50], 1, accuracy: 0.5)
    }

    func testDistanceTransformTreatsImageBorderAsBackground() {
        let mask = BinaryMask(width: 9, height: 9, value: true)
        let dt = mask.distanceTransform()
        XCTAssertEqual(dt[0], 1, accuracy: 1e-9)
        XCTAssertEqual(dt[4 * 9 + 4], 5, accuracy: 1e-9)
    }

    func testOpeningRemovesSpecks() {
        var mask = BinaryMask(width: 20, height: 20)
        mask[3, 3] = true
        for y in 8..<16 { for x in 8..<16 { mask[x, y] = true } }
        let opened = mask.opened()
        XCTAssertFalse(opened[3, 3])
        XCTAssertTrue(opened[12, 12])
    }

    func testComponentsAndBorderFlag() {
        var mask = BinaryMask(width: 10, height: 10)
        mask[0, 0] = true; mask[1, 0] = true
        mask[5, 5] = true; mask[5, 6] = true; mask[6, 5] = true
        let comps = mask.components(of: true)
        XCTAssertEqual(comps.count, 2)
        XCTAssertEqual(comps.filter(\.touchesBorder).count, 1)
        XCTAssertEqual(comps.map(\.area).sorted(), [2, 3])
    }

    func testFillingHolesOnlyFillsMatchingInteriorHoles() {
        var mask = BinaryMask(width: 30, height: 30, value: false)
        // Ring with a 4×4 hole and a bigger frame enclosing a 10×10 hole.
        for y in 2..<10 { for x in 2..<10 { mask[x, y] = true } }
        for y in 4..<8 { for x in 4..<8 { mask[x, y] = false } }
        for y in 12..<28 { for x in 12..<28 { mask[x, y] = true } }
        for y in 15..<25 { for x in 15..<25 { mask[x, y] = false } }
        let filled = mask.fillingHoles { $0.area <= 20 }
        XCTAssertTrue(filled[5, 5])
        XCTAssertFalse(filled[20, 20])
        XCTAssertFalse(filled[0, 0], "outside background is never filled")
    }

    func testColorSimilarityMask() {
        var img = PixelImage(width: 4, height: 1, fill: RGB(150, 86, 48))
        img.setColor(x: 3, y: 0, RGB(40, 90, 180))
        let mask = BinaryMask.colorSimilarity(img, to: RGB(155, 90, 50), tolerance: 40)
        XCTAssertEqual(mask.bits, [true, true, true, false])
    }
}

final class GeometryTests: XCTestCase {
    func testNonMaxSuppressionKeepsHighestAndRespectsDistance() {
        let c = [
            CircleCandidate(center: Point(x: 0, y: 0), radius: 10, score: 0.8),
            CircleCandidate(center: Point(x: 5, y: 0), radius: 10, score: 0.9),
            CircleCandidate(center: Point(x: 30, y: 0), radius: 10, score: 0.6),
        ]
        let kept = NonMaxSuppression.suppress(c, minCenterDistance: 12)
        XCTAssertEqual(kept.count, 2)
        XCTAssertTrue(kept.contains { $0.score == 0.9 })
        XCTAssertFalse(kept.contains { $0.score == 0.8 })
    }

    func testNonMaxSuppressionIsDeterministicForTies() {
        let c = (0..<20).map { CircleCandidate(center: Point(x: Double($0) * 3, y: 0), radius: 5, score: 0.7) }
        XCTAssertEqual(NonMaxSuppression.suppress(c, minCenterDistance: 7), NonMaxSuppression.suppress(c.reversed(), minCenterDistance: 7))
    }

    func testCircleFit() {
        let pts = (0..<24).map { i -> Point in
            let a = Double(i) / 24 * 2 * .pi
            return Point(x: 50 + 12 * cos(a), y: 40 + 12 * sin(a))
        }
        let fit = CircleFit.fit(pts)!
        XCTAssertEqual(fit.center.x, 50, accuracy: 0.01)
        XCTAssertEqual(fit.radius, 12, accuracy: 0.01)
        XCTAssertGreaterThan(fit.roundness, 0.99)
        XCTAssertNil(CircleFit.fit(Array(pts.prefix(3))))
    }

    func testReadingOrderGroupsRows() {
        let d = [Point(x: 50, y: 12), Point(x: 10, y: 9), Point(x: 30, y: 31), Point(x: 30, y: 10), Point(x: 5, y: 29)]
            .map { Detection(center: $0, radius: 8, score: 1, isUncertain: false, source: .automatic) }
        let order = ReadingOrder.sorted(d, rowTolerance: 8).map(\.center)
        XCTAssertEqual(order, [Point(x: 10, y: 9), Point(x: 30, y: 10), Point(x: 50, y: 12), Point(x: 5, y: 29), Point(x: 30, y: 31)])
    }

    func testSampleEstimatorSolid() {
        let b = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 3, rows: 3), radius: 20, gap: 4, noise: 3, seed: 1))
        let p = SampleEstimator.estimate(in: b.image, at: b.centers[4], kind: .solid)!
        XCTAssertEqual(p.radius, b.radii[4], accuracy: 2.5)
        XCTAssertNil(p.boreRadius)
        XCTAssertLessThan(p.color.distance(to: b.spec.material), 50)
    }

    func testSampleEstimatorHollow() {
        let b = SyntheticBundle.make(SyntheticBundleSpec(kind: .hollow, outline: .rectangle(columns: 3, rows: 3), radius: 24, gap: 4,
                                                         material: RGB(176, 178, 182), boreFraction: 0.6, noise: 3, seed: 2))
        let p = SampleEstimator.estimate(in: b.image, at: b.centers[4], kind: .hollow)!
        XCTAssertEqual(p.radius, b.radii[4], accuracy: 3)
        XCTAssertEqual(p.boreRadius!, b.radii[4] * 0.6, accuracy: 3)
        XCTAssertLessThan(p.color.distance(to: RGB(176, 178, 182)), 75)
    }

    func testSampleEstimatorRejectsUniformArea() {
        let img = PixelImage(width: 100, height: 100, fill: RGB(120, 120, 120))
        XCTAssertNil(SampleEstimator.estimate(in: img, at: Point(x: 50, y: 50), kind: .solid))
    }

    func testSyntheticGeneratorIsDeterministic() {
        let a = SyntheticBundle.make(.rebar), b = SyntheticBundle.make(.rebar)
        XCTAssertEqual(a.image, b.image)
        XCTAssertEqual(a.centers, b.centers)
        XCTAssertGreaterThan(a.centers.count, 100)
    }

    func testAccuracyReport() {
        let truth = [Point(x: 0, y: 0), Point(x: 10, y: 0), Point(x: 20, y: 0)]
        let r = CountAccuracy.evaluate([Point(x: 1, y: 0), Point(x: 11, y: 1), Point(x: 50, y: 50)], truth: truth, tolerance: 3)
        XCTAssertEqual(r.truePositives, 2)
        XCTAssertEqual(r.falsePositives, 1)
        XCTAssertEqual(r.falseNegatives, 1)
    }
}

import XCTest
@testable import CounterCore

final class DetectionAccuracyTests: XCTestCase {
    private func run(_ spec: SyntheticBundleSpec, tapIndex: Int = 0, settings: DetectionSettings = .default,
                     file: StaticString = #filePath, line: UInt = #line) -> (DetectionResult, CountAccuracy.Report, Int) {
        let bundle = SyntheticBundle.make(spec)
        let middle = bundle.centers.count / 2
        let tap = bundle.centers[tapIndex == 0 ? middle : tapIndex]
        guard let result = CircleDetector.detect(image: bundle.image, sampleTap: tap, kind: spec.kind, settings: settings) else {
            XCTFail("detection returned nil", file: file, line: line)
            fatalError()
        }
        let report = CountAccuracy.evaluate(result.detections.map(\.center), truth: bundle.centers, tolerance: spec.radius * 0.6)
        print("[accuracy] \(spec.kind) truth=\(bundle.centers.count) detected=\(result.count) tp=\(report.truePositives) fp=\(report.falsePositives) fn=\(report.falseNegatives) uncertain=\(result.uncertainCount)")
        return (result, report, bundle.centers.count)
    }

    func testDenseHexRebarBundleIsCountedAccurately() {
        let (_, report, truth) = run(.rebar)
        XCTAssertGreaterThanOrEqual(report.recall, 0.97, "truth \(truth)")
        XCTAssertGreaterThanOrEqual(report.precision, 0.97)
    }

    func testRectangularSolidBundle() {
        let spec = SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 10, rows: 7), radius: 15, gap: 2.5, seed: 3)
        let (_, report, _) = run(spec)
        XCTAssertGreaterThanOrEqual(report.recall, 0.97)
        XCTAssertGreaterThanOrEqual(report.precision, 0.97)
    }

    func testHollowPipeBundle() {
        let (_, report, _) = run(.pipe)
        XCTAssertGreaterThanOrEqual(report.recall, 0.97)
        XCTAssertGreaterThanOrEqual(report.precision, 0.97)
    }

    func testRoundConduitBundle() {
        let (_, report, _) = run(.conduit)
        XCTAssertGreaterThanOrEqual(report.recall, 0.97)
        XCTAssertGreaterThanOrEqual(report.precision, 0.97)
    }

    func testSquarePackedSolidBundle() {
        let spec = SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 9, rows: 9), packing: .square, radius: 14, gap: 2, seed: 5)
        let (_, report, _) = run(spec)
        XCTAssertGreaterThanOrEqual(report.recall, 0.97)
        XCTAssertGreaterThanOrEqual(report.precision, 0.97)
    }

    func testLargeImageIsDownscaledAndStillAccurate() {
        let spec = SyntheticBundleSpec(kind: .solid, outline: .round(radiusInItems: 9), radius: 60, gap: 8, noise: 5, seed: 9)
        let (result, report, _) = run(spec)
        XCTAssertLessThan(result.workingScale, 0.5)
        XCTAssertGreaterThanOrEqual(report.recall, 0.97)
        XCTAssertGreaterThanOrEqual(report.precision, 0.97)
        // Radii come back in source-photo pixels.
        let meanR = result.detections.map(\.radius).reduce(0, +) / Double(result.count)
        XCTAssertEqual(meanR, 60, accuracy: 9)
    }

    func testNoisyAndUnevenlyLitBundle() {
        var spec = SyntheticBundleSpec.rebar
        spec.noise = 14
        spec.lightingFalloff = 0.3
        spec.seed = 99
        let (_, report, _) = run(spec)
        XCTAssertGreaterThanOrEqual(report.recall, 0.93)
        XCTAssertGreaterThanOrEqual(report.precision, 0.95)
    }

    func testROIRestrictsCounting() {
        let bundle = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 10, rows: 6), radius: 16, gap: 3, seed: 4))
        let xs = bundle.centers.map(\.x).sorted()
        let cut = (xs[xs.count / 2 - 1] + xs[xs.count / 2]) / 2
        let roi = Rect(x: 0, y: 0, width: cut, height: Double(bundle.image.height))
        let tap = bundle.centers.first { $0.x < cut - 40 && $0.y > 60 }!
        let result = CircleDetector.detect(image: bundle.image, roi: roi, sampleTap: tap, kind: .solid)!
        let truthInside = bundle.centers.filter { $0.x < cut - 16 }
        XCTAssertTrue(result.detections.allSatisfy { roi.contains($0.center) })
        XCTAssertGreaterThanOrEqual(result.count, truthInside.count)
        XCTAssertLessThanOrEqual(result.count, truthInside.count + 6) // items cut by the ROI edge may appear (flagged)
    }

    func testDifferentSizedDistractorsAreRejected() {
        // Two bundles side by side: small items (r=14) and large items (r=30) of the same colour.
        let small = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 6, rows: 5), radius: 14, gap: 3, seed: 1))
        let large = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 3, rows: 2), radius: 30, gap: 3, seed: 2))
        var canvas = PixelImage(width: small.image.width + large.image.width, height: max(small.image.height, large.image.height), fill: RGB(70, 72, 76))
        for y in 0..<small.image.height { for x in 0..<small.image.width { canvas.setColor(x: x, y: y, small.image.color(x: x, y: y)) } }
        for y in 0..<large.image.height { for x in 0..<large.image.width { canvas.setColor(x: x + small.image.width, y: y, large.image.color(x: x, y: y)) } }
        let tap = small.centers[small.centers.count / 2]
        let result = CircleDetector.detect(image: canvas, sampleTap: tap, kind: .solid)!
        let confident = result.detections.filter { !$0.isUncertain }
        let inLarge = confident.filter { $0.center.x >= Double(small.image.width) }
        XCTAssertLessThanOrEqual(inLarge.count, 1, "large items should not be counted as small ones")
        let report = CountAccuracy.evaluate(result.detections.filter { $0.center.x < Double(small.image.width) }.map(\.center),
                                            truth: small.centers, tolerance: 8)
        XCTAssertGreaterThanOrEqual(report.recall, 0.95)
    }

    func testDifferentColourItemsAreRejected() {
        let rust = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 5, rows: 4), radius: 16, gap: 3, material: RGB(150, 86, 48), seed: 1))
        let blue = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 5, rows: 4), radius: 16, gap: 3, material: RGB(40, 90, 180), seed: 2))
        var canvas = PixelImage(width: rust.image.width * 2, height: rust.image.height, fill: RGB(70, 72, 76))
        for y in 0..<rust.image.height {
            for x in 0..<rust.image.width {
                canvas.setColor(x: x, y: y, rust.image.color(x: x, y: y))
                if y < blue.image.height && x < blue.image.width { canvas.setColor(x: x + rust.image.width, y: y, blue.image.color(x: x, y: y)) }
            }
        }
        let result = CircleDetector.detect(image: canvas, sampleTap: rust.centers[7], kind: .solid)!
        XCTAssertEqual(result.detections.filter { $0.center.x >= Double(rust.image.width) }.count, 0)
        XCTAssertEqual(result.count, rust.centers.count, accuracy: 1)
    }

    func testTapOnBackgroundFailsGracefully() {
        let bundle = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 3, rows: 3), radius: 15, margin: 80, seed: 1))
        let result = CircleDetector.detect(image: bundle.image, sampleTap: Point(x: 10, y: 10), kind: .solid)
        // Either no sample could be read, or nothing similar was found — never a crash or a huge count.
        XCTAssertTrue(result == nil || result!.count <= 2)
    }

    func testRadiusOverrideWorksWithoutEdgeDetection() {
        let bundle = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 6, rows: 5), radius: 18, gap: 3, seed: 8))
        let tap = bundle.centers[12]
        let result = CircleDetector.detect(image: bundle.image, sampleTap: tap, kind: .solid, radiusOverride: 18)!
        let report = CountAccuracy.evaluate(result.detections.map(\.center), truth: bundle.centers, tolerance: 10)
        XCTAssertGreaterThanOrEqual(report.recall, 0.97)
    }

    func testExtraCandidatesAreScoredAndDeduplicated() {
        let bundle = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 5, rows: 4), radius: 16, gap: 3, seed: 6))
        let extras = bundle.centers.map { CircleCandidate(center: Point(x: $0.x + 1, y: $0.y - 1), radius: 16, score: 0) }
            + [CircleCandidate(center: Point(x: 5, y: 5), radius: 16, score: 0)] // background: must be rejected
        let result = CircleDetector.detect(image: bundle.image, sampleTap: bundle.centers[6], kind: .solid, extraCandidates: extras)!
        XCTAssertEqual(result.count, bundle.centers.count)
    }

    func testSensitivityChangesTolerance() {
        let bundle = SyntheticBundle.make(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 4, rows: 3), radius: 16, seed: 2))
        let strict = CircleDetector.detect(image: bundle.image, sampleTap: bundle.centers[5], kind: .solid, settings: DetectionSettings(sensitivity: 0))!
        let loose = CircleDetector.detect(image: bundle.image, sampleTap: bundle.centers[5], kind: .solid, settings: DetectionSettings(sensitivity: 1))!
        XCTAssertLessThan(strict.colorTolerance, loose.colorTolerance)
    }

    func testDetectionsAreInReadingOrder() {
        let (result, _, _) = run(SyntheticBundleSpec(kind: .solid, outline: .rectangle(columns: 5, rows: 3), radius: 16, gap: 3, seed: 12))
        let ys = result.detections.map(\.center.y)
        // First five belong to the top row.
        XCTAssertLessThan(ys.prefix(5).max()!, ys.suffix(5).min()!)
    }
}

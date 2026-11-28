import XCTest
@testable import CounterCore

/// Harder synthetic cases; thresholds document what the detector is expected to handle.
final class RobustnessTests: XCTestCase {
    private func report(_ spec: SyntheticBundleSpec) -> CountAccuracy.Report {
        let b = SyntheticBundle.make(spec)
        let res = CircleDetector.detect(image: b.image, sampleTap: b.centers[b.centers.count / 2], kind: spec.kind)
        let r = CountAccuracy.evaluate(res?.detections.map(\.center) ?? [], truth: b.centers, tolerance: spec.radius * 0.6)
        print("[robust] \(spec.kind) r=\(spec.radius) gap=\(spec.gap) noise=\(spec.noise) truth=\(b.centers.count) tp=\(r.truePositives) fp=\(r.falsePositives) fn=\(r.falseNegatives)")
        return r
    }

    func testTouchingItemsWithoutExtraGap() {
        var rebar = SyntheticBundleSpec.rebar; rebar.gap = 0
        var pipe = SyntheticBundleSpec.pipe; pipe.gap = 0
        for s in [rebar, pipe] {
            let r = report(s)
            XCTAssertGreaterThanOrEqual(r.recall, 0.97)
            XCTAssertGreaterThanOrEqual(r.precision, 0.97)
        }
    }

    func testHeavySensorNoiseAndStrongLightFalloffOnHollowItems() {
        var s = SyntheticBundleSpec.conduit
        s.noise = 18
        s.lightingFalloff = 0.3
        let r = report(s)
        XCTAssertGreaterThanOrEqual(r.recall, 0.95)
        XCTAssertGreaterThanOrEqual(r.precision, 0.95)
    }

    func testMixedDiametersWithinTwelvePercent() {
        var s = SyntheticBundleSpec.rebar
        s.radiusJitter = 0.12
        let r = report(s)
        XCTAssertGreaterThanOrEqual(r.recall, 0.97)
        XCTAssertGreaterThanOrEqual(r.precision, 0.97)
    }

    func testVerySmallCrossSections() {
        let s = SyntheticBundleSpec(kind: .solid, outline: .round(radiusInItems: 14), radius: 5, gap: 1.5, seed: 4)
        let r = report(s)
        XCTAssertGreaterThanOrEqual(r.recall, 0.97)
        XCTAssertGreaterThanOrEqual(r.precision, 0.97)
    }

    func testManySeedsStayAccurate() {
        var worstRecall = 1.0, worstPrecision = 1.0
        for seed in UInt64(30)..<UInt64(36) {
            var s = seed % 2 == 0 ? SyntheticBundleSpec.rebar : SyntheticBundleSpec.pipe
            s.seed = seed
            let r = report(s)
            worstRecall = min(worstRecall, r.recall)
            worstPrecision = min(worstPrecision, r.precision)
        }
        XCTAssertGreaterThanOrEqual(worstRecall, 0.97)
        XCTAssertGreaterThanOrEqual(worstPrecision, 0.97)
    }
}

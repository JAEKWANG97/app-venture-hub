import Foundation
import XCTest
import LightMeterCore

final class CameraMathTests: XCTestCase {
    private func samples(spikes: Bool = false, luma: Double = 0.45, dark: Double = 0,
                         clipped: Double = 0, inRange: Bool = true) -> [ExposureSample] {
        (0...10).map { index in
            ExposureSample(time: Double(index) / 10, iso: spikes && index == 5 ? 400 : 200,
                           duration: 0.01, aperture: 2, exposureOffset: 0,
                           meanLuma: luma, darkFraction: dark, clippedFraction: clipped,
                           withinHardwareRange: inRange)
        }
    }

    func testStableWindowAndProfileMatch() throws {
        let coefficient = 250.0
        let profile = CameraCalibration(setupID: "fixture", version: "test", coefficient: coefficient,
                                        qualifiedQ: 1...3)
        XCTAssertEqual(try XCTUnwrap(CameraMath.ev100(q: 2)), log2(200), accuracy: 0.000001)
        XCTAssertEqual(CameraMath.estimate(samples: samples(), setupID: "fixture", profile: profile),
                       .calibrated(q: 2, lux: 500, profileVersion: "test"))
        XCTAssertEqual(CameraMath.estimate(samples: samples(), setupID: "other", profile: profile),
                       .relative(q: 2))
        XCTAssertEqual(CameraMath.estimate(samples: samples(), setupID: "fixture"), .relative(q: 2))
        let wrongRange = CameraCalibration(setupID: "fixture", version: "test", coefficient: coefficient,
                                           qualifiedQ: 3...5)
        XCTAssertEqual(CameraMath.estimate(samples: samples(), setupID: "fixture", profile: wrongRange),
                       .relative(q: 2))
    }

    func testSampleQualityGuards() {
        for window in [samples(spikes: true), samples(luma: 0.01), samples(dark: 0.2),
                       samples(clipped: 0.2), samples(inRange: false)] {
            XCTAssertEqual(CameraMath.estimate(samples: window, setupID: "fixture"), .rejected)
        }
        XCTAssertEqual(CameraMath.estimate(samples: Array(samples().dropLast()), setupID: "fixture"),
                       .waiting)
        XCTAssertNil(CameraMath.q(iso: .infinity, duration: 0.01, aperture: 2))
        XCTAssertNil(CameraMath.ev100(q: 0))
    }

    func testRelativeRatioAndPermissionFallback() {
        XCTAssertEqual(CameraMath.relativeRatio(q: 6, baseline: 3), 2)
        XCTAssertNil(CameraMath.relativeRatio(q: 6, baseline: 0))
        XCTAssertEqual(CameraRoute.resolve(available: false, permission: .authorized), .unavailable)
        XCTAssertEqual(CameraRoute.resolve(available: true, permission: .denied), .manualOnly)
        XCTAssertEqual(CameraRoute.resolve(available: true, permission: .notDetermined), .explainAndRequest)
        XCTAssertEqual(CameraRoute.resolve(available: true, permission: .authorized), .capture)
    }
}

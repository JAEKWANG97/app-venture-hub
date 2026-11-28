import XCTest
import TrueAngleCore

final class ReviewPromptPolicyTests: XCTestCase {
    func testNotEligibleOnLaunch() {
        let policy = ReviewPromptPolicy(defaults: makeEphemeralDefaults(), appVersion: "1.0.0")
        XCTAssertEqual(policy.completedMeasurements, 0)
        XCTAssertFalse(policy.isEligible)
    }

    func testEligibleOnlyAfterTwoMeasurements() {
        let policy = ReviewPromptPolicy(defaults: makeEphemeralDefaults(), appVersion: "1.0.0")
        XCTAssertFalse(policy.recordMeasurementAndCheckEligibility(), "1st measurement must not prompt")
        XCTAssertTrue(policy.recordMeasurementAndCheckEligibility(), "2nd measurement prompts")
    }

    func testAtMostOncePerSession() {
        let policy = ReviewPromptPolicy(defaults: makeEphemeralDefaults(), appVersion: "1.0.0")
        policy.recordCompletedMeasurement()
        XCTAssertTrue(policy.recordMeasurementAndCheckEligibility())
        XCTAssertTrue(policy.hasPromptedThisSession)
        for _ in 0..<5 { XCTAssertFalse(policy.recordMeasurementAndCheckEligibility()) }
    }

    func testAtMostOncePerVersionAcrossLaunches() {
        let defaults = makeEphemeralDefaults()
        let first = ReviewPromptPolicy(defaults: defaults, appVersion: "1.0.0")
        first.recordCompletedMeasurement()
        XCTAssertTrue(first.recordMeasurementAndCheckEligibility())

        let relaunch = ReviewPromptPolicy(defaults: defaults, appVersion: "1.0.0")
        XCTAssertEqual(relaunch.completedMeasurements, 2)
        XCTAssertEqual(relaunch.lastPromptedVersion, "1.0.0")
        XCTAssertFalse(relaunch.recordMeasurementAndCheckEligibility())

        let upgraded = ReviewPromptPolicy(defaults: defaults, appVersion: "1.1.0")
        XCTAssertTrue(upgraded.isEligible, "New version with ≥2 measurements may prompt again")
        XCTAssertTrue(upgraded.recordMeasurementAndCheckEligibility())
    }

    func testCountPersists() {
        let defaults = makeEphemeralDefaults()
        ReviewPromptPolicy(defaults: defaults, appVersion: "1").recordCompletedMeasurement()
        XCTAssertEqual(ReviewPromptPolicy(defaults: defaults, appVersion: "1").completedMeasurements, 1)
    }
}

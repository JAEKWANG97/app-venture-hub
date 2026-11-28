import XCTest
import TrueAngleCore

final class CaptureLevelTests: XCTestCase {
    func testUprightPortraitLevel() {
        let t = CaptureLevel.tilt(roll: 0.3, pitch: -0.2, isFlat: false)
        XCTAssertEqual(t.rollError, 0.3, accuracy: 1e-9)
        XCTAssertEqual(t.pitchError, -0.2, accuracy: 1e-9)
        XCTAssertEqual(t.total, (0.13).squareRoot(), accuracy: 1e-9)
        XCTAssertEqual(t.status, .level)
    }

    func testLandscapeCountsAsLevelWhenRollIsNear90() {
        XCTAssertEqual(CaptureLevel.tilt(roll: 90.4, pitch: 0, isFlat: false).rollError, 0.4, accuracy: 1e-9)
        XCTAssertEqual(CaptureLevel.tilt(roll: -89.6, pitch: 0, isFlat: false).rollError, 0.4, accuracy: 1e-9)
        XCTAssertEqual(CaptureLevel.tilt(roll: 179.7, pitch: 0, isFlat: false).rollError, -0.3, accuracy: 1e-9)
        XCTAssertEqual(CaptureLevel.tilt(roll: 92.5, pitch: 0, isFlat: false).status, .skewed)
    }

    func testFlatUsesRawAxisTilt() {
        let t = CaptureLevel.tilt(roll: 3, pitch: 4, isFlat: true)
        XCTAssertTrue(t.isFlat)
        XCTAssertEqual(t.rollError, 3)
        XCTAssertEqual(t.total, 5, accuracy: 1e-9)
        XCTAssertEqual(t.status, .skewed)
    }

    func testPitchLeanBreaksLevelWhenUpright() {
        // Leaning the phone back 10° (keystone) is not level even if the horizon is straight.
        XCTAssertEqual(CaptureLevel.tilt(roll: 0, pitch: 10, isFlat: false).status, .skewed)
    }

    func testStatusThresholds() {
        XCTAssertEqual(LevelStatus(deviation: 0), .level)
        XCTAssertEqual(LevelStatus(deviation: 0.5), .level)
        XCTAssertEqual(LevelStatus(deviation: 0.51), .slight)
        XCTAssertEqual(LevelStatus(deviation: 2.0), .slight)
        XCTAssertEqual(LevelStatus(deviation: 2.01), .skewed)
    }

    func testWarningDecision() {
        XCTAssertFalse(CaptureLevel.shouldWarn(deviation: 1.2))
        XCTAssertFalse(CaptureLevel.shouldWarn(deviation: 2.0))
        XCTAssertTrue(CaptureLevel.shouldWarn(deviation: 2.1))
        XCTAssertFalse(CaptureLevel.shouldWarn(deviation: .nan))
    }

    func testFormatting() {
        XCTAssertEqual(CaptureLevel.formatDegrees(1.24), "1.2°")
        XCTAssertEqual(CaptureLevel.formatDegrees(-1.26), "1.3°")
        XCTAssertEqual(CaptureLevel.formatDegrees(-0.01), "0.0°")
        XCTAssertEqual(CaptureLevel.formatDegrees(.nan), "0.0°")
        XCTAssertEqual(CaptureLevel.formatSigned(1.24), "+1.2°")
        XCTAssertEqual(CaptureLevel.formatSigned(-0.44), "−0.4°")
        XCTAssertEqual(CaptureLevel.formatSigned(-0.01), "0.0°")
    }

    func testNonFiniteInputsAreSafe() {
        let t = CaptureLevel.tilt(roll: .nan, pitch: .infinity, isFlat: false)
        XCTAssertEqual(t.total, 0)
    }

    func testLatchEntersOnceAndHasHysteresis() {
        var latch = LevelLatch()
        XCTAssertFalse(latch.update(deviation: 1.0))
        XCTAssertFalse(latch.isLevel)
        XCTAssertTrue(latch.update(deviation: 0.4))       // enters level → haptic once
        XCTAssertTrue(latch.isLevel)
        XCTAssertFalse(latch.update(deviation: 0.3))      // still level, no repeat
        XCTAssertFalse(latch.update(deviation: 0.7))      // inside release band, stays level
        XCTAssertTrue(latch.isLevel)
        XCTAssertFalse(latch.update(deviation: 0.9))      // leaves
        XCTAssertFalse(latch.isLevel)
        XCTAssertFalse(latch.update(deviation: 0.6))      // not yet back within 0.5°
        XCTAssertTrue(latch.update(deviation: 0.5))       // re-enter → haptic again
    }

    func testLatchResetAndNaN() {
        var latch = LevelLatch()
        latch.update(deviation: 0.1)
        XCTAssertFalse(latch.update(deviation: .nan))
        XCTAssertFalse(latch.isLevel)
        latch.update(deviation: 0.1)
        latch.reset()
        XCTAssertFalse(latch.isLevel)
    }
}

final class PhotoOriginTests: XCTestCase {
    func testLibraryNeverShowsBadgeEvenWithDemoOverride() {
        XCTAssertNil(PhotoOrigin.library.badgeDeviation())
        XCTAssertNil(PhotoOrigin.library.badgeDeviation(sampleDemoOverride: 1.2))
    }

    func testSampleShowsBadgeOnlyWithDemoOverride() {
        XCTAssertNil(PhotoOrigin.sample.badgeDeviation())
        XCTAssertEqual(PhotoOrigin.sample.badgeDeviation(sampleDemoOverride: 1.2), 1.2)
    }

    func testCameraShowsRecordedTiltIncludingZero() {
        XCTAssertEqual(PhotoOrigin.camera(tiltDeviation: 2.4).badgeDeviation(), 2.4)
        XCTAssertEqual(PhotoOrigin.camera(tiltDeviation: 0).badgeDeviation(), 0)
        XCTAssertEqual(PhotoOrigin.camera(tiltDeviation: 0).badgeDeviation(sampleDemoOverride: 9), 0)
    }

    func testCameraHidesBadgeWhenMotionWasUnavailable() {
        XCTAssertNil(PhotoOrigin.camera(tiltDeviation: nil).badgeDeviation())
        XCTAssertNil(PhotoOrigin.camera(tiltDeviation: nil).badgeDeviation(sampleDemoOverride: 1.2))
    }

    func testOnlyLibraryConsumesGalleryQuota() {
        XCTAssertTrue(PhotoOrigin.library.consumesGalleryQuota)
        XCTAssertFalse(PhotoOrigin.sample.consumesGalleryQuota)
        XCTAssertFalse(PhotoOrigin.camera(tiltDeviation: 1.2).consumesGalleryQuota)
        XCTAssertFalse(PhotoOrigin.camera(tiltDeviation: nil).consumesGalleryQuota)
    }
}

final class CaptureLevelDisplayTests: XCTestCase {
    func testHorizonRotationIsOneToOneAndCounterRotates() {
        XCTAssertEqual(CaptureLevelDisplay.horizonRotation(rollError: 0), 0)
        XCTAssertEqual(CaptureLevelDisplay.horizonRotation(rollError: 6), -6)
        XCTAssertEqual(CaptureLevelDisplay.horizonRotation(rollError: -3.5), 3.5)
    }

    func testHorizonRotationClampsAndTreatsNonFiniteAsZero() {
        XCTAssertEqual(CaptureLevelDisplay.horizonRotation(rollError: 90), -45)
        XCTAssertEqual(CaptureLevelDisplay.horizonRotation(rollError: -90), 45)
        XCTAssertEqual(CaptureLevelDisplay.horizonRotation(rollError: .nan), 0)
        XCTAssertEqual(CaptureLevelDisplay.horizonRotation(rollError: .infinity), -45)
        XCTAssertEqual(CaptureLevelDisplay.horizonRotation(rollError: -.infinity), 45)
    }

    func testHorizonLiftFractionMapsPitchAndClamps() {
        XCTAssertEqual(CaptureLevelDisplay.horizonLiftFraction(pitchError: 0), 0)
        XCTAssertEqual(CaptureLevelDisplay.horizonLiftFraction(pitchError: 7.5), 0.5, accuracy: 1e-12)
        XCTAssertEqual(CaptureLevelDisplay.horizonLiftFraction(pitchError: -15), -1, accuracy: 1e-12)
        XCTAssertEqual(CaptureLevelDisplay.horizonLiftFraction(pitchError: 40), 1)
        XCTAssertEqual(CaptureLevelDisplay.horizonLiftFraction(pitchError: -40), -1)
        XCTAssertEqual(CaptureLevelDisplay.horizonLiftFraction(pitchError: 5, fullScaleDegrees: 5), 1)
        XCTAssertEqual(CaptureLevelDisplay.horizonLiftFraction(pitchError: .nan), 0)
    }
}

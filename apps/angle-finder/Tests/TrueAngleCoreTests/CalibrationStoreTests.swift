import XCTest
import TrueAngleCore

final class CalibrationStoreTests: XCTestCase {
    func testStartsUncalibrated() {
        let store = CalibrationStore(defaults: makeEphemeralDefaults())
        XCTAssertFalse(store.isCalibrated)
        XCTAssertEqual(store.rollOffset, 0)
        XCTAssertEqual(store.pitchOffset, 0)
        let applied = store.apply(roll: 3.2, pitch: -1.1)
        XCTAssertEqual(applied.roll, 3.2)
        XCTAssertEqual(applied.pitch, -1.1)
    }

    func testCalibrateMakesCurrentReadingZero() {
        let store = CalibrationStore(defaults: makeEphemeralDefaults())
        store.calibrate(currentRoll: 2.5, currentPitch: -0.8)
        XCTAssertTrue(store.isCalibrated)
        let atReference = store.apply(roll: 2.5, pitch: -0.8)
        XCTAssertEqual(atReference.roll, 0, accuracy: 1e-12)
        XCTAssertEqual(atReference.pitch, 0, accuracy: 1e-12)
        let tilted = store.apply(roll: 47.5, pitch: 9.2)
        XCTAssertEqual(tilted.roll, 45, accuracy: 1e-12)
        XCTAssertEqual(tilted.pitch, 10, accuracy: 1e-12)
    }

    func testCalibratingAtExactlyZeroStillCountsAsCalibrated() {
        let store = CalibrationStore(defaults: makeEphemeralDefaults())
        store.calibrate(currentRoll: 0, currentPitch: 0)
        XCTAssertTrue(store.isCalibrated)
    }

    func testApplyWrapsAcrossSeam() {
        let store = CalibrationStore(defaults: makeEphemeralDefaults())
        store.calibrate(currentRoll: 170, currentPitch: -175)
        let r = store.apply(roll: -170, pitch: 175)
        XCTAssertEqual(r.roll, 20, accuracy: 1e-9)
        XCTAssertEqual(r.pitch, -10, accuracy: 1e-9)
    }

    func testPersistsAcrossInstances() {
        let defaults = makeEphemeralDefaults()
        CalibrationStore(defaults: defaults).calibrate(currentRoll: 1.25, currentPitch: -3.5)
        let reloaded = CalibrationStore(defaults: defaults)
        XCTAssertTrue(reloaded.isCalibrated)
        XCTAssertEqual(reloaded.rollOffset, 1.25)
        XCTAssertEqual(reloaded.pitchOffset, -3.5)
    }

    func testResetClearsMemoryAndStorage() {
        let defaults = makeEphemeralDefaults()
        let store = CalibrationStore(defaults: defaults)
        store.calibrate(currentRoll: 4, currentPitch: 4)
        store.reset()
        XCTAssertFalse(store.isCalibrated)
        XCTAssertEqual(store.rollOffset, 0)
        XCTAssertNil(defaults.object(forKey: CalibrationStore.Keys.rollOffset))
        XCTAssertFalse(CalibrationStore(defaults: defaults).isCalibrated)
    }

    func testIgnoresNonFiniteReadings() {
        let store = CalibrationStore(defaults: makeEphemeralDefaults())
        store.calibrate(currentRoll: .nan, currentPitch: 1)
        XCTAssertFalse(store.isCalibrated)
    }
}

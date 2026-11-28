import XCTest
import TrueAngleCore

final class FreeQuotaStoreTests: XCTestCase {
    func testThreeFreeMeasurementsThenBlocked() {
        let store = FreeQuotaStore(defaults: makeEphemeralDefaults())
        XCTAssertEqual(FreeQuotaStore.freeLimit, 3)
        XCTAssertEqual(store.remainingFreeCount, 3)
        for expectedRemaining in [2, 1, 0] {
            XCTAssertTrue(store.canMeasurePhoto(isPro: false))
            XCTAssertTrue(store.recordPhotoMeasurement(isPro: false))
            XCTAssertEqual(store.remainingFreeCount, expectedRemaining)
        }
        // 4th measurement → paywall.
        XCTAssertFalse(store.canMeasurePhoto(isPro: false))
        XCTAssertFalse(store.recordPhotoMeasurement(isPro: false))
        XCTAssertEqual(store.usedCount, 3)
        XCTAssertEqual(store.remainingFreeCount, 0)
    }

    func testProIsUnlimitedAndDoesNotConsumeQuota() {
        let store = FreeQuotaStore(defaults: makeEphemeralDefaults())
        for _ in 0..<10 {
            XCTAssertTrue(store.canMeasurePhoto(isPro: true))
            XCTAssertTrue(store.recordPhotoMeasurement(isPro: true))
        }
        XCTAssertEqual(store.usedCount, 0)
        XCTAssertEqual(store.remainingFreeCount, 3)
    }

    func testProAfterExhaustedQuota() {
        let store = FreeQuotaStore(defaults: makeEphemeralDefaults())
        (0..<3).forEach { _ in store.recordPhotoMeasurement(isPro: false) }
        XCTAssertFalse(store.canMeasurePhoto(isPro: false))
        XCTAssertTrue(store.canMeasurePhoto(isPro: true))
    }

    func testPersistsAcrossLaunches() {
        let defaults = makeEphemeralDefaults()
        let first = FreeQuotaStore(defaults: defaults)
        first.recordPhotoMeasurement(isPro: false)
        first.recordPhotoMeasurement(isPro: false)
        let relaunched = FreeQuotaStore(defaults: defaults)
        XCTAssertEqual(relaunched.usedCount, 2)
        XCTAssertEqual(relaunched.remainingFreeCount, 1)
    }

    func testCorruptNegativeValueIsSanitized() {
        let defaults = makeEphemeralDefaults()
        defaults.set(-5, forKey: FreeQuotaStore.usedCountKey)
        XCTAssertEqual(FreeQuotaStore(defaults: defaults).remainingFreeCount, 3)
    }

    func testResetRestoresQuota() {
        let store = FreeQuotaStore(defaults: makeEphemeralDefaults())
        (0..<3).forEach { _ in store.recordPhotoMeasurement(isPro: false) }
        store.reset()
        XCTAssertEqual(store.remainingFreeCount, 3)
    }

    func testCustomLimit() {
        let store = FreeQuotaStore(defaults: makeEphemeralDefaults(), limit: 1)
        XCTAssertTrue(store.recordPhotoMeasurement(isPro: false))
        XCTAssertFalse(store.canMeasurePhoto(isPro: false))
    }
}

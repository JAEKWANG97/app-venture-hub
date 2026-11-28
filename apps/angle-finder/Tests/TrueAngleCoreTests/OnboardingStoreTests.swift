import XCTest
import TrueAngleCore

final class OnboardingStoreTests: XCTestCase {
    func testFreshInstallShowsTour() {
        let store = OnboardingStore(defaults: makeEphemeralDefaults())
        XCTAssertFalse(store.hasCompleted)
        XCTAssertEqual(store.completedVersion, 0)
    }

    func testCompletePersistsAcrossLaunches() {
        let defaults = makeEphemeralDefaults()
        let first = OnboardingStore(defaults: defaults)
        first.complete()
        XCTAssertTrue(first.hasCompleted)
        let relaunched = OnboardingStore(defaults: defaults)
        XCTAssertTrue(relaunched.hasCompleted)
        XCTAssertEqual(relaunched.completedVersion, OnboardingStore.currentVersion)
    }

    func testResetShowsTourAgain() {
        let defaults = makeEphemeralDefaults()
        let store = OnboardingStore(defaults: defaults)
        store.complete()
        store.reset()
        XCTAssertFalse(store.hasCompleted)
        XCTAssertFalse(OnboardingStore(defaults: defaults).hasCompleted)
    }

    func testNewerTourVersionIsShownOnce() {
        let defaults = makeEphemeralDefaults()
        OnboardingStore(defaults: defaults, requiredVersion: 1).complete()
        let upgraded = OnboardingStore(defaults: defaults, requiredVersion: 2)
        XCTAssertFalse(upgraded.hasCompleted)
        upgraded.complete()
        XCTAssertTrue(OnboardingStore(defaults: defaults, requiredVersion: 2).hasCompleted)
    }

    func testCorruptNegativeValueIsSanitized() {
        let defaults = makeEphemeralDefaults()
        defaults.set(-3, forKey: OnboardingStore.completedVersionKey)
        let store = OnboardingStore(defaults: defaults)
        XCTAssertEqual(store.completedVersion, 0)
        XCTAssertFalse(store.hasCompleted)
    }

    func testFlowAdvancesAndFinishesOnLastPage() {
        var flow = OnboardingFlow(pageCount: 3)
        XCTAssertTrue(flow.isFirstPage)
        XCTAssertFalse(flow.isLastPage)
        XCTAssertFalse(flow.advance())
        XCTAssertEqual(flow.index, 1)
        XCTAssertFalse(flow.advance())
        XCTAssertTrue(flow.isLastPage)
        XCTAssertTrue(flow.advance(), "advancing past the last page finishes the tour")
        XCTAssertEqual(flow.index, 2)
    }

    func testFlowBackAndSelectAreClamped() {
        var flow = OnboardingFlow(pageCount: 3, startIndex: 99)
        XCTAssertEqual(flow.index, 2)
        flow.goBack()
        XCTAssertEqual(flow.index, 1)
        flow.goBack()
        flow.goBack()
        XCTAssertEqual(flow.index, 0)
        flow.select(-4)
        XCTAssertEqual(flow.index, 0)
        flow.select(10)
        XCTAssertEqual(flow.index, 2)
    }

    func testFlowWithInvalidPageCountStillHasOnePage() {
        var flow = OnboardingFlow(pageCount: 0)
        XCTAssertEqual(flow.pageCount, 1)
        XCTAssertTrue(flow.isFirstPage && flow.isLastPage)
        XCTAssertTrue(flow.advance())
    }
}

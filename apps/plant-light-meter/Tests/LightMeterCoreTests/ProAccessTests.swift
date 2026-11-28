import XCTest
import LightMeterCore

final class ProAccessTests: XCTestCase {
    func testOnlyVerifiedUnrevokedProIsAnEntitlement() {
        let id = ProAccess.productID
        XCTAssertTrue(ProAccess.grantsAccess(productID: id, nonConsumable: true, verified: true, revoked: false))
        XCTAssertFalse(ProAccess.grantsAccess(productID: id, nonConsumable: true, verified: true, revoked: true))
        XCTAssertFalse(ProAccess.grantsAccess(productID: id, nonConsumable: true, verified: false, revoked: false))
        XCTAssertFalse(ProAccess.grantsAccess(productID: id, nonConsumable: false, verified: true, revoked: false))
        XCTAssertFalse(ProAccess.grantsAccess(productID: "other", nonConsumable: true, verified: true, revoked: false))
    }

    func testPurchaseIsDisabledWhenMissingProductBusyOrOwned() {
        XCTAssertFalse(ProAccess.canPurchase(hasPro: false, productAvailable: false, busy: false))
        XCTAssertFalse(ProAccess.canPurchase(hasPro: false, productAvailable: true, busy: true))
        XCTAssertFalse(ProAccess.canPurchase(hasPro: true, productAvailable: true, busy: false))
        XCTAssertTrue(ProAccess.canPurchase(hasPro: false, productAvailable: true, busy: false))
    }
}

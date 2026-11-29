import XCTest
@testable import InvoiceCore

final class UnitAndFitTests: XCTestCase {
    func testCanonicalUnitsRoundTripEnglishAndKorean() {
        XCTAssertEqual(UnitCode.canonical("hr"), "hr")
        XCTAssertEqual(UnitCode.canonical("hours"), "hr")
        XCTAssertEqual(UnitCode.canonical("시간"), "hr")
        XCTAssertEqual(UnitCode.canonical("ea"), "ea")
        XCTAssertEqual(UnitCode.canonical("개"), "ea")
        XCTAssertEqual(UnitCode.canonical("식"), "lot")
        XCTAssertEqual(UnitCode.canonical("lot"), "lot")
        XCTAssertEqual(UnitCode.canonical("load"), "load")
        XCTAssertEqual(UnitCode.canonical("visit"), "visit")
        XCTAssertEqual(UnitCode.canonical("창"), "window")
        XCTAssertEqual(UnitCode.canonical("box"), "box")
    }

    func testCanonicalPreservesAmbiguousLoadVersusVisit() {
        // "회" localizes both load and visit; editing should not flip the stored code.
        XCTAssertEqual(UnitCode.canonical("회", preserving: "load"), "load")
        XCTAssertEqual(UnitCode.canonical("회", preserving: "visit"), "visit")
        XCTAssertEqual(UnitCode.canonical("회"), "visit")
    }

    func testAspectFitLandscapeInTallCanvas() {
        let r = ImageFit.aspectFit(contentWidth: 1200, contentHeight: 900,
                                   boundsWidth: 400, boundsHeight: 800)
        XCTAssertEqual(r.width, 400, accuracy: 0.01)
        XCTAssertEqual(r.height, 300, accuracy: 0.01)
        XCTAssertEqual(r.x, 0, accuracy: 0.01)
        XCTAssertEqual(r.y, 250, accuracy: 0.01)
    }

    func testAspectFitPortraitInWideCanvas() {
        let r = ImageFit.aspectFit(contentWidth: 900, contentHeight: 1200,
                                   boundsWidth: 400, boundsHeight: 400)
        XCTAssertEqual(r.width, 300, accuracy: 0.01)
        XCTAssertEqual(r.height, 400, accuracy: 0.01)
        XCTAssertEqual(r.x, 50, accuracy: 0.01)
        XCTAssertEqual(r.y, 0, accuracy: 0.01)
    }

    func testAspectFitSameAspectFillsBounds() {
        let r = ImageFit.aspectFit(contentWidth: 4, contentHeight: 3,
                                   boundsWidth: 400, boundsHeight: 300)
        XCTAssertEqual(r, FittedRect(x: 0, y: 0, width: 400, height: 300))
    }

    func testAspectFitZeroSizeIsEmpty() {
        let r = ImageFit.aspectFit(contentWidth: 0, contentHeight: 10,
                                   boundsWidth: 100, boundsHeight: 100)
        XCTAssertEqual(r, FittedRect(x: 0, y: 0, width: 0, height: 0))
    }
}
